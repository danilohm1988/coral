import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class RedesSocialesScreen extends StatefulWidget {
  const RedesSocialesScreen({
    super.key,
    required this.organizacionId,
    required this.cargoId,
  });

  final String organizacionId;
  final String cargoId;

  @override
  State<RedesSocialesScreen> createState() => _RedesSocialesScreenState();
}

class _RedesSocialesScreenState extends State<RedesSocialesScreen> {
  final _db = Supabase.instance.client;
  bool _cargando = true;
  bool _guardandoEquipo = false;
  bool _esTitular = false;
  bool _equipoConfigurado = false;
  String? _error;
  List<Map<String, dynamic>> _eventos = [];
  List<Map<String, dynamic>> _equipo = [];
  List<Map<String, dynamic>> _miembrosOrganizacion = [];
  List<Map<String, dynamic>> _sugerenciasAfinidad = [];
  List<Map<String, dynamic>> _solicitudes = [];
  List<Map<String, dynamic>> _comisionesCultos = [];
  Map<String, Map<String, dynamic>> _eventosCultos = {};
  List<Map<String, dynamic>> _tareas = [];
  Map<String, String> _nombresOrganizacion = {};
  Map<String, List<String>> _responsablesPorTarea = {};
  Set<String> _tareasAsignadasAMi = {};

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    try {
      final usuarioId = _db.auth.currentUser?.id;
      if (usuarioId == null) throw Exception('Inicia sesión para continuar.');
      final respuestas = await Future.wait<dynamic>(<Future<dynamic>>[
        _db
            .from('organizacion_miembros')
            .select('id')
            .eq('organizacion_id', widget.organizacionId)
            .eq('usuario_id', usuarioId)
            .eq('estado', 'activo')
            .maybeSingle(),
        _db
            .from('organizacion_cargos_directiva')
            .select('id, asignado_miembro_id')
            .eq('id', widget.cargoId)
            .eq('organizacion_id', widget.organizacionId)
            .maybeSingle(),
        _db.rpc(
          'coral_redes_sociales_equipo_info',
          params: {'p_organizacion_id': widget.organizacionId},
        ),
      ]);
      final membresia = respuestas[0] as Map<String, dynamic>?;
      final cargo = respuestas[1] as Map<String, dynamic>?;
      if (membresia == null || cargo == null) {
        throw Exception('No se encontró tu membresía o esta cartera.');
      }
      final esTitular =
          cargo['asignado_miembro_id']?.toString() ==
          membresia['id']?.toString();
      final miembrosEquipo = List<Map<String, dynamic>>.from(
        respuestas[2] as List? ?? const [],
      );
      final esEquipo = miembrosEquipo.any(
        (m) => m['miembro_id']?.toString() == membresia['id']?.toString(),
      );
      if (!esEquipo) {
        throw Exception(
          'Esta área solo está disponible para el equipo asignado.',
        );
      }
      final equipoConfigurado =
          await _db.rpc(
            'coral_redes_sociales_equipo_configurado',
            params: {'p_organizacion_id': widget.organizacionId},
          ) ==
          true;
      final respuestaAfinidad = await _db.rpc(
        'coral_redes_sociales_sugerencias_afinidad',
        params: {'p_organizacion_id': widget.organizacionId},
      );
      final sugerenciasAfinidad = List<Map<String, dynamic>>.from(
        respuestaAfinidad as List? ?? const [],
      );
      final miembrosOrganizacion = List<Map<String, dynamic>>.from(
        await _db
            .from('organizacion_miembros')
            .select('id, usuario_id')
            .eq('organizacion_id', widget.organizacionId)
            .eq('estado', 'activo'),
      );
      final usuarios = miembrosOrganizacion
          .map((miembro) => miembro['usuario_id']?.toString())
          .whereType<String>()
          .toSet()
          .toList();
      var perfiles = <Map<String, dynamic>>[];
      if (usuarios.isNotEmpty) {
        try {
          perfiles = List<Map<String, dynamic>>.from(
            await _db
                .from('perfiles_miembros')
                .select('usuario_id, nombre_completo')
                .inFilter('usuario_id', usuarios),
          );
        } catch (_) {
          perfiles = [];
        }
      }
      final nombrePorUsuario = <String, String>{
        for (final perfil in perfiles)
          perfil['usuario_id'].toString():
              perfil['nombre_completo']?.toString().trim() ?? '',
      };
      final nombresOrganizacion = <String, String>{
        for (final miembro in miembrosOrganizacion)
          miembro['id'].toString():
              nombrePorUsuario[miembro['usuario_id'].toString()]?.isNotEmpty ==
                  true
              ? nombrePorUsuario[miembro['usuario_id'].toString()]!
              : 'Miembro de la organización',
      };
      final eventos = List<Map<String, dynamic>>.from(
        await _db
            .from('organizacion_calendario_actividades')
            .select('id, titulo, empieza_en, estado')
            .eq('organizacion_id', widget.organizacionId)
            .neq('estado', 'cancelada')
            .order('empieza_en', ascending: false)
            .limit(100),
      );
      final solicitudes = List<Map<String, dynamic>>.from(
        await _db
            .from('organizacion_redes_sociales_solicitudes')
            .select('*')
            .eq('organizacion_id', widget.organizacionId)
            .order('creada_en', ascending: false),
      );
      final comisiones = List<Map<String, dynamic>>.from(
        await _db
            .from('cultos_familiares_comisiones')
            .select('id, evento_id, asignados_miembro_ids, detalle, estado')
            .eq('organizacion_id', widget.organizacionId)
            .eq('codigo', 'SOC'),
      );
      final cultoIds = comisiones
          .map((c) => c['evento_id'].toString())
          .toList();
      var eventosCultos = <Map<String, dynamic>>[];
      if (cultoIds.isNotEmpty) {
        eventosCultos = List<Map<String, dynamic>>.from(
          await _db
              .from('cultos_familiares_eventos')
              .select('id, titulo, empieza_en, lugar, estado, calendario_id')
              .eq('organizacion_id', widget.organizacionId)
              .inFilter('id', cultoIds),
        );
      }
      final tareas = List<Map<String, dynamic>>.from(
        await _db
            .from('organizacion_redes_sociales_tareas')
            .select('*')
            .eq('organizacion_id', widget.organizacionId)
            .order('creado_en', ascending: false),
      );
      final tareaIds = tareas.map((t) => t['id'].toString()).toList();
      var asignaciones = <Map<String, dynamic>>[];
      if (tareaIds.isNotEmpty) {
        asignaciones = List<Map<String, dynamic>>.from(
          await _db
              .from('organizacion_redes_sociales_tarea_personas')
              .select('tarea_id, organizacion_miembro_id')
              .eq('organizacion_id', widget.organizacionId)
              .inFilter('tarea_id', tareaIds),
        );
      }
      final nombres = <String, String>{};
      for (final miembro in miembrosEquipo) {
        nombres[miembro['miembro_id'].toString()] =
            miembro['nombre']?.toString() ?? 'Miembro';
      }
      final responsables = <String, List<String>>{};
      final asignadasAMi = <String>{};
      for (final fila in asignaciones) {
        final id = fila['tarea_id'].toString();
        if (fila['organizacion_miembro_id']?.toString() ==
            membresia['id']?.toString()) {
          asignadasAMi.add(id);
        }
        responsables
            .putIfAbsent(id, () => [])
            .add(
              nombres[fila['organizacion_miembro_id'].toString()] ??
                  'Miembro asignado',
            );
      }
      final cultosPorId = <String, Map<String, dynamic>>{
        for (final evento in eventosCultos) evento['id'].toString(): evento,
      };
      if (!mounted) return;
      setState(() {
        _esTitular = esTitular;
        _equipoConfigurado = equipoConfigurado;
        _eventos = eventos;
        _equipo = miembrosEquipo;
        _sugerenciasAfinidad = sugerenciasAfinidad;
        _miembrosOrganizacion = miembrosOrganizacion
            .map(
              (miembro) => {
                ...miembro,
                'nombre': nombresOrganizacion[miembro['id'].toString()],
              },
            )
            .toList();
        _nombresOrganizacion = nombresOrganizacion;
        _solicitudes = solicitudes;
        _comisionesCultos = comisiones;
        _eventosCultos = cultosPorId;
        _tareas = tareas;
        _responsablesPorTarea = responsables;
        _tareasAsignadasAMi = asignadasAMi;
        _error = null;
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

  String _tipo(Object? value) => switch (value?.toString()) {
    'anuncio' => 'Anuncio',
    'diseno' => 'Diseño o afiche',
    'fotografia' => 'Fotografía',
    'video' => 'Video',
    'transmision' => 'Transmisión',
    'podcast' => 'Podcast',
    _ => 'Otro',
  };

  String _estado(Object? value) => switch (value?.toString()) {
    'aceptada' => 'Aceptada',
    'rechazada' => 'No aceptada',
    'completada' => 'Atendida',
    'en_preparacion' => 'En preparación',
    'lista' => 'Lista',
    'publicada' => 'Publicada',
    'cancelada' => 'Cancelada',
    _ => 'Pendiente',
  };

  String _fecha(Object? value) {
    final fecha = DateTime.tryParse(value?.toString() ?? '')?.toLocal();
    if (fecha == null) return 'Sin fecha';
    return '${fecha.day.toString().padLeft(2, '0')}/${fecha.month.toString().padLeft(2, '0')}/${fecha.year}';
  }

  String _actividad(Object? id) {
    if (id == null) return 'Sin actividad vinculada';
    for (final evento in _eventos) {
      if (evento['id']?.toString() == id.toString()) {
        return evento['titulo']?.toString() ?? 'Actividad';
      }
    }
    return 'Actividad del calendario';
  }

  void _mensaje(String texto) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(texto)));
  }

