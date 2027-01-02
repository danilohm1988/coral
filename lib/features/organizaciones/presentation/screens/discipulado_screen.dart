import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

class DiscipuladoScreen extends StatefulWidget {
  const DiscipuladoScreen({
    super.key,
    required this.organizacionId,
    this.modoEncargado = false,
  });

  final String organizacionId;
  final bool modoEncargado;

  @override
  State<DiscipuladoScreen> createState() => _DiscipuladoScreenState();
}

class _DiscipuladoScreenState extends State<DiscipuladoScreen> {
  final _db = Supabase.instance.client;
  bool _cargando = true;
  bool _guardando = false;
  bool _puedeGestionar = false;
  bool _esTitular = false;
  String? _miembroId;
  String? _cargoId;
  String _cargoNombre = 'Encargado de Discipulado';
  String _miNombre = 'Miembro';
  String? _error;
  List<Map<String, dynamic>> _materiales = [];
  List<Map<String, dynamic>> _grupos = [];
  List<Map<String, dynamic>> _sesiones = [];
  List<Map<String, dynamic>> _miembrosGrupo = [];
  List<Map<String, dynamic>> _miembrosDisponibles = [];
  List<Map<String, dynamic>> _asistencias = [];
  List<Map<String, dynamic>> _avances = [];
  List<Map<String, dynamic>> _informes = [];
  Set<String> _afinidadDiscipulado = {};

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    try {
      final usuario = _db.auth.currentUser;
      if (usuario == null) throw Exception('Inicia sesión para continuar.');
      final membresia = await _db
          .from('organizacion_miembros')
          .select('id')
          .eq('organizacion_id', widget.organizacionId)
          .eq('usuario_id', usuario.id)
          .eq('estado', 'activo')
          .maybeSingle();
      if (membresia == null) {
        throw Exception('Necesitas una membresía activa en esta organización.');
      }
      final miembroId = membresia['id'].toString();
      final cargoResultado = await _db
          .from('organizacion_cargos_directiva')
          .select('id, nombre, asignado_miembro_id')
          .eq('organizacion_id', widget.organizacionId)
          .ilike('nombre', 'encargado de discipulado')
          .limit(1)
          .maybeSingle();
      final Map<String, dynamic>? cargo = cargoResultado == null
          ? null
          : Map<String, dynamic>.from(cargoResultado as Map);
      final idCargo = cargo == null ? null : cargo['id'].toString();
      final puedeGestionar = widget.modoEncargado
          ? await _db.rpc(
              'coral_discipulado_puede_gestionar',
              params: {'p_organizacion_id': widget.organizacionId},
            )
          : false;
      final esGestor = puedeGestionar == true;
      final materiales = List<Map<String, dynamic>>.from(
        await (() {
          var consulta = _db
              .from('discipulado_materiales')
              .select('id, titulo, descripcion, tipo, enlace, orden, publicado, creado_en')
              .eq('organizacion_id', widget.organizacionId);
          if (!esGestor) consulta = consulta.eq('publicado', true);
          return consulta.order('orden').order('creado_en', ascending: false);
        })(),
      );
      final perfilPropio = await _db
          .from('perfiles_miembros')
          .select('nombre_completo')
          .eq('usuario_id', usuario.id)
          .maybeSingle();
      final miembrosDisponibles = esGestor
          ? List<Map<String, dynamic>>.from(
              await _db.rpc(
                'coral_discipulado_lista_miembros',
                params: {'p_organizacion_id': widget.organizacionId},
              ) as List,
            )
          : <Map<String, dynamic>>[];
      final sugerencias = esGestor
          ? List<Map<String, dynamic>>.from(
              await _db.rpc(
                'coral_discipulado_sugerencias_afinidad',
                params: {'p_organizacion_id': widget.organizacionId},
              ) as List,
            )
          : <Map<String, dynamic>>[];
      final idsAfinidad = sugerencias
          .map((fila) => fila['miembro_id'].toString())
          .toSet();
      final idsGruposPropios = esGestor
          ? <String>[]
          : (await _db
                    .from('discipulado_grupo_miembros')
                    .select('grupo_id')
                    .eq('organizacion_id', widget.organizacionId)
                    .eq('miembro_id', miembroId))
                .map((fila) => fila['grupo_id'].toString())
                .toSet()
                .toList();
      final grupos = idsGruposPropios.isEmpty && !esGestor
          ? <Map<String, dynamic>>[]
          : List<Map<String, dynamic>>.from(
              await (() {
                var consulta = _db
                    .from('discipulado_grupos')
                    .select('id, nombre, descripcion, responsable_miembro_id, estado, creado_en')
                    .eq('organizacion_id', widget.organizacionId);
                if (!esGestor) {
                  consulta = consulta.inFilter('id', idsGruposPropios);
                }
                return consulta.order('creado_en', ascending: false);
              })(),
            );
      final grupoIds = grupos.map((fila) => fila['id'].toString()).toList();
      final sesiones = grupoIds.isEmpty
          ? <Map<String, dynamic>>[]
          : List<Map<String, dynamic>>.from(
              await _db
                  .from('discipulado_sesiones')
                  .select('id, grupo_id, tema, descripcion, empieza_en, lugar, responsable_miembro_id, estado, resultado')
                  .eq('organizacion_id', widget.organizacionId)
                  .inFilter('grupo_id', grupoIds)
                  .order('empieza_en'),
            );
      final idsSesion = sesiones.map((fila) => fila['id'].toString()).toList();
      final miembrosGrupo = grupoIds.isEmpty
          ? <Map<String, dynamic>>[]
          : List<Map<String, dynamic>>.from(
              await _db.rpc(
                'coral_discipulado_participantes_visibles',
                params: {'p_organizacion_id': widget.organizacionId},
              ) as List,
            );
      final asistencias = idsSesion.isEmpty
          ? <Map<String, dynamic>>[]
          : List<Map<String, dynamic>>.from(
              await _db
                  .from('discipulado_asistencias')
                  .select('sesion_id, miembro_id, estado, observacion')
                  .eq('organizacion_id', widget.organizacionId)
                  .inFilter('sesion_id', idsSesion),
            );
      final avances = grupoIds.isEmpty
          ? <Map<String, dynamic>>[]
          : List<Map<String, dynamic>>.from(
              await _db
                  .from('discipulado_avances')
                  .select('id, grupo_id, miembro_id, tema, estado, nota, actualizado_en')
                  .eq('organizacion_id', widget.organizacionId)
                  .inFilter('grupo_id', grupoIds),
            );
      final informes = esGestor &&
              cargo != null &&
              (cargo['asignado_miembro_id'] ?? '').toString() == miembroId
          ? List<Map<String, dynamic>>.from(
              await _db
                  .from('organizacion_informes_mensuales_cargos')
                  .select('id, periodo_mes, contenido, enviado_en')
                  .eq('organizacion_id', widget.organizacionId)
                  .eq('cargo_id', cargo['id'])
                  .order('periodo_mes', ascending: false),
            )
          : <Map<String, dynamic>>[];
      if (!mounted) return;
      setState(() {
        _error = null;
        _miembroId = miembroId;
        _cargoId = widget.modoEncargado ? idCargo : null;
        _cargoNombre = cargo == null
            ? _cargoNombre
            : (cargo['nombre'] ?? _cargoNombre).toString();
        _miNombre = perfilPropio?['nombre_completo']?.toString() ??
            usuario.userMetadata?['nombre']?.toString() ?? 'Miembro';
        _esTitular = widget.modoEncargado &&
            cargo != null &&
            (cargo['asignado_miembro_id'] ?? '').toString() == miembroId;
        _puedeGestionar = esGestor;
        _materiales = materiales;
        _miembrosDisponibles = miembrosDisponibles;
        _afinidadDiscipulado = idsAfinidad;
        _grupos = grupos;
        _sesiones = sesiones;
        _miembrosGrupo = miembrosGrupo;
        _asistencias = asistencias;
        _avances = avances;
        _informes = informes;
        _cargando = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString().replaceFirst('Exception: ', '');
        _cargando = false;
      });
    }
  }

  void _mensaje(String texto) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(texto)));
  }

  String _nombreMiembro(String? id) {
    final fila = _miembrosDisponibles.where((m) => m['miembro_id'].toString() == id).firstOrNull;
    if (fila?['nombre'] != null) return fila!['nombre'].toString();
    final integrante = _miembrosGrupo.where((m) => m['miembro_id'].toString() == id).firstOrNull;
    return integrante?['nombre']?.toString() ??
        (id == _miembroId ? _miNombre : 'Integrante del grupo');
  }

  String _tipoTexto(String tipo) => switch (tipo) {
    'pdf' => 'PDF',
    'revista' => 'Revista',
    'audio' => 'Audio',
    'video' => 'Video',
    _ => 'Material',
  };

  IconData _tipoIcono(String tipo) => switch (tipo) {
    'pdf' => Icons.picture_as_pdf_outlined,
    'revista' => Icons.menu_book_outlined,
    'audio' => Icons.headphones_outlined,
    'video' => Icons.play_circle_outline,
    _ => Icons.link_outlined,
  };

  Future<void> _abrirEnlace(String enlace) async {
    final uri = Uri.tryParse(enlace);
    if (uri == null || uri.scheme != 'https' || !await launchUrl(uri, mode: LaunchMode.externalApplication)) {
      _mensaje('No se pudo abrir el material. Revisa el enlace.');
    }
  }

  Future<void> _guardarMaterial({Map<String, dynamic>? material}) async {
    if (!_puedeGestionar || _cargoId == null) return;
    final titulo = TextEditingController(text: material?['titulo']?.toString() ?? '');
    final descripcion = TextEditingController(text: material?['descripcion']?.toString() ?? '');
    final enlace = TextEditingController(text: material?['enlace']?.toString() ?? '');
    var tipo = material?['tipo']?.toString() ?? 'pdf';
    final guardar = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, refrescar) => AlertDialog(
          title: Text(material == null ? 'Añadir material' : 'Editar material'),
          content: SizedBox(
            width: 520,
            child: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                TextField(controller: titulo, textCapitalization: TextCapitalization.sentences, decoration: const InputDecoration(labelText: 'Título')),
                const SizedBox(height: 10),
                TextField(controller: descripcion, minLines: 2, maxLines: 4, decoration: const InputDecoration(labelText: 'Descripción (opcional)')),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue: tipo,
                  decoration: const InputDecoration(labelText: 'Tipo de material'),
                  items: const [
                    DropdownMenuItem(value: 'pdf', child: Text('PDF')),
                    DropdownMenuItem(value: 'revista', child: Text('Revista')),
                    DropdownMenuItem(value: 'audio', child: Text('Audio')),
                    DropdownMenuItem(value: 'video', child: Text('Video')),
                  ],
                  onChanged: (value) => refrescar(() => tipo = value ?? tipo),
                ),
                const SizedBox(height: 10),
                TextField(controller: enlace, keyboardType: TextInputType.url, decoration: const InputDecoration(labelText: 'Enlace compartido', helperText: 'Drive: Cualquier persona con el enlace puede ver. Videos: enlace de YouTube.')),
              ]),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancelar')),
            FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('Guardar')),
          ],
        ),
      ),
    );
    if (guardar != true || !mounted) {
      titulo.dispose();
      descripcion.dispose();
      enlace.dispose();
      return;
    }
    final uri = Uri.tryParse(enlace.text.trim());
    if (titulo.text.trim().length < 3 || uri == null || uri.scheme != 'https') {
      _mensaje('Completa el título y pega un enlace seguro que comience con https://.');
      titulo.dispose();
      descripcion.dispose();
      enlace.dispose();
      return;
    }
    setState(() => _guardando = true);
    try {
      final datos = {
        'organizacion_id': widget.organizacionId,
        'cargo_id': _cargoId,
        'titulo': titulo.text.trim(),
        'descripcion': descripcion.text.trim(),
        'tipo': tipo,
        'enlace': enlace.text.trim(),
        'publicado': true,
        'creado_por': _db.auth.currentUser!.id,
      };
      if (material == null) {
        await _db.from('discipulado_materiales').insert(datos);
      } else {
        await _db.from('discipulado_materiales').update(datos..remove('creado_por')).eq('id', material['id'].toString());
      }
      await _cargar();
      _mensaje('Material publicado para los miembros de la organización.');
    } catch (e) {
      _mensaje('No se pudo guardar el material: $e');
    } finally {
      titulo.dispose();
      descripcion.dispose();
      enlace.dispose();
      if (mounted) setState(() => _guardando = false);
    }
  }

  Future<void> _eliminarMaterial(Map<String, dynamic> fila) async {
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Eliminar material'),
        content: Text('¿Quieres quitar "${fila['titulo']}" de la biblioteca?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Eliminar')),
        ],
      ),
    );
    if (confirmar != true) return;
    try {
      await _db.from('discipulado_materiales').delete().eq('id', fila['id'].toString());
      await _cargar();
    } catch (e) {
      _mensaje('No se pudo eliminar el material: $e');
    }
  }

  Future<void> _crearGrupo() async {
    if (!_puedeGestionar || _cargoId == null || _miembroId == null) return;
    final nombre = TextEditingController();
    final descripcion = TextEditingController();
    final busqueda = TextEditingController();
    final seleccionados = <String>{};
    var responsable = _miembroId!;
    var usarAfinidad = false;
    final creado = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, refrescar) {
          final consulta = busqueda.text.toLowerCase().trim();
          final visibles = _miembrosDisponibles.where((fila) {
            final id = fila['miembro_id'].toString();
            final texto = fila['nombre'].toString().toLowerCase();
            return id != responsable && texto.contains(consulta) &&
                (!usarAfinidad || _afinidadDiscipulado.contains(id));
          }).toList();
          return AlertDialog(
            insetPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 18),
            title: const Text('Crear grupo de Discipulado'),
            content: SizedBox(
              width: 560,
              height: (MediaQuery.sizeOf(context).height * 0.65)
                  .clamp(220.0, 560.0)
                  .toDouble(),
              child: SingleChildScrollView(
                child: Column(children: [
                TextField(controller: nombre, decoration: const InputDecoration(labelText: 'Nombre del grupo')),
                const SizedBox(height: 8),
                TextField(controller: descripcion, maxLines: 2, decoration: const InputDecoration(labelText: 'Objetivo o descripción')),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  initialValue: responsable,
                  decoration: const InputDecoration(labelText: 'Responsable del grupo'),
                  items: _miembrosDisponibles.map((fila) => DropdownMenuItem(value: fila['miembro_id'].toString(), child: Text(fila['nombre'].toString(), overflow: TextOverflow.ellipsis))).toList(),
                  onChanged: (value) => refrescar(() => responsable = value ?? responsable),
                ),
                const SizedBox(height: 8),
                TextField(controller: busqueda, onChanged: (_) => refrescar(() {}), decoration: const InputDecoration(labelText: 'Buscar participantes', prefixIcon: Icon(Icons.search))),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Mostrar solo afinidad de Discipulado'),
                  subtitle: Text('${_afinidadDiscipulado.length} sugeridos por el cuestionario'),
                  value: usarAfinidad,
                  onChanged: (value) => refrescar(() => usarAfinidad = value),
                ),
                SizedBox(
                  height: 180,
                  child: ListView.builder(
                    itemCount: visibles.length,
                    itemBuilder: (context, index) {
                      final fila = visibles[index];
                      final id = fila['miembro_id'].toString();
                      return CheckboxListTile(
                        dense: true,
                        value: seleccionados.contains(id),
                        title: Text(fila['nombre'].toString()),
                        subtitle: _afinidadDiscipulado.contains(id) ? const Text('Afinidad principal: Discipulado') : null,
                        onChanged: (valor) => refrescar(() {
                          if (valor == true) { seleccionados.add(id); } else { seleccionados.remove(id); }
                        }),
                      );
                    },
                  ),
                ),
              ]),
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancelar')),
              FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('Crear grupo')),
            ],
          );
        },
      ),
    );
    if (creado != true || !mounted) {
      nombre.dispose();
      descripcion.dispose();
      busqueda.dispose();
      return;
    }
    if (nombre.text.trim().length < 3) {
      _mensaje('Escribe un nombre de al menos tres caracteres.');
      nombre.dispose();
      descripcion.dispose();
      busqueda.dispose();
      return;
    }
    setState(() => _guardando = true);
    try {
      final grupo = await _db.from('discipulado_grupos').insert({
        'organizacion_id': widget.organizacionId,
        'cargo_id': _cargoId,
        'nombre': nombre.text.trim(),
        'descripcion': descripcion.text.trim(),
        'responsable_miembro_id': responsable,
        'creado_por': _db.auth.currentUser!.id,
      }).select('id').single();
      final participantes = <String>{...seleccionados, responsable};
      await _db.from('discipulado_grupo_miembros').insert(
        participantes.map((id) => {
          'organizacion_id': widget.organizacionId,
          'grupo_id': grupo['id'],
          'miembro_id': id,
          'rol': id == responsable ? 'responsable' : 'participante',
          'agregado_por': _db.auth.currentUser!.id,
        }).toList(),
      );
      await _cargar();
      _mensaje('Grupo creado con ${participantes.length} participantes.');
    } catch (e) {
      _mensaje('No se pudo crear el grupo: $e');
    } finally {
      nombre.dispose();
      descripcion.dispose();
      busqueda.dispose();
      if (mounted) setState(() => _guardando = false);
    }
  }

  Future<void> _crearGruposAutomaticos() async {
    if (!_puedeGestionar || _cargoId == null) return;
    final prefijo = TextEditingController(text: 'Grupo de Discipulado');
    final tamano = TextEditingController(text: '8');
    var soloAfinidad = true;
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, refrescar) => AlertDialog(
          title: const Text('Formar grupos automáticamente'),
          content: SizedBox(
            width: 480,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: prefijo,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: const InputDecoration(
                      labelText: 'Nombre base',
                      helperText: 'Se agregarán números automáticamente.',
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: tamano,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Integrantes por grupo',
                      helperText: 'Incluye a la persona responsable.',
                    ),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Usar afinidad de Discipulado'),
                    subtitle: const Text(
                      'Si lo desactivas, incluye a todos los miembros activos que aún no estén en un grupo activo.',
                    ),
                    value: soloAfinidad,
                    onChanged: (value) => refrescar(() => soloAfinidad = value),
                  ),
                  Text(
                    'Los grupos se repartirán automáticamente. Tú quedarás como responsable de cada grupo y podrás ajustar sus participantes después.',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Formar grupos'),
            ),
          ],
        ),
      ),
    );
    if (confirmar != true || !mounted) {
      prefijo.dispose();
      tamano.dispose();
      return;
    }
    final cantidad = int.tryParse(tamano.text.trim());
    if (prefijo.text.trim().length < 2 || cantidad == null || cantidad < 2 || cantidad > 20) {
      _mensaje('Usa un nombre válido y un tamaño de 2 a 20 integrantes.');
      prefijo.dispose();
      tamano.dispose();
      return;
    }
    setState(() => _guardando = true);
    try {
      final respuesta = await _db.rpc(
        'coral_discipulado_crear_grupos_automaticos',
        params: {
          'p_organizacion_id': widget.organizacionId,
          'p_prefijo': prefijo.text.trim(),
          'p_tamano_grupo': cantidad,
          'p_solo_afinidad': soloAfinidad,
        },
      );
      final gruposCreados = respuesta is num
          ? respuesta.toInt()
          : int.tryParse(respuesta.toString()) ?? 0;
      await _cargar();
      _mensaje('Se formaron $gruposCreados grupos automáticamente.');
    } catch (e) {
      _mensaje('No se pudieron formar los grupos: $e');
    } finally {
      prefijo.dispose();
      tamano.dispose();
      if (mounted) setState(() => _guardando = false);
    }
  }

  Future<void> _cambiarEstadoGrupo(Map<String, dynamic> grupo) async {
    if (!_puedeGestionar) return;
    final nuevoEstado = grupo['estado'] == 'activo' ? 'pausado' : 'activo';
    try {
      await _db
          .from('discipulado_grupos')
          .update({
            'estado': nuevoEstado,
            'actualizado_en': DateTime.now().toUtc().toIso8601String(),
          })
          .eq('organizacion_id', widget.organizacionId)
          .eq('id', grupo['id'].toString());
      await _cargar();
      _mensaje(nuevoEstado == 'pausado'
          ? 'Grupo pausado. Sus integrantes recibirán un aviso.'
          : 'Grupo reactivado. Sus integrantes recibirán un aviso.');
    } catch (e) {
      _mensaje('No se pudo cambiar el estado del grupo: $e');
    }
  }

  Future<void> _cambiarResponsable(Map<String, dynamic> grupo) async {
    if (!_puedeGestionar) return;
    final grupoId = grupo['id'].toString();
    final integrantes = _miembrosGrupo
        .where((fila) => fila['grupo_id'].toString() == grupoId)
        .toList();
    if (integrantes.isEmpty) {
      _mensaje('Agrega integrantes al grupo antes de cambiar al responsable.');
      return;
    }
    var responsable = grupo['responsable_miembro_id'].toString();
    if (!integrantes.any((fila) => fila['miembro_id'].toString() == responsable)) {
      responsable = integrantes.first['miembro_id'].toString();
    }
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, refrescar) => AlertDialog(
          title: Text('Cambiar responsable · ${grupo['nombre']}'),
          content: DropdownButtonFormField<String>(
            initialValue: responsable,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Nuevo responsable'),
            items: integrantes
                .map((fila) => DropdownMenuItem(
                      value: fila['miembro_id'].toString(),
                      child: Text(
                        _nombreMiembro(fila['miembro_id'].toString()),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ))
                .toList(),
            onChanged: (value) => refrescar(() => responsable = value ?? responsable),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Guardar'),
            ),
          ],
        ),
      ),
    );
    if (confirmar != true || !mounted) return;
    try {
      await _db.rpc(
        'coral_discipulado_cambiar_responsable',
        params: {
          'p_organizacion_id': widget.organizacionId,
          'p_grupo_id': grupoId,
          'p_nuevo_responsable_id': responsable,
        },
      );
      await _cargar();
      _mensaje('Responsable del grupo actualizado.');
    } catch (e) {
      _mensaje('No se pudo cambiar al responsable: $e');
    }
  }

  Future<void> _eliminarGrupo(Map<String, dynamic> grupo) async {
    if (!_puedeGestionar) return;
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Eliminar grupo'),
        content: Text(
          '¿Eliminar "${grupo['nombre']}"? También se quitarán sus sesiones del calendario, asistencias y avances registrados.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Eliminar grupo'),
          ),
        ],
      ),
    );
    if (confirmar != true || !mounted) return;
    setState(() => _guardando = true);
    try {
      await _db
          .from('discipulado_grupos')
          .delete()
          .eq('organizacion_id', widget.organizacionId)
          .eq('id', grupo['id'].toString());
      await _cargar();
      _mensaje('Grupo eliminado.');
    } catch (e) {
      _mensaje('No se pudo eliminar el grupo: $e');
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  Future<void> _editarParticipantes(Map<String, dynamic> grupo) async {
    if (!_puedeGestionar) return;
    final idGrupo = grupo['id'].toString();
    final responsables = _miembrosGrupo.where((fila) => fila['grupo_id'].toString() == idGrupo).map((fila) => fila['miembro_id'].toString()).toSet();
    final seleccionados = <String>{...responsables};
    final busqueda = TextEditingController();
    final guardar = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, refrescar) {
          final texto = busqueda.text.trim().toLowerCase();
          final candidatos = _miembrosDisponibles.where((fila) => fila['nombre'].toString().toLowerCase().contains(texto)).toList();
          return AlertDialog(
            title: Text('Participantes · ${grupo['nombre']}'),
            content: SizedBox(
              width: 500,
              height: (MediaQuery.sizeOf(context).height * 0.65)
                  .clamp(220.0, 480.0)
                  .toDouble(),
              child: SingleChildScrollView(
                child: Column(children: [
                TextField(controller: busqueda, onChanged: (_) => refrescar(() {}), decoration: const InputDecoration(labelText: 'Buscar')),
                SizedBox(height: 180, child: ListView.builder(itemCount: candidatos.length, itemBuilder: (context, index) {
                  final fila = candidatos[index];
                  final id = fila['miembro_id'].toString();
                  return CheckboxListTile(value: seleccionados.contains(id), title: Text(fila['nombre'].toString()), onChanged: id == grupo['responsable_miembro_id'].toString() ? null : (valor) => refrescar(() { if (valor == true) { seleccionados.add(id); } else { seleccionados.remove(id); } }));
                })),
              ]),
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancelar')),
              FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('Guardar participantes')),
            ],
          );
        },
      ),
    );
    busqueda.dispose();
    if (guardar != true || !mounted) return;
    setState(() => _guardando = true);
    try {
      final existentes = _miembrosGrupo.where((fila) => fila['grupo_id'].toString() == idGrupo).map((fila) => fila['miembro_id'].toString()).toSet();
      final agregar = seleccionados.difference(existentes);
      final quitar = existentes.difference(seleccionados);
      if (agregar.isNotEmpty) {
        await _db.from('discipulado_grupo_miembros').insert(agregar.map((id) => {
          'organizacion_id': widget.organizacionId,
          'grupo_id': idGrupo,
          'miembro_id': id,
          'rol': id == grupo['responsable_miembro_id'].toString() ? 'responsable' : 'participante',
          'agregado_por': _db.auth.currentUser!.id,
        }).toList());
      }
      if (quitar.isNotEmpty) {
        await _db.from('discipulado_grupo_miembros').delete().eq('organizacion_id', widget.organizacionId).eq('grupo_id', idGrupo).inFilter('miembro_id', quitar.toList());
      }
      await _cargar();
    } catch (e) {
      _mensaje('No se pudo actualizar el grupo: $e');
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  Future<void> _programarSesion(
    Map<String, dynamic> grupo, {
    Map<String, dynamic>? sesion,
  }) async {
    if (!_puedeGestionar) return;
    final tema = TextEditingController(text: sesion?['tema']?.toString() ?? '');
    final descripcion = TextEditingController(
      text: sesion?['descripcion']?.toString() ?? '',
    );
    final lugar = TextEditingController(text: sesion?['lugar']?.toString() ?? '');
    final participantes = _miembrosGrupo.where((fila) => fila['grupo_id'].toString() == grupo['id'].toString()).map((fila) => fila['miembro_id'].toString()).toSet();
    if (participantes.isEmpty) participantes.add(grupo['responsable_miembro_id'].toString());
    var responsable = sesion?['responsable_miembro_id']?.toString() ??
        grupo['responsable_miembro_id'].toString();
    var fecha = DateTime.tryParse(sesion?['empieza_en']?.toString() ?? '')
            ?.toLocal() ??
        DateTime.now().add(const Duration(days: 7));
    if (fecha.isBefore(DateTime.now()) || sesion?['estado'] == 'cancelada') {
      fecha = DateTime.now().add(const Duration(days: 7));
    }
    final guardar = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, refrescar) => AlertDialog(
          title: Text(sesion == null ? 'Programar sesión' : 'Editar o reprogramar sesión'),
          content: SizedBox(
            width: 520,
            child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextField(controller: tema, decoration: const InputDecoration(labelText: 'Tema de estudio')),
              const SizedBox(height: 10),
              TextField(controller: descripcion, minLines: 2, maxLines: 4, decoration: const InputDecoration(labelText: 'Detalle o material para la sesión')),
              const SizedBox(height: 10),
              ListTile(contentPadding: EdgeInsets.zero, title: const Text('Fecha y hora'), subtitle: Text(_fechaHora(fecha)), trailing: const Icon(Icons.edit_calendar_outlined), onTap: () async {
                final dia = await showDatePicker(context: context, initialDate: fecha, firstDate: DateTime.now(), lastDate: DateTime(2100));
                if (dia == null || !context.mounted) return;
                final hora = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(fecha));
                if (hora == null || !context.mounted) return;
                refrescar(() => fecha = DateTime(dia.year, dia.month, dia.day, hora.hour, hora.minute));
              }),
              TextField(controller: lugar, decoration: const InputDecoration(labelText: 'Lugar (opcional)')),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(initialValue: responsable, decoration: const InputDecoration(labelText: 'Responsable de la sesión'), items: _miembrosDisponibles.where((m) => participantes.contains(m['miembro_id'].toString())).map((m) => DropdownMenuItem(value: m['miembro_id'].toString(), child: Text(m['nombre'].toString(), overflow: TextOverflow.ellipsis))).toList(), onChanged: (value) => refrescar(() => responsable = value ?? responsable)),
            ])),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancelar')),
            FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: Text(sesion == null ? 'Programar' : 'Guardar cambios')),
          ],
        ),
      ),
    );
    if (guardar != true || !mounted) { tema.dispose(); descripcion.dispose(); lugar.dispose(); return; }
    if (tema.text.trim().length < 3) { _mensaje('Escribe el tema de la sesión.'); tema.dispose(); descripcion.dispose(); lugar.dispose(); return; }
    setState(() => _guardando = true);
    try {
      final datos = {
        'tema': tema.text.trim(),
        'descripcion': descripcion.text.trim(),
        'empieza_en': fecha.toUtc().toIso8601String(),
        'lugar': lugar.text.trim(),
        'responsable_miembro_id': responsable,
        'actualizado_en': DateTime.now().toUtc().toIso8601String(),
      };
      if (sesion == null) {
        await _db.from('discipulado_sesiones').insert({
          ...datos,
          'organizacion_id': widget.organizacionId,
          'grupo_id': grupo['id'],
          'creado_por': _db.auth.currentUser!.id,
        });
      } else {
        await _db.from('discipulado_sesiones').update({
          ...datos,
          if (sesion['estado'] == 'cancelada') 'estado': 'programada',
          if (sesion['estado'] == 'cancelada') 'resultado': '',
        }).eq('id', sesion['id'].toString());
      }
      await _cargar();
      _mensaje(sesion == null
          ? 'Sesión guardada en el calendario general.'
          : 'Sesión actualizada en el calendario general.');
    } catch (e) {
      _mensaje('No se pudo programar la sesión: $e');
    } finally {
      tema.dispose(); descripcion.dispose(); lugar.dispose();
      if (mounted) setState(() => _guardando = false);
    }
  }

  Future<void> _actualizarEstadoSesion(Map<String, dynamic> sesion) async {
    if (!_puedeGestionar) return;
    var estado = sesion['estado']?.toString() ?? 'programada';
    final resultado = TextEditingController(
      text: sesion['resultado']?.toString() ?? '',
    );
    final guardar = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, refrescar) => AlertDialog(
          title: const Text('Actualizar sesión'),
          content: SizedBox(
            width: 480,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<String>(
                  initialValue: estado,
                  decoration: const InputDecoration(labelText: 'Estado'),
                  items: const [
                    DropdownMenuItem(value: 'programada', child: Text('Programada')),
                    DropdownMenuItem(value: 'realizada', child: Text('Realizada')),
                    DropdownMenuItem(value: 'cancelada', child: Text('Cancelada')),
                  ],
                  onChanged: (value) => refrescar(() => estado = value ?? estado),
                ),
                if (estado == 'realizada') ...[
                  const SizedBox(height: 12),
                  TextField(
                    controller: resultado,
                    minLines: 3,
                    maxLines: 5,
                    decoration: const InputDecoration(
                      labelText: 'Resumen de lo realizado',
                    ),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Guardar'),
            ),
          ],
        ),
      ),
    );
    if (guardar != true || !mounted) {
      resultado.dispose();
      return;
    }
    if (estado == 'realizada' && resultado.text.trim().length < 3) {
      _mensaje('Escribe un breve resumen de la sesión.');
      resultado.dispose();
      return;
    }
    try {
      await _db.from('discipulado_sesiones').update({
        'estado': estado,
        'resultado': estado == 'realizada' ? resultado.text.trim() : '',
        'actualizado_en': DateTime.now().toUtc().toIso8601String(),
      }).eq('id', sesion['id'].toString());
      await _cargar();
      _mensaje('Sesión actualizada.');
    } catch (e) {
      _mensaje('No se pudo actualizar la sesión: $e');
    } finally {
      resultado.dispose();
    }
  }

  Future<void> _pasarAsistencia(Map<String, dynamic> sesion, Map<String, dynamic> grupo) async {
    if (!_puedeGestionar) return;
    final integrantes = _miembrosGrupo.where((fila) => fila['grupo_id'].toString() == grupo['id'].toString()).toList();
    final estados = <String, String>{
      for (final fila in _asistencias.where((a) => a['sesion_id'].toString() == sesion['id'].toString()))
        fila['miembro_id'].toString(): fila['estado'].toString(),
    };
    final guardar = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(builder: (context, refrescar) => AlertDialog(
        title: Text('Asistencia · ${sesion['tema']}'),
        content: SizedBox(width: 520, height: (MediaQuery.sizeOf(context).height * 0.65).clamp(220.0, 500.0).toDouble(), child: ListView(children: integrantes.map((fila) {
          final id = fila['miembro_id'].toString();
          return ListTile(
            title: Text(_nombreMiembro(id)),
            subtitle: DropdownButton<String>(
              isExpanded: true,
              value: estados[id],
              hint: const Text('Selecciona asistencia'),
              items: const [
                DropdownMenuItem(value: 'asistio', child: Text('Asistió')),
                DropdownMenuItem(value: 'ausente', child: Text('Ausente')),
                DropdownMenuItem(value: 'justificada', child: Text('Ausencia justificada')),
              ],
              onChanged: (value) => refrescar(() { if (value == null) { estados.remove(id); } else { estados[id] = value; } }),
            ),
          );
        }).toList())),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('Guardar asistencia')),
        ],
      )),
    );
    if (guardar != true || !mounted) return;
    if (estados.length != integrantes.length) { _mensaje('Marca la asistencia de cada integrante antes de guardar.'); return; }
    setState(() => _guardando = true);
    try {
      await _db.from('discipulado_asistencias').upsert(
        estados.entries.map((entry) => {
          'organizacion_id': widget.organizacionId,
          'sesion_id': sesion['id'],
          'miembro_id': entry.key,
          'estado': entry.value,
          'registrado_por': _db.auth.currentUser!.id,
          'actualizado_en': DateTime.now().toUtc().toIso8601String(),
        }).toList(),
        onConflict: 'sesion_id,miembro_id',
      );
      await _cargar();
      _mensaje('Asistencia guardada.');
    } catch (e) {
      _mensaje('No se pudo guardar la asistencia: $e');
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  Future<void> _registrarAvance(Map<String, dynamic> grupo, Map<String, dynamic> integrante) async {
    if (!_puedeGestionar) return;
    final tema = TextEditingController();
    final nota = TextEditingController();
    var estado = 'en_curso';
    final guardar = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(builder: (context, refrescar) => AlertDialog(
        title: Text('Avance · ${_nombreMiembro(integrante['miembro_id'].toString())}'),
        content: SizedBox(width: 480, child: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: tema, decoration: const InputDecoration(labelText: 'Tema o etapa')),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(initialValue: estado, decoration: const InputDecoration(labelText: 'Estado'), items: const [DropdownMenuItem(value: 'pendiente', child: Text('Pendiente')), DropdownMenuItem(value: 'en_curso', child: Text('En curso')), DropdownMenuItem(value: 'completado', child: Text('Completado'))], onChanged: (value) => refrescar(() => estado = value ?? estado)),
          const SizedBox(height: 10),
          TextField(controller: nota, maxLines: 3, decoration: const InputDecoration(labelText: 'Nota privada del equipo (opcional)')),
        ])),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('Guardar avance')),
        ],
      )),
    );
    if (guardar != true || !mounted) { tema.dispose(); nota.dispose(); return; }
    if (tema.text.trim().length < 2) { _mensaje('Escribe el tema o etapa.'); tema.dispose(); nota.dispose(); return; }
    try {
      await _db.from('discipulado_avances').upsert({
        'organizacion_id': widget.organizacionId,
        'grupo_id': grupo['id'],
        'miembro_id': integrante['miembro_id'],
        'tema': tema.text.trim(),
        'estado': estado,
        'nota': nota.text.trim(),
        'actualizado_por': _db.auth.currentUser!.id,
        'actualizado_en': DateTime.now().toUtc().toIso8601String(),
      }, onConflict: 'grupo_id,miembro_id,tema');
      await _cargar();
    } catch (e) {
      _mensaje('No se pudo guardar el avance: $e');
    } finally {
      tema.dispose(); nota.dispose();
    }
  }

  String _resumenEstadisticasPeriodo(DateTime periodo) {
    final desde = DateTime(periodo.year, periodo.month);
    final hasta = DateTime(periodo.year, periodo.month + 1);
    final lineas = <String>[];
    for (final grupo in _grupos) {
      final grupoId = grupo['id'].toString();
      final sesionesMes = _sesiones.where((sesion) {
        if (sesion['grupo_id'].toString() != grupoId) return false;
        final fecha = DateTime.tryParse(sesion['empieza_en']?.toString() ?? '')
            ?.toLocal();
        return fecha != null && !fecha.isBefore(desde) && fecha.isBefore(hasta);
      }).toList();
      final idsSesiones = sesionesMes.map((s) => s['id'].toString()).toSet();
      final registros = _asistencias
          .where((a) => idsSesiones.contains(a['sesion_id'].toString()))
          .toList();
      final asistieron = registros.where((a) => a['estado'] == 'asistio').length;
      final ausentes = registros.where((a) => a['estado'] == 'ausente').length;
      final justificadas =
          registros.where((a) => a['estado'] == 'justificada').length;
      final porcentaje = registros.isEmpty
          ? 0
          : (asistieron * 100 / registros.length).round();
      final avancesMes = _avances.where((avance) {
        if (avance['grupo_id'].toString() != grupoId) return false;
        final actualizado = DateTime.tryParse(
          avance['actualizado_en']?.toString() ?? '',
        )?.toLocal();
        return actualizado != null &&
            !actualizado.isBefore(desde) &&
            actualizado.isBefore(hasta);
      }).toList();
      final completados =
          avancesMes.where((avance) => avance['estado'] == 'completado').length;
      lineas.add(
        '${grupo['nombre']}: ${sesionesMes.length} sesiones; $asistieron asistencias, $ausentes ausencias y $justificadas justificadas ($porcentaje% de asistencia registrada); ${avancesMes.length} avances actualizados, $completados completados.',
      );
    }
    return lineas.isEmpty
        ? 'No hay grupos registrados para este periodo.'
        : lineas.join('\n');
  }

  Future<void> _mostrarEstadisticas() async {
    if (!_puedeGestionar) return;
    final hoy = DateTime.now();
    final fecha = await showDatePicker(
      context: context,
      initialDate: hoy,
      firstDate: DateTime(2000),
      lastDate: hoy,
      helpText: 'Elige un día del mes que quieres revisar',
    );
    if (fecha == null || !mounted) return;
    final periodo = DateTime(fecha.year, fecha.month, 1);
    final resumen = _resumenEstadisticasPeriodo(periodo);
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('Estadísticas · ${_mes(periodo.month)} ${periodo.year}'),
        content: SizedBox(
          width: 600,
          height: (MediaQuery.sizeOf(context).height * 0.6)
              .clamp(220.0, 520.0)
              .toDouble(),
          child: ListView(
            children: resumen.split('\n').map((linea) {
              final partes = linea.split(': ');
              final nombre = partes.first;
              final detalle = partes.length > 1
                  ? partes.sublist(1).join(': ')
                  : '';
              return Card(
                child: ListTile(
                  leading: const Icon(Icons.analytics_outlined),
                  title: Text(nombre),
                  subtitle: Text(detalle),
                ),
              );
            }).toList(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cerrar'),
          ),
        ],
      ),
    );
  }

  Future<void> _enviarInforme({Map<String, dynamic>? existente}) async {
    if (!_esTitular || _cargoId == null || _miembroId == null) return;
    final hoy = DateTime.now();
    final mes = existente == null
        ? await showDatePicker(context: context, initialDate: hoy, firstDate: DateTime(2000), lastDate: hoy, helpText: 'Selecciona el mes del informe')
        : DateTime.tryParse(existente['periodo_mes'].toString());
    if (mes == null || !mounted) return;
    final periodo = DateTime(mes.year, mes.month, 1);
    final prev = _informes.where((fila) {
      final fecha = DateTime.tryParse(fila['periodo_mes'].toString());
      return fecha?.year == periodo.year && fecha?.month == periodo.month;
    }).firstOrNull;
    final contenido = TextEditingController(
      text: (existente ?? prev)?['contenido']?.toString() ??
          _resumenEstadisticasPeriodo(periodo),
    );
    final enviar = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('Informe de Discipulado · ${_mes(periodo.month)} ${periodo.year}'),
        content: SizedBox(width: 520, child: TextField(controller: contenido, minLines: 5, maxLines: 12, maxLength: 12000, decoration: const InputDecoration(labelText: 'Trabajo realizado, asistencia, avances y asuntos para Secretaría', alignLabelWithHint: true))),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancelar')),
          FilledButton.icon(onPressed: () => Navigator.pop(dialogContext, true), icon: const Icon(Icons.send_outlined), label: const Text('Enviar a Secretaría')),
        ],
      ),
    );
    if (enviar != true) { contenido.dispose(); return; }
    if (contenido.text.trim().length < 10) { _mensaje('Escribe un informe con al menos diez caracteres.'); contenido.dispose(); return; }
    try {
      final target = existente ?? prev;
      if (target != null) {
        await _db.from('organizacion_informes_mensuales_cargos').update({
          'contenido': contenido.text.trim(),
          'responsable_nombre': _miNombre,
          'enviado_en': DateTime.now().toUtc().toIso8601String(),
        }).eq('id', target['id'].toString());
      } else {
        await _db.from('organizacion_informes_mensuales_cargos').insert({
          'organizacion_id': widget.organizacionId,
          'periodo_mes': '${periodo.year}-${periodo.month.toString().padLeft(2, '0')}-01',
          'cargo_id': _cargoId,
          'miembro_id': _miembroId,
          'cargo_nombre': _cargoNombre,
          'responsable_nombre': _miNombre,
          'contenido': contenido.text.trim(),
          'enviado_por': _db.auth.currentUser!.id,
        });
      }
      await _cargar();
      _mensaje('Informe enviado a Secretaría.');
    } catch (e) {
      _mensaje('No se pudo enviar el informe: $e');
    } finally {
      contenido.dispose();
    }
  }

  String _mes(int mes) => const ['enero','febrero','marzo','abril','mayo','junio','julio','agosto','septiembre','octubre','noviembre','diciembre'][mes - 1];

  String _fechaHora(Object? valor) {
    final fecha = DateTime.tryParse(valor?.toString() ?? '')?.toLocal();
    if (fecha == null) return 'Fecha pendiente';
    return '${fecha.day.toString().padLeft(2, '0')}/${fecha.month.toString().padLeft(2, '0')}/${fecha.year} · ${fecha.hour.toString().padLeft(2, '0')}:${fecha.minute.toString().padLeft(2, '0')}';
  }

  String _estadoAsistencia(String estado) => switch (estado) {
    'asistio' => 'Asistió',
    'justificada' => 'Ausencia justificada',
    'ausente' => 'Ausente',
    _ => 'Sin registrar',
  };

  @override
  Widget build(BuildContext context) {
    if (_cargando) return const Scaffold(body: Center(child: CircularProgressIndicator()));
    final titulo = widget.modoEncargado
        ? 'Encargado de Discipulado'
        : 'Curso de Discipulado';
    if (_error != null) return Scaffold(appBar: AppBar(title: Text(titulo)), body: Center(child: Padding(padding: const EdgeInsets.all(24), child: Column(mainAxisSize: MainAxisSize.min, children: [Text(_error!, textAlign: TextAlign.center), const SizedBox(height: 12), FilledButton(onPressed: _cargar, child: const Text('Reintentar'))]))));
    return Scaffold(
      appBar: AppBar(title: Text(titulo), actions: [IconButton(tooltip: 'Actualizar', onPressed: _cargar, icon: const Icon(Icons.refresh))]),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 900),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Card(child: Padding(padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(widget.modoEncargado ? 'Administración del área' : 'Tu curso de Discipulado', style: Theme.of(context).textTheme.titleMedium), const SizedBox(height: 6), Text(widget.modoEncargado ? 'Administra materiales, grupos, sesiones y seguimiento. Las solicitudes de apoyo de esta cartera están en tu área de trabajo.' : 'Consulta los materiales publicados y la información de los grupos, sesiones y avances en los que participas.')])))
              ,
              Row(children: [Expanded(child: Text('Biblioteca de materiales', style: Theme.of(context).textTheme.titleMedium)), if (_puedeGestionar) IconButton.filledTonal(tooltip: 'Añadir material', onPressed: _guardando ? null : () => _guardarMaterial(), icon: const Icon(Icons.add))]),
              if (_materiales.isEmpty) const Card(child: ListTile(title: Text('Todavía no hay materiales publicados.'))),
              ..._materiales.map((fila) => Card(child: ListTile(
                leading: Icon(_tipoIcono(fila['tipo'].toString())),
                title: Text(fila['titulo'].toString()),
                subtitle: Text('${_tipoTexto(fila['tipo'].toString())}${fila['descripcion'].toString().trim().isEmpty ? '' : ' · ${fila['descripcion']}'}', maxLines: 3, overflow: TextOverflow.ellipsis),
                trailing: _puedeGestionar ? PopupMenuButton<String>(onSelected: (value) { if (value == 'editar') _guardarMaterial(material: fila); if (value == 'eliminar') _eliminarMaterial(fila); }, itemBuilder: (_) => const [PopupMenuItem(value: 'editar', child: Text('Editar')), PopupMenuItem(value: 'eliminar', child: Text('Eliminar'))]) : const Icon(Icons.open_in_new),
                onTap: () => _abrirEnlace(fila['enlace'].toString()),
              ))),
              const SizedBox(height: 20),
              Text('Grupos y sesiones', style: Theme.of(context).textTheme.titleMedium),
              if (_puedeGestionar)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      FilledButton.tonalIcon(
                        onPressed: _guardando ? null : _crearGrupo,
                        icon: const Icon(Icons.group_add_outlined),
                        label: const Text('Crear grupo manualmente'),
                      ),
                      OutlinedButton.icon(
                        onPressed: _guardando ? null : _crearGruposAutomaticos,
                        icon: const Icon(Icons.auto_awesome_outlined),
                        label: const Text('Formar grupos automáticamente'),
                      ),
                      OutlinedButton.icon(
                        onPressed: _mostrarEstadisticas,
                        icon: const Icon(Icons.analytics_outlined),
                        label: const Text('Estadísticas mensuales'),
                      ),
                    ],
                  ),
                ),
              if (_grupos.isEmpty) const Card(child: ListTile(title: Text('Aún no participas en un grupo de Discipulado.'), subtitle: Text('Los materiales de la biblioteca están disponibles para todos.'))),
              ..._grupos.map(_tarjetaGrupo),
              if (_esTitular) ...[
                const SizedBox(height: 20),
                Card(child: ListTile(leading: const Icon(Icons.assignment_outlined), title: const Text('Informe mensual a Secretaría'), subtitle: const Text('Enviar el trabajo, asistencia y avances del área.'), trailing: const Icon(Icons.chevron_right), onTap: () => _enviarInforme())),
                ..._informes.take(3).map((fila) => Card(child: ListTile(leading: const Icon(Icons.description_outlined), title: Text('${_mes(DateTime.parse(fila['periodo_mes'].toString()).month)} ${DateTime.parse(fila['periodo_mes'].toString()).year}'), subtitle: const Text('Informe enviado a Secretaría'), trailing: IconButton(tooltip: 'Corregir informe', onPressed: () => _enviarInforme(existente: fila), icon: const Icon(Icons.edit_outlined))))),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _tarjetaGrupo(Map<String, dynamic> grupo) {
    final grupoId = grupo['id'].toString();
    final integrantes = _miembrosGrupo.where((fila) => fila['grupo_id'].toString() == grupoId).toList();
    final sesiones = _sesiones.where((fila) => fila['grupo_id'].toString() == grupoId).toList();
    return Card(
      child: ExpansionTile(
        leading: const Icon(Icons.groups_2_outlined),
        title: Text(grupo['nombre'].toString()),
        subtitle: Text('${grupo['estado']} · Responsable: ${_nombreMiembro(grupo['responsable_miembro_id']?.toString())}'),
        trailing: _puedeGestionar
            ? PopupMenuButton<String>(
                tooltip: 'Opciones del grupo',
                onSelected: (opcion) {
                  if (opcion == 'eliminar') _eliminarGrupo(grupo);
                  if (opcion == 'estado') _cambiarEstadoGrupo(grupo);
                  if (opcion == 'responsable') _cambiarResponsable(grupo);
                },
                itemBuilder: (context) => [
                  PopupMenuItem(
                    value: 'estado',
                    child: Text(
                      grupo['estado'] == 'activo'
                          ? 'Pausar grupo'
                          : 'Reactivar grupo',
                    ),
                  ),
                  const PopupMenuItem(
                    value: 'responsable',
                    child: Text('Cambiar responsable'),
                  ),
                  const PopupMenuItem(
                    value: 'eliminar',
                    child: Text('Eliminar grupo'),
                  ),
                ],
              )
            : null,
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
        children: [
          if (grupo['descripcion'].toString().trim().isNotEmpty) Align(alignment: Alignment.centerLeft, child: Text(grupo['descripcion'].toString())),
          if (_puedeGestionar && grupo['estado'] == 'activo') Wrap(spacing: 8, children: [
            OutlinedButton.icon(onPressed: _guardando ? null : () => _editarParticipantes(grupo), icon: const Icon(Icons.people_outline), label: Text('Participantes (${integrantes.length})')),
            FilledButton.tonalIcon(onPressed: _guardando ? null : () => _programarSesion(grupo), icon: const Icon(Icons.event_outlined), label: const Text('Programar sesión')),
          ]),
          if (_puedeGestionar && grupo['estado'] == 'pausado')
            const Align(
              alignment: Alignment.centerLeft,
              child: Text('Grupo pausado. Reactívalo desde las opciones para continuar.'),
            ),

          if (_puedeGestionar) ...[
            const Divider(),
            Align(alignment: Alignment.centerLeft, child: Text('Seguimiento de participantes', style: Theme.of(context).textTheme.titleSmall)),
            ...integrantes.map((integrante) {
              final id = integrante['miembro_id'].toString();
              final avances = _avances.where((fila) => fila['grupo_id'].toString() == grupoId && fila['miembro_id'].toString() == id).toList();
              return ListTile(contentPadding: EdgeInsets.zero, title: Text(_nombreMiembro(id)), subtitle: Text(avances.isEmpty ? 'Sin avance registrado' : avances.map((fila) => '${fila['tema']}: ${fila['estado']}').join(' · ')), trailing: IconButton(tooltip: 'Registrar avance', onPressed: () => _registrarAvance(grupo, integrante), icon: const Icon(Icons.trending_up_outlined)));
            }),
          ] else ...[
            const Divider(),
            Text('Tu avance: ${_avances.where((fila) => fila['grupo_id'].toString() == grupoId && fila['miembro_id'].toString() == _miembroId).isEmpty ? 'Aún no está registrado' : _avances.where((fila) => fila['grupo_id'].toString() == grupoId && fila['miembro_id'].toString() == _miembroId).map((fila) => '${fila['tema']} · ${fila['estado']}').join(', ')}'),
          ],
          const Divider(),
          Align(alignment: Alignment.centerLeft, child: Text('Sesiones', style: Theme.of(context).textTheme.titleSmall)),
          if (sesiones.isEmpty) const ListTile(title: Text('Aún no hay sesiones programadas.')),
          ...sesiones.map((sesion) {
            final asist = _asistencias.where((a) => a['sesion_id'].toString() == sesion['id'].toString() && a['miembro_id'].toString() == _miembroId).firstOrNull;
            return ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(sesion['estado'] == 'cancelada' ? Icons.event_busy_outlined : Icons.event_available_outlined),
              title: Text(sesion['tema'].toString()),
              subtitle: Text('${_fechaHora(sesion['empieza_en'])}${sesion['lugar'].toString().trim().isEmpty ? '' : ' · ${sesion['lugar']}'}${_puedeGestionar ? '' : ' · Mi asistencia: ${asist == null ? 'Sin registrar' : _estadoAsistencia(asist['estado'].toString())}'}'),
              trailing: _puedeGestionar
                  ? PopupMenuButton<String>(
                      onSelected: (accion) {
                        if (accion == 'asistencia') {
                          _pasarAsistencia(sesion, grupo);
                        } else if (accion == 'editar') {
                          _programarSesion(grupo, sesion: sesion);
                        } else if (accion == 'estado') {
                          _actualizarEstadoSesion(sesion);
                        }
                      },
                      itemBuilder: (context) => [
                        if (sesion['estado'] != 'realizada')
                          const PopupMenuItem(
                            value: 'editar',
                            child: Text('Editar o reprogramar'),
                          ),
                        const PopupMenuItem(
                          value: 'asistencia',
                          child: Text('Pasar asistencia'),
                        ),
                        const PopupMenuItem(
                          value: 'estado',
                          child: Text('Actualizar estado o resultado'),
                        ),
                      ],
                    )
                  : null,
            );
          }),
        ],
      ),
    );
  }
}