  Future<void> _guardarEquipoManual() async {
    if (!_esTitular) return;
    final miembrosAfinidad = <String>{
      ..._equipo
          .where((miembro) => miembro['asignacion_origen'] == 'afinidad')
          .map((miembro) => miembro['miembro_id'].toString()),
      ..._sugerenciasAfinidad.map(
        (miembro) => miembro['miembro_id'].toString(),
      ),
    };
    final titularIds = _equipo
        .where((miembro) => miembro['es_titular'] == true)
        .map((miembro) => miembro['miembro_id'].toString())
        .toSet();
    final seleccionados = _equipo
        .where((miembro) => miembro['asignacion_origen'] == 'manual')
        .map((miembro) => miembro['miembro_id'].toString())
        .toSet();
    final guardar = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, refrescar) => AlertDialog(
          title: Text(
            _equipoConfigurado
                ? 'Editar equipo de Redes Sociales'
                : 'Guardar equipo inicial de Redes Sociales',
          ),
          content: SizedBox(
            width: 480,
            height: 520,
            child: Column(
              children: [
                const Text(
                  'Los miembros con afinidad de Redes Sociales se incluyen automáticamente. Elige aquí a tus colaboradores manuales. Puedes volver a editar esta lista cuando lo necesites.',
                ),
                const SizedBox(height: 12),
                Expanded(
                  child: ListView(
                    children: _miembrosOrganizacion
                        .where((miembro) {
                          final id = miembro['id'].toString();
                          return !miembrosAfinidad.contains(id) &&
                              !titularIds.contains(id);
                        })
                        .map((miembro) {
                          final id = miembro['id'].toString();
                          return CheckboxListTile(
                            value: seleccionados.contains(id),
                            title: Text(
                              miembro['nombre']?.toString() ?? 'Miembro',
                            ),
                            onChanged: (valor) => refrescar(() {
                              if (valor == true) {
                                seleccionados.add(id);
                              } else {
                                seleccionados.remove(id);
                              }
                            }),
                          );
                        })
                        .toList(),
                  ),
                ),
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
              child: const Text('Guardar equipo'),
            ),
          ],
        ),
      ),
    );
    if (guardar != true) return;
    setState(() => _guardandoEquipo = true);
    try {
      await _db.rpc(
        'coral_redes_sociales_configurar_equipo_inicial',
        params: {
          'p_organizacion_id': widget.organizacionId,
          'p_miembros_manuales': seleccionados.toList(),
        },
      );
      _mensaje(
        _equipoConfigurado
            ? 'Equipo de Redes Sociales actualizado.'
            : 'Equipo de Redes Sociales guardado.',
      );
      await _cargar();
    } catch (e) {
      _mensaje('No se pudo guardar el equipo: $e');
    } finally {
      if (mounted) setState(() => _guardandoEquipo = false);
    }
  }

  Future<List<Map<String, dynamic>>> _cargarEquipoGuardado() async {
    final apoyos = List<Map<String, dynamic>>.from(
      await _db
          .from('organizacion_cargo_apoyos')
          .select('organizacion_miembro_id, asignacion_origen')
          .eq('organizacion_id', widget.organizacionId)
          .eq('cargo_id', widget.cargoId),
    );
    final miembrosPorId = <String, Map<String, dynamic>>{
      for (final miembro in _miembrosOrganizacion)
        miembro['id'].toString(): miembro,
    };
    final equipo = <Map<String, dynamic>>[
      ..._equipo.where((miembro) => miembro['es_titular'] == true),
    ];
    final idsAgregados = equipo
        .map((miembro) => miembro['miembro_id'].toString())
        .toSet();
    for (final apoyo in apoyos) {
      final id = apoyo['organizacion_miembro_id'].toString();
      final miembro = miembrosPorId[id];
      if (miembro == null || !idsAgregados.add(id)) continue;
      equipo.add({
        'miembro_id': id,
        'nombre': miembro['nombre']?.toString() ?? 'Miembro',
        'asignacion_origen': apoyo['asignacion_origen']?.toString() ?? 'manual',
        'es_titular': false,
      });
    }
    return equipo;
  }

  Future<void> _crearTarea({Map<String, dynamic>? solicitud}) async {
    if (!_esTitular) return;
    try {
      final equipoGuardado = await _cargarEquipoGuardado();
      if (!mounted) return;
      setState(() {
        _equipo = equipoGuardado;
      });
    } catch (e) {
      _mensaje('No se pudo actualizar el equipo guardado: $e');
      return;
    }
    final titulo = TextEditingController(
      text: solicitud?['actividad_nombre']?.toString() ?? '',
    );
    final detalle = TextEditingController(
      text: solicitud?['detalle']?.toString() ?? '',
    );
    String tipo = solicitud?['tipo_trabajo']?.toString() ?? 'anuncio';
    String? actividadId = solicitud?['actividad_id']?.toString();
    DateTime? fechaLimite;
    final seleccionados = <String>{};
    final resultado = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, actualizarDialogo) => AlertDialog(
          title: Text(
            solicitud == null
                ? 'Nueva tarea de Redes Sociales'
                : 'Atender solicitud',
          ),
          content: SizedBox(
            width: 480,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  DropdownButtonFormField<String>(
                    initialValue: tipo,
                    decoration: const InputDecoration(
                      labelText: 'Tipo de trabajo',
                    ),
                    items: const [
                      DropdownMenuItem(
                        value: 'anuncio',
                        child: Text('Anuncio'),
                      ),
                      DropdownMenuItem(
                        value: 'diseno',
                        child: Text('Diseño o afiche'),
                      ),
                      DropdownMenuItem(
                        value: 'fotografia',
                        child: Text('Fotografía'),
                      ),
                      DropdownMenuItem(value: 'video', child: Text('Video')),
                      DropdownMenuItem(
                        value: 'transmision',
                        child: Text('Transmisión'),
                      ),
                      DropdownMenuItem(
                        value: 'podcast',
                        child: Text('Podcast'),
                      ),
                      DropdownMenuItem(value: 'otro', child: Text('Otro')),
                    ],
                    onChanged: (v) => actualizarDialogo(() => tipo = v ?? tipo),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: titulo,
                    decoration: const InputDecoration(
                      labelText: 'Nombre de la tarea o actividad',
                    ),
                    textCapitalization: TextCapitalization.sentences,
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String?>(
                    initialValue: actividadId,
                    decoration: const InputDecoration(
                      labelText: 'Actividad del calendario (opcional)',
                    ),
                    items: [
                      const DropdownMenuItem<String?>(
                        value: null,
                        child: Text('Sin actividad vinculada'),
                      ),
                      ..._eventos.map(
                        (e) => DropdownMenuItem<String?>(
                          value: e['id'].toString(),
                          child: Text(
                            e['titulo']?.toString() ?? 'Actividad',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                    ],
                    onChanged: (v) => actualizarDialogo(() => actividadId = v),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: detalle,
                    minLines: 2,
                    maxLines: 5,
                    decoration: const InputDecoration(
                      labelText: 'Qué hay que preparar o coordinar',
                    ),
                    textCapitalization: TextCapitalization.sentences,
                  ),
                  const SizedBox(height: 12),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: OutlinedButton.icon(
                      onPressed: () async {
                        final picked = await showDatePicker(
                          context: context,
                          initialDate: fechaLimite ?? DateTime.now(),
                          firstDate: DateTime.now(),
                          lastDate: DateTime.now().add(
                            const Duration(days: 730),
                          ),
                        );
                        if (picked != null) {
                          actualizarDialogo(() => fechaLimite = picked);
                        }
                      },
                      icon: const Icon(Icons.event_outlined),
                      label: Text(
                        fechaLimite == null
                            ? 'Añadir fecha límite'
                            : 'Fecha límite: ${_fecha(fechaLimite)}',
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      'Responsables del equipo guardado (${_equipo.length})',
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                  ),
                  if (_equipo.isEmpty)
                    const Padding(
                      padding: EdgeInsets.only(top: 8),
                      child: Text(
                        'El equipo guardado no tiene integrantes. Regresa a la sección Equipo de Redes Sociales y guarda sus miembros.',
                      ),
                    ),
                  ..._equipo.map((miembro) {
                    final id = miembro['miembro_id'].toString();
                    return CheckboxListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      value: seleccionados.contains(id),
                      title: Text(miembro['nombre']?.toString() ?? 'Miembro'),
                      onChanged: (marcado) => actualizarDialogo(() {
                        if (marcado == true) {
                          seleccionados.add(id);
                        } else {
                          seleccionados.remove(id);
                        }
                      }),
                    );
                  }),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('Guardar tarea'),
            ),
          ],
        ),
      ),
    );
    if (resultado != true) return;
    if (titulo.text.trim().length < 3) {
      _mensaje('Escribe el nombre de la tarea.');
      return;
    }
    try {
      if (solicitud != null && solicitud['estado'] == 'pendiente') {
        await _db.rpc(
          'coral_redes_sociales_responder_solicitud',
          params: {
            'p_solicitud_id': solicitud['id'],
            'p_estado': 'aceptada',
            'p_respuesta':
                'Solicitud aceptada; se organizó como tarea interna.',
          },
        );
      }
      await _db.rpc(
        'coral_redes_sociales_crear_tarea',
        params: {
          'p_actividad_id': actividadId,
          'p_solicitud_id': solicitud?['id'],
          'p_titulo': titulo.text.trim(),
          'p_tipo_trabajo': tipo,
          'p_detalle': detalle.text.trim(),
          'p_fecha_limite': fechaLimite?.toUtc().toIso8601String(),
          'p_responsables': seleccionados.toList(),
        },
      );
      _mensaje('Tarea guardada.');
      await _cargar();
    } catch (e) {
      _mensaje('No se pudo guardar la tarea: $e');
    }
  }

  Future<void> _responder(Map<String, dynamic> solicitud, String estado) async {
    final respuesta = TextEditingController();
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(
          estado == 'aceptada' ? 'Aceptar solicitud' : 'No aceptar solicitud',
        ),
        content: TextField(
          controller: respuesta,
          minLines: 2,
          maxLines: 4,
          decoration: const InputDecoration(labelText: 'Respuesta (opcional)'),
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
    );
    if (confirmar != true) return;
    try {
      await _db.rpc(
        'coral_redes_sociales_responder_solicitud',
        params: {
          'p_solicitud_id': solicitud['id'],
          'p_estado': estado,
          'p_respuesta': respuesta.text.trim(),
        },
      );
      await _cargar();
    } catch (e) {
      _mensaje('No se pudo responder: $e');
    }
  }

  Future<void> _asignarComisionCulto(Map<String, dynamic> comision) async {
    if (!_esTitular) return;
    final asignados = (comision['asignados_miembro_ids'] as List? ?? const [])
        .map((id) => id.toString())
        .toSet();
    final miembrosAfinidad = _sugerenciasAfinidad
        .map((miembro) => miembro['miembro_id'].toString())
        .toSet();
    asignados.addAll(miembrosAfinidad);
    final detalle = TextEditingController(
      text: comision['detalle']?.toString() ?? '',
    );
    final guardar = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, refrescar) => AlertDialog(
          title: const Text('Asignar equipo para el culto familiar'),
          content: SizedBox(
            width: 460,
            height: 430,
            child: Column(
              children: [
                TextField(
                  controller: detalle,
                  minLines: 2,
                  maxLines: 4,
                  maxLength: 3000,
                  decoration: const InputDecoration(
                    labelText: 'Trabajo de Redes Sociales para este culto',
                  ),
                ),
                const SizedBox(height: 8),
                const Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'Sugeridos automáticamente por afinidad del cuestionario',
                  ),
                ),
                Expanded(
                  child: ListView(
                    children: [
                      if (_sugerenciasAfinidad.isEmpty)
                        const ListTile(
                          dense: true,
                          leading: Icon(Icons.info_outline),
                          title: Text(
                            'Ningún miembro tiene esta afinidad como resultado principal.',
                          ),
                        ),
                      ..._sugerenciasAfinidad.map(
                        (miembro) => ListTile(
                          dense: true,
                          leading: const Icon(Icons.auto_awesome_outlined),
                          title: Text(
                            miembro['nombre']?.toString() ?? 'Miembro',
                          ),
                          subtitle: Text(
                            'Afinidad Redes Sociales · ${(miembro['puntuacion'] as num?)?.toStringAsFixed(0) ?? '0'}% · Se agrega automáticamente',
                          ),
                        ),
                      ),
                      const Divider(height: 24),
                      const ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        title: Text('Añadir manualmente'),
                        subtitle: Text(
                          'Puedes sumar a cualquier miembro activo para este culto.',
                        ),
                      ),
                      ..._miembrosOrganizacion
                          .where(
                            (miembro) => !miembrosAfinidad.contains(
                              miembro['id'].toString(),
                            ),
                          )
                          .map((miembro) {
                            final id = miembro['id'].toString();
                            return CheckboxListTile(
                              value: asignados.contains(id),
                              title: Text(
                                miembro['nombre']?.toString() ?? 'Miembro',
                              ),
                              onChanged: (valor) => refrescar(() {
                                if (valor == true) {
                                  asignados.add(id);
                                } else {
                                  asignados.remove(id);
                                }
                              }),
                            );
                          }),
                    ],
                  ),
                ),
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
              child: const Text('Enviar asignación'),
            ),
          ],
        ),
      ),
    );
    if (guardar != true) {
      detalle.dispose();
      return;
    }
    try {
      await _db
          .from('cultos_familiares_comisiones')
          .update({
            'asignados_miembro_ids': asignados.toList(),
            'detalle': detalle.text.trim(),
            'estado': asignados.isEmpty ? 'pendiente' : 'respondida',
            'actualizada_por': _db.auth.currentUser?.id,
            'actualizada_en': DateTime.now().toUtc().toIso8601String(),
          })
          .eq('id', comision['id'].toString());
      _mensaje('Equipo enviado al cronograma del culto familiar.');
      await _cargar();
    } catch (e) {
      _mensaje('No se pudo asignar el equipo: $e');
    } finally {
      detalle.dispose();
    }
  }

  Future<void> _cambiarEstado(Map<String, dynamic> tarea, String estado) async {
    try {
      await _db.rpc(
        'coral_redes_sociales_actualizar_tarea',
        params: {
          'p_tarea_id': tarea['id'],
          'p_estado': estado,
          'p_enlace_externo': '',
        },
      );
      await _cargar();
    } catch (e) {
      _mensaje('No se pudo actualizar la tarea: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_cargando) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (_error != null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Redes Sociales')),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(_error!, textAlign: TextAlign.center),
          ),
        ),
      );
    }
    final solicitudesAbiertas = _solicitudes
        .where((s) => s['estado'] == 'pendiente')
        .toList();
    return Scaffold(
      appBar: AppBar(
        title: const Text('Redes Sociales'),
        actions: [
          IconButton(
            tooltip: 'Actualizar',
            onPressed: _cargar,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _cargar,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Card(
              child: const ListTile(
                leading: Icon(Icons.task_alt_outlined),
                title: Text('Organización de tareas'),
                subtitle: Text(
                  'Coordina anuncios y materiales para las actividades. La publicación se realiza en las redes externas.',
                ),
              ),
            ),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Equipo de Redes Sociales',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      _equipoConfigurado
                          ? 'El equipo incluye a la persona titular, miembros asignados por afinidad y colaboradores manuales aprobados.'
                          : 'Guarda una vez los colaboradores manuales. Los miembros que califican por afinidad se incorporan automáticamente.',
                    ),
                    const SizedBox(height: 10),
                    if (_equipo.isEmpty)
                      const Text('Todavía no hay integrantes cargados.'),
                    ..._equipo.map((miembro) {
                      final origen = miembro['es_titular'] == true
                          ? 'Titular'
                          : miembro['asignacion_origen'] == 'afinidad'
                          ? 'Afinidad del cuestionario'
                          : 'Añadido al equipo';
                      return ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(
                          miembro['es_titular'] == true
                              ? Icons.star_outline
                              : miembro['asignacion_origen'] == 'afinidad'
                              ? Icons.auto_awesome_outlined
                              : Icons.person_outline,
                        ),
                        title: Text(miembro['nombre']?.toString() ?? 'Miembro'),
                        subtitle: Text(origen),
                      );
                    }),
                    if (_esTitular) ...[
                      const SizedBox(height: 8),
                      FilledButton.icon(
                        onPressed: _guardandoEquipo
                            ? null
                            : _guardarEquipoManual,
                        icon: _guardandoEquipo
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(Icons.group_add_outlined),
                        label: Text(
                          _equipoConfigurado
                              ? 'Editar equipo manual'
                              : 'Guardar equipo inicial',
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            if (_esTitular)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: FilledButton.icon(
                  onPressed: () => _crearTarea(),
                  icon: const Icon(Icons.add_task),
                  label: const Text('Crear tarea'),
                ),
              ),
            Text(
              'Solicitudes recibidas',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            if (_solicitudes.isEmpty)
              const Card(
                child: Padding(
                  padding: EdgeInsets.all(16),
                  child: Text('Todavía no hay solicitudes de otras áreas.'),
                ),
              ),
            ..._solicitudes.map(
              (s) => Card(
                child: ExpansionTile(
                  leading: Icon(
                    s['estado'] == 'pendiente'
                        ? Icons.mark_email_unread_outlined
                        : Icons.inbox_outlined,
                  ),
                  title: Text(s['actividad_nombre']?.toString() ?? 'Actividad'),
                  subtitle: Text(
                    '${s['solicitante_cargo_nombre']} · ${_tipo(s['tipo_trabajo'])} · ${_estado(s['estado'])}',
                  ),
                  childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  children: [
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Text(s['detalle']?.toString() ?? ''),
                    ),
                    if ((s['respuesta']?.toString() ?? '').isNotEmpty)
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: Text('Respuesta: ${s['respuesta']}'),
                        ),
                      ),
                    if (_esTitular && s['estado'] == 'pendiente')
                      Wrap(
                        spacing: 8,
                        children: [
                          OutlinedButton(
                            onPressed: () => _responder(s, 'rechazada'),
                            child: const Text('No aceptar'),
                          ),
                          FilledButton.icon(
                            onPressed: () => _crearTarea(solicitud: s),
                            icon: const Icon(Icons.add_task),
                            label: const Text('Aceptar y crear tarea'),
                          ),
                        ],
                      ),
                    if (_esTitular && s['estado'] == 'aceptada')
                      FilledButton.icon(
                        onPressed: () => _crearTarea(solicitud: s),
                        icon: const Icon(Icons.add_task),
                        label: const Text('Crear tarea'),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 18),
            Text(
              'Cultos familiares',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            if (_comisionesCultos.isEmpty)
              const Card(
                child: Padding(
                  padding: EdgeInsets.all(16),
                  child: Text(
                    'No hay solicitudes de Redes Sociales para cultos familiares.',
                  ),
                ),
              ),
            ..._comisionesCultos.map((comision) {
              final evento = _eventosCultos[comision['evento_id'].toString()];
              final lugar = evento?['lugar']?.toString().trim() ?? '';
              final asignados =
                  (comision['asignados_miembro_ids'] as List? ?? const [])
                      .map(
                        (id) =>
                            _nombresOrganizacion[id.toString()] ??
                            'Miembro asignado',
                      )
                      .toList();
              return Card(
                child: ExpansionTile(
                  leading: const Icon(Icons.home_work_outlined),
                  title: Text(
                    evento?['titulo']?.toString() ?? 'Culto familiar',
                  ),
                  subtitle: Text(
                    '${_fecha(evento?['empieza_en'])} · ${asignados.isEmpty ? 'Pendiente de asignación' : 'Equipo asignado'}',
                  ),
                  childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  children: [
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        'Lugar: ${lugar.isEmpty ? 'Sin lugar indicado' : lugar}',
                      ),
                    ),
                    const SizedBox(height: 6),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        'Responsables: ${asignados.isEmpty ? 'Sin asignar' : asignados.join(', ')}',
                      ),
                    ),
                    if ((comision['detalle']?.toString() ?? '').isNotEmpty)
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Text('Coordinación: ${comision['detalle']}'),
                        ),
                      ),
                    if (_esTitular && evento?['estado'] == 'programado')
                      Align(
                        alignment: Alignment.centerLeft,
                        child: OutlinedButton.icon(
                          onPressed: () => _asignarComisionCulto(comision),
                          icon: const Icon(Icons.group_add_outlined),
                          label: const Text('Asignar equipo y coordinar'),
                        ),
                      ),
                  ],
                ),
              );
            }),
            const SizedBox(height: 18),
            Text(
              'Tareas del equipo',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            if (_tareas.isEmpty)
              const Card(
                child: Padding(
                  padding: EdgeInsets.all(16),
                  child: Text(
                    'Todavía no hay tareas. Puedes crear una o atender una solicitud recibida.',
                  ),
                ),
              ),
            ..._tareas.map((t) {
              final estado = t['estado']?.toString() ?? 'pendiente';
              final responsables =
                  _responsablesPorTarea[t['id'].toString()] ?? const <String>[];
              final puedeActualizar =
                  _esTitular ||
                  _tareasAsignadasAMi.contains(t['id'].toString());
              final opciones = estado == 'pendiente'
                  ? const ['en_preparacion', 'cancelada']
                  : estado == 'en_preparacion'
                  ? const ['lista', 'cancelada']
                  : const <String>[];
              return Card(
                child: ExpansionTile(
                  leading: const Icon(Icons.assignment_outlined),
                  title: Text(t['titulo']?.toString() ?? 'Tarea'),
                  subtitle: Text(
                    '${_tipo(t['tipo_trabajo'])} · ${_estado(estado)}${t['fecha_limite'] == null ? '' : ' · Límite ${_fecha(t['fecha_limite'])}'}',
                  ),
                  childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  children: [
                    if ((t['detalle']?.toString() ?? '').isNotEmpty)
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Text(t['detalle'].toString()),
                      ),
                    const SizedBox(height: 6),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        'Actividad: ${_actividad(t['actividad_id'])}',
                      ),
                    ),
                    const SizedBox(height: 8),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        'Responsables: ${responsables.isEmpty ? 'Sin asignar' : responsables.join(', ')}',
                      ),
                    ),
                    if ((t['enlace_externo']?.toString() ?? '').isNotEmpty)
                      Align(
                        alignment: Alignment.centerLeft,
                        child: SelectableText('Enlace: ${t['enlace_externo']}'),
                      ),
                    if (opciones.isNotEmpty && puedeActualizar)
                      Wrap(
                        spacing: 8,
                        children: [
                          for (final opcion in opciones)
                            OutlinedButton(
                              onPressed: () => _cambiarEstado(t, opcion),
                              child: Text(switch (opcion) {
                                'en_preparacion' => 'En preparación',
                                'lista' => 'Marcar como lista',
                                'cancelada' => 'Cancelar tarea',
                                _ => 'Pendiente',
                              }),
                            ),
                        ],
                      ),
                  ],
                ),
              );
            }),
            if (solicitudesAbiertas.isNotEmpty) const SizedBox(height: 12),
          ],
        ),
      ),
    );
  }
}
