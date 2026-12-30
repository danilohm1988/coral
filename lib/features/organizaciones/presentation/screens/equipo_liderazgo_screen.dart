import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class EquipoLiderazgoScreen extends StatefulWidget {
  final String organizacionId;
  const EquipoLiderazgoScreen({super.key, required this.organizacionId});

  @override
  State<EquipoLiderazgoScreen> createState() => _EquipoLiderazgoScreenState();
}

class _EquipoLiderazgoScreenState extends State<EquipoLiderazgoScreen> {
  final _db = Supabase.instance.client;
  bool _cargando = true;
  bool _guardando = false;
  bool _puedeEditar = false;
  String? _error;
  List<Map<String, dynamic>> _cargos = [];
  List<Map<String, dynamic>> _miembros = [];
  List<Map<String, dynamic>> _areasAfinidad = [];
  Map<String, List<Map<String, dynamic>>> _apoyosPorCargo = {};

  /// Treat common ways of writing the same numbered cargo as equivalent so
  /// the automatic template does not recreate cargos added manually.
  String _claveNombreCargo(String nombre) {
    var texto = nombre.toLowerCase().trim();
    const reemplazos = {
      'á': 'a', 'é': 'e', 'í': 'i', 'ó': 'o', 'ú': 'u', 'ü': 'u',
    };
    reemplazos.forEach((buscar, reemplazar) {
      texto = texto.replaceAll(buscar, reemplazar);
    });
    texto = texto.replaceAll(RegExp(r'[^a-z0-9]+'), ' ').trim();
    texto = texto.replaceAll(
      RegExp(r'\b(1er|1ro|1ra|primer|primero|primera)\b'),
      '1',
    );
    texto = texto.replaceAll(
      RegExp(r'\b(2do|2da|segundo|segunda)\b'),
      '2',
    );
    texto = texto.replaceAll(
      RegExp(r'\b(3er|3ero|3era|3ro|3ra|tercer|tercero|tercera)\b'),
      '3',
    );
    texto = texto.replaceAll(
      RegExp(r'\b(4to|4ta|cuarto|cuarta)\b'),
      '4',
    );
    if (texto == 'directora del coral') return '1 directora del coral';
    if (texto == 'encargado de culto familiar') {
      return 'encargado de cultos familiares';
    }
    return texto;
  }

  static const _afinidades = <String, String>{
    'ALB': 'Dirección del coral', 'EVA': 'Evangelismo', 'LOG': 'Logística',
    'ENS': 'Enseñanza y cultos familiares', 'ADM': 'Multimedia',
  };
  @override
  void initState() { super.initState(); _cargar(); }

  Future<void> _cargar() async {
    setState(() { _cargando = true; _error = null; });
    try {
      final puedeEditar = await _db.rpc('coral_es_lider_org', params: {
        'p_organizacion_id': widget.organizacionId,
      }) as bool;
      final cargos = await _db.from('organizacion_cargos_directiva')
          .select('id, nombre, tareas, afinidad_codigo, permisos, asignado_miembro_id, equipo_apoyo_automatico, created_at')
          .eq('organizacion_id', widget.organizacionId).order('created_at');
      final miembros = await _db.from('organizacion_miembros')
          .select('id, usuario_id').eq('organizacion_id', widget.organizacionId).eq('estado', 'activo');
      final apoyos = await _db.from('organizacion_cargo_apoyos')
          .select('id, cargo_id, organizacion_miembro_id, permisos, asignacion_origen')
          .eq('organizacion_id', widget.organizacionId);
      final areasAfinidad = await _db.from('cuestionario_areas_servicio')
          .select('codigo, nombre, descripcion').eq('organizacion_id', widget.organizacionId)
          .eq('activo', true).order('orden');
      final uids = miembros.map((m) => m['usuario_id'].toString()).toSet().toList();
      final perfiles = uids.isEmpty ? <Map<String, dynamic>>[] :
          List<Map<String, dynamic>>.from(await _db.from('perfiles_miembros')
            .select('usuario_id, nombre_completo, foto_path').inFilter('usuario_id', uids));
      final perfilPorUsuario = {for (final p in perfiles) p['usuario_id'].toString(): p};
      // Some active members have not completed perfiles_miembros. Use the
      // existing public usuarios table as a name fallback where available.
      final usuariosSinPerfil = uids.where((id) => !perfilPorUsuario.containsKey(id)).toList();
      final usuarioPorId = <String, Map<String, dynamic>>{};
      if (usuariosSinPerfil.isNotEmpty) {
        try {
          final usuarios = await _db.from('usuarios').select('id, nombre, usuario').inFilter('id', usuariosSinPerfil);
          for (final usuario in usuarios) {
            usuarioPorId[usuario['id'].toString()] = Map<String, dynamic>.from(usuario);
          }
        } catch (_) {
          // Membership labels below still use a unique ID if this legacy table
          // is unavailable or its RLS does not allow the lookup.
        }
      }
      final perfilPorMiembro = {for (final m in miembros) m['id'].toString(): perfilPorUsuario[m['usuario_id'].toString()]};
      final listaMiembros = <Map<String, dynamic>>[];
      for (final m in miembros) {
        final usuarioId = m['usuario_id'].toString();
        final perfil = perfilPorUsuario[usuarioId];
        final usuario = usuarioPorId[usuarioId];
        final idCorto = usuarioId.length > 8 ? usuarioId.substring(0, 8) : usuarioId;
        final nombre = perfil?['nombre_completo']?.toString().trim();
        final nombreUsuario = usuario?['nombre']?.toString().trim();
        final alias = usuario?['usuario']?.toString().trim();
        listaMiembros.add({'id': m['id'].toString(), 'usuario_id': usuarioId,
          'nombre': nombre?.isNotEmpty == true ? nombre : nombreUsuario?.isNotEmpty == true ? nombreUsuario : alias?.isNotEmpty == true ? '@$alias' : 'Miembro sin perfil ($idCorto)'});
      }
      listaMiembros.sort((a,b) => (a['nombre'] as String).compareTo(b['nombre'] as String));
      final listaCargos = <Map<String, dynamic>>[];
      for (final c in cargos) {
        final fila = Map<String, dynamic>.from(c);
        final titularId = c['asignado_miembro_id']?.toString();
        Map<String, dynamic>? titular;
        for (final miembro in listaMiembros) {
          if (miembro['id'] == titularId) {
            titular = miembro;
            break;
          }
        }
        fila['persona_nombre'] = titular?['nombre'];
        listaCargos.add(fila);
      }
      final listaApoyos = <String, List<Map<String, dynamic>>>{};
      for (final apoyo in apoyos) {
        final fila = Map<String, dynamic>.from(apoyo);
        fila['nombre'] = perfilPorMiembro[apoyo['organizacion_miembro_id']?.toString()]?['nombre_completo']?.toString() ?? 'Miembro activo';
        (listaApoyos[fila['cargo_id'].toString()] ??= []).add(fila);
      }
      if (!mounted) return;
      setState(() { _miembros = listaMiembros; _cargos = listaCargos; _apoyosPorCargo = listaApoyos; _areasAfinidad = List<Map<String, dynamic>>.from(areasAfinidad); _puedeEditar = puedeEditar; _cargando = false; });
    } catch (e) {
      if (!mounted) return;
      setState(() { _error = e.toString(); _cargando = false; });
    }
  }

  Future<void> _editar([Map<String, dynamic>? existente]) async {
    final nombre = TextEditingController(text: existente?['nombre']?.toString() ?? '');
    final tareas = TextEditingController(text: existente?['tareas']?.toString() ?? '');
    final busquedaResponsable = TextEditingController();
    var asignado = existente?['asignado_miembro_id']?.toString();
    var buscandoResponsable = false;
    final guardar = await showDialog<bool>(context: context, builder: (dialogContext) => StatefulBuilder(builder: (context, refresh) {
      final media = MediaQuery.of(context);
      final alturaLista = (media.size.height - media.viewInsets.bottom - 300)
          .clamp(80.0, 220.0)
          .toDouble();
      return AlertDialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
      constraints: const BoxConstraints(maxWidth: 520),
      title: Text(existente == null ? 'Añadir cargo' : 'Editar cargo'),
      content: SizedBox(width: double.maxFinite, child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        TextField(controller: nombre, maxLength: 100, decoration: const InputDecoration(labelText: 'Nombre del cargo')),
        TextField(controller: tareas, minLines: 2, maxLines: 5, maxLength: 2000, decoration: const InputDecoration(labelText: 'Trabajo y responsabilidades')),
        const SizedBox(height: 12),
        Card(child: Padding(padding: const EdgeInsets.all(12), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Persona responsable', style: Theme.of(context).textTheme.titleSmall),
          if (_miembros.isEmpty)
            const Padding(padding: EdgeInsets.only(top: 8), child: Text('Aún no hay miembros activos para asignar a este cargo.'))
          else if (buscandoResponsable) ...[
            const SizedBox(height: 8),
            TextField(
              controller: busquedaResponsable,
              autofocus: true,
              decoration: const InputDecoration(
                labelText: 'Buscar persona responsable',
                prefixIcon: Icon(Icons.search),
                border: OutlineInputBorder(),
              ),
              onChanged: (_) => refresh(() {}),
            ),
            const SizedBox(height: 8),
            SizedBox(
              height: alturaLista,
              child: Builder(builder: (context) {
                final consulta = busquedaResponsable.text.trim().toLowerCase();
                final resultados = _miembros.where((miembro) =>
                  (miembro['nombre'] as String).toLowerCase().contains(consulta)).toList();
                if (resultados.isEmpty) {
                  return const Center(child: Text('No se encontraron miembros.'));
                }
                return ListView.builder(
                  itemCount: resultados.length,
                  itemBuilder: (context, index) {
                    final miembro = resultados[index];
                    final id = miembro['id'] as String;
                    return ListTile(
                      dense: true,
                      leading: Icon(id == asignado ? Icons.radio_button_checked : Icons.person_outline),
                      title: Text(miembro['nombre'] as String),
                      onTap: () => refresh(() {
                        asignado = id;
                        buscandoResponsable = false;
                        busquedaResponsable.clear();
                      }),
                    );
                  },
                );
              }),
            ),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: () => refresh(() {
                  buscandoResponsable = false;
                  busquedaResponsable.clear();
                }),
                child: const Text('Cancelar búsqueda'),
              ),
            ),
          ]
          else
            OutlinedButton.icon(
              icon: const Icon(Icons.person_search_outlined),
              label: Text(asignado == null ? 'Buscar persona responsable' :
                _miembros.firstWhere((m) => m['id'] == asignado, orElse: () => {'nombre': 'Miembro activo'})['nombre'] as String),
              onPressed: () => refresh(() => buscandoResponsable = true),
            ),
            if (asignado != null) TextButton(onPressed: () => refresh(() => asignado = null), child: const Text('Dejar cargo vacante')),
        ]))),
      ]))),
      actions: [TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancelar')), FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('Guardar'))],
    );
    }));
    if (guardar != true) { nombre.dispose(); tareas.dispose(); busquedaResponsable.dispose(); return; }
    if (nombre.text.trim().length < 2) { _mensaje('Escribe el nombre del cargo.'); nombre.dispose(); tareas.dispose(); busquedaResponsable.dispose(); return; }
    final userId = _db.auth.currentUser?.id;
    if (userId == null) { _mensaje('La sesión terminó. Inicia sesión nuevamente.'); nombre.dispose(); tareas.dispose(); busquedaResponsable.dispose(); return; }
    setState(() => _guardando = true);
    try {
      final nombreCargo = nombre.text.trim();
      final permisos = _permisosInicialesCargo(nombreCargo);
      final datos = {'nombre': nombreCargo, 'tareas': tareas.text.trim(), 'permisos': permisos, 'asignado_miembro_id': asignado, 'updated_at': DateTime.now().toUtc().toIso8601String()};
      if (existente == null) {
        await _db.from('organizacion_cargos_directiva').insert({...datos, 'afinidad_codigo': null, 'equipo_apoyo_automatico': false, 'organizacion_id': widget.organizacionId, 'creado_por': userId});
      } else {
        await _db.from('organizacion_cargos_directiva').update(datos).eq('id', existente['id'].toString());
      }
      await _cargar();
      _mensaje('Cargo guardado.');
    } catch (e) { _mensaje('No se pudo guardar: $e'); }
    finally { nombre.dispose(); tareas.dispose(); busquedaResponsable.dispose(); if (mounted) setState(() => _guardando = false); }
  }

  List<String> _permisosInicialesCargo(String nombre) {
    final normalizado = nombre
        .toLowerCase()
        .replaceAll('á', 'a')
        .replaceAll('é', 'e')
        .replaceAll('í', 'i')
        .replaceAll('ó', 'o')
        .replaceAll('ú', 'u');
    if (normalizado.contains('tesorer')) return ['tesoreria'];
    if (normalizado.contains('3era directora del coral') ||
        normalizado.contains('3ra directora del coral') ||
        normalizado.contains('3er directora del coral') ||
        normalizado.contains('tercera directora del coral') ||
        normalizado.contains('tercer directora del coral')) {
      // La autorización de integrantes se resuelve por el cargo titular;
      // este valor no está dentro de la lista permitida por la tabla.
      return [];
    }
    if (normalizado.contains('4ta directora del coral') ||
        normalizado.contains('4to directora del coral') ||
        normalizado.contains('cuarta directora del coral') ||
        normalizado.contains('cuarto directora del coral')) {
      return [];
    }
    if (normalizado.contains('1ra directora del coral') ||
        normalizado.contains('1er directora del coral') ||
        normalizado.contains('primera directora del coral') ||
        normalizado.contains('primer directora del coral') ||
        normalizado.contains('2da directora del coral') ||
        normalizado.contains('2do directora del coral') ||
        normalizado.contains('segunda directora del coral') ||
        normalizado.contains('segundo directora del coral') ||
        normalizado == 'directora del coral' ||
        normalizado.contains('lider de musicos') ||
        normalizado.contains('lider de alabanza')) {
      return ['coro'];
    }
    return [];
  }

  Future<void> _borrar(Map<String, dynamic> cargo) async {
    final confirmar = await showDialog<bool>(context: context, builder: (context) => AlertDialog(
      title: const Text('Eliminar cargo'), content: Text('¿Eliminar “${cargo['nombre']}” y liberar a la persona asignada?'),
      actions: [TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Volver')), FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Eliminar'))],
    ));
    if (confirmar != true) return;
    try { await _db.from('organizacion_cargos_directiva').delete().eq('id', cargo['id'].toString()); await _cargar(); }
    catch (e) { _mensaje('No se pudo eliminar: $e'); }
  }

  Future<void> _crearAutomaticamente() async {
    await showModalBottomSheet<void>(context: context, builder: (context) => SafeArea(child: Padding(
      padding: const EdgeInsets.all(20),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Crear cargos automáticamente', style: Theme.of(context).textTheme.titleLarge),
        ListTile(leading: const Icon(Icons.groups_2_outlined), title: const Text('Crear mi mesa directiva'), subtitle: const Text('Compara los cargos existentes y agrega solo los que faltan.'), onTap: () { Navigator.pop(context); _crearPlantilla(); }),
        ListTile(leading: const Icon(Icons.auto_awesome_outlined), title: const Text('Crear equipos desde afinidades'), subtitle: const Text('Crea un cargo para cada afinidad con miembros evaluados.'), onTap: () { Navigator.pop(context); _crearDesdeAfinidades(); }),
      ]),
    )));
  }

  Future<void> _crearPlantilla() async {
    // A rapid second tap must not start another compare/insert pass while the
    // first one is still running.
    if (_guardando) return;
    const tareasSegundoLider =
        'Apoyar al primer líder en la coordinación general; dar seguimiento '
        'al avance de las tareas que le reporten y reemplazarlo cuando no '
        'esté disponible.';
    const tareasTercerLider =
        'Apoyar la coordinación de actividades y el seguimiento de los '
        'miembros; trabajar en los cargos que tenga asignados y comunicar '
        'sus avances al primer y segundo líder.';
    final plantilla = <Map<String, dynamic>>[
      {'nombre':'Segundo líder','afinidad_codigo':null,'equipo_apoyo_automatico':false,'tareas':tareasSegundoLider},
      {'nombre':'Tercer líder','afinidad_codigo':null,'equipo_apoyo_automatico':false,'tareas':tareasTercerLider},
      {'nombre':'1ra directora del coral','afinidad_codigo':null,'equipo_apoyo_automatico':false,'tareas':'Dirigir y coordinar el trabajo general del coral; definir el plan de ensayos y presentaciones; coordinar el repertorio con líderes de músicos y alabanza; tomar las decisiones generales.'},
      {'nombre':'2da directora del coral','afinidad_codigo':null,'equipo_apoyo_automatico':false,'tareas':'Apoyar y suplir a la primera directora; colaborar en ensayos, asistencia y seguimiento de ausencias, conservando las funciones actuales de dirección.'},
      {'nombre':'3era directora del coral','afinidad_codigo':null,'equipo_apoyo_automatico':false,'tareas':'Mantener al día la lista de integrantes, sus rangos de voz y músicos; apoyar la selección y el seguimiento de solistas en coordinación con la primera y segunda directora.'},
      {'nombre':'4ta directora del coral','afinidad_codigo':null,'equipo_apoyo_automatico':false,'tareas':'Coordinar en el calendario general las actividades del coral, las invitaciones de otras iglesias y el aniversario; dar seguimiento a fecha, hora, lugar, responsable y resultado.'},
      {'nombre':'1er líder de músicos','afinidad_codigo':null,'equipo_apoyo_automatico':false,'tareas':'Coordinar a los músicos, organizar ensayos instrumentales y preparar la participación musical de las actividades.'},
      {'nombre':'2do líder de músicos','afinidad_codigo':null,'equipo_apoyo_automatico':false,'tareas':'Apoyar al primer líder de músicos, dar seguimiento a los instrumentistas y cubrir la coordinación cuando sea necesario.'},
      {'nombre':'1er líder de alabanza','afinidad_codigo':null,'equipo_apoyo_automatico':false,'tareas':'Coordinar a los vocalistas, organizar los grupos de alabanza y preparar los cantos para las actividades.'},
      {'nombre':'2do líder de alabanza','afinidad_codigo':null,'equipo_apoyo_automatico':false,'tareas':'Apoyar al primer líder de alabanza, dar seguimiento a los vocalistas y cubrir la coordinación cuando sea necesario.'},
      {'nombre':'Tesorero 1','afinidad_codigo':null,'equipo_apoyo_automatico':false,'tareas':'Registrar ingresos y gastos, cuidar el fondo y presentar informes.'},
      {'nombre':'Tesorero 2','afinidad_codigo':null,'equipo_apoyo_automatico':false,'tareas':'Registrar ingresos y gastos, cuidar el fondo y presentar informes.'},
      {'nombre':'Secretaria 1','afinidad_codigo':null,'equipo_apoyo_automatico':false,'tareas':'Registrar acuerdos, asistencia, avisos y seguimiento de tareas.'},
      {'nombre':'Secretaria 2','afinidad_codigo':null,'equipo_apoyo_automatico':false,'tareas':'Registrar acuerdos, asistencia, avisos y seguimiento de tareas.'},
      {'nombre':'Encargado de evangelismo','afinidad_codigo':'EVA','equipo_apoyo_automatico':true,'tareas':'Coordinar salidas, invitaciones y actividades de evangelismo.'},
      {'nombre':'Encargado de discipulado','afinidad_codigo':'ENS','equipo_apoyo_automatico':true,'tareas':'Organizar el discipulado y acompañar el crecimiento espiritual.'},
      {'nombre':'Encargado de consolidación y nuevos convertidos','afinidad_codigo':'ENS','equipo_apoyo_automatico':true,'tareas':'Contactar, integrar y acompañar a nuevos convertidos.'},
      {'nombre':'Encargado de ayunos y vigilias','afinidad_codigo':'AYV','equipo_apoyo_automatico':true,'tareas':'Planificar ayunos, vigilias y turnos de oración.'},
      {'nombre':'Encargado de logística','afinidad_codigo':'LOG','equipo_apoyo_automatico':true,'tareas':'Coordinar materiales, espacio, transporte y preparación de actividades.'},
      {'nombre':'Encargado de intercesión','afinidad_codigo':'INT','equipo_apoyo_automatico':true,'tareas':'Recibir peticiones y coordinar tiempos de intercesión.'},
      {'nombre':'Encargado de redes sociales','afinidad_codigo':'ADM','equipo_apoyo_automatico':true,'tareas':'Coordinar publicaciones y comunicación digital.'},
      {'nombre':'Encargado de decoración y ambientación','afinidad_codigo':'DEC','equipo_apoyo_automatico':true,'tareas':'Planificar la decoración de las actividades, preparar el espacio y cuidar los materiales del área.'},
      {'nombre':'Encargado de multimedia y proyección','afinidad_codigo':'MUL','equipo_apoyo_automatico':true,'tareas':'Preparar y coordinar letras, presentaciones y proyección para cultos y actividades.'},
      {'nombre':'Encargado de refrigerio','afinidad_codigo':'REF','equipo_apoyo_automatico':true,'tareas':'Organizar el menú y el equipo de refrigerio, calcular ingredientes, coordinar la preparación y el servicio, y enviar al tesorero la solicitud de compra de ingredientes.'},
      {'nombre':'Encargado de cultos familiares','afinidad_codigo':null,'equipo_apoyo_automatico':false,'tareas':'Planificar y coordinar los cultos familiares, organizar responsables y dar seguimiento a sus actividades.'},
    ];
    try {
      setState(() => _guardando = true);
      final usuarioId = _db.auth.currentUser?.id;
      if (usuarioId == null) {
        throw Exception('La sesión terminó. Inicia sesión nuevamente.');
      }

      // Read the organization’s current cargos first. Names are normalized so
      // capitalization, accents, and common ordinal spellings do not create a
      // second copy of a cargo that is already present.
      final existentes = await _db.from('organizacion_cargos_directiva')
          .select('id, nombre, tareas')
          .eq('organizacion_id', widget.organizacionId);
      final cargosExistentesPorNombre = <String, Map<String, dynamic>>{};
      for (final existente in existentes) {
        final clave = _claveNombreCargo(
          existente['nombre']?.toString() ?? '',
        );
        if (clave.isNotEmpty) cargosExistentesPorNombre.putIfAbsent(clave, () => existente);
      }
      final nombresExistentes = cargosExistentesPorNombre.keys.toSet();
      const tareasAnteriores = {
        '2 lider': 'Apoyar la dirección general y coordinar a los demás responsables.',
        '3 lider': 'Apoyar la coordinación y dar seguimiento a los equipos.',
      };
      const tareasActuales = {
        '2 lider': tareasSegundoLider,
        '3 lider': tareasTercerLider,
      };
      var agregados = 0;
      var omitidos = 0;
      var responsabilidadesActualizadas = 0;
      for (final cargo in plantilla) {
        final clave = _claveNombreCargo(cargo['nombre'].toString());
        if (!nombresExistentes.add(clave)) {
          omitidos++;
          final existente = cargosExistentesPorNombre[clave];
          final descripcionAnterior = tareasAnteriores[clave];
          final descripcionActual = tareasActuales[clave];
          if (existente != null &&
              descripcionAnterior != null &&
              descripcionActual != null &&
              existente['tareas']?.toString().trim() == descripcionAnterior) {
            await _db
                .from('organizacion_cargos_directiva')
                .update({'tareas': descripcionActual})
                .eq('id', existente['id'].toString());
            responsabilidadesActualizadas++;
          }
          continue;
        }
        await _db.from('organizacion_cargos_directiva').insert({
          ...cargo,
          'organizacion_id': widget.organizacionId,
          'permisos': _permisosInicialesCargo(cargo['nombre'].toString()),
          'creado_por': usuarioId,
        });
        agregados++;
      }
      await _cargar();
      _mensaje(
        'Mesa directiva actualizada: $agregados cargos agregados y '
        '$omitidos ya existentes omitidos; '
        '$responsabilidadesActualizadas responsabilidades actualizadas. '
        'Asigna titulares para que '
        'puedan consultar tareas y usar el calendario compartido.',
      );
    } catch (e) { _mensaje('No se pudo crear la mesa: $e'); }
    finally { if (mounted) setState(() => _guardando = false); }
  }

  Future<void> _crearDesdeAfinidades() async {
    try {
      setState(() => _guardando = true);
      final filas = await _db.rpc('coral_listar_asignaciones', params: {'p_organizacion_id': widget.organizacionId});
      final codigosAreas = _areasAfinidad.map((a) => a['codigo'].toString()).toSet();
      final codigos = <String>{for (final f in filas as List) if (codigosAreas.contains(f['afinidad_sugerida']?.toString()) && ((f['puntuacion_sugerida'] as num?)?.toDouble() ?? 0) > 0) f['afinidad_sugerida'].toString()};
      if (codigos.isEmpty) { _mensaje('Todavía no hay miembros con cuestionario completado para generar equipos.'); return; }
      final existentes = await _db.from('organizacion_cargos_directiva').select('afinidad_codigo').eq('organizacion_id', widget.organizacionId);
      final afinidadesExistentes = existentes.map((e) => e['afinidad_codigo']?.toString()).toSet();
      for (final codigo in codigos) {
        if (afinidadesExistentes.contains(codigo)) continue;
        final area = _areasAfinidad.firstWhere((a) => a['codigo'].toString() == codigo);
        await _db.from('organizacion_cargos_directiva').insert({'organizacion_id': widget.organizacionId, 'nombre': 'Equipo de ${area['nombre']}', 'tareas': 'Coordinar el equipo de ${area['nombre']}.', 'afinidad_codigo': codigo, 'equipo_apoyo_automatico': true, 'permisos': <String>[], 'creado_por': _db.auth.currentUser!.id});
      }
      await _cargar();
      _mensaje('Se crearon los equipos sugeridos por afinidad.');
    } catch (e) { _mensaje('No se pudieron generar los equipos: $e'); }
    finally { if (mounted) setState(() => _guardando = false); }
  }

  void _mensaje(String texto) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(texto))); }

  String _nombreAfinidad(String codigo) {
    for (final area in _areasAfinidad) {
      if (area['codigo']?.toString() == codigo) return area['nombre']?.toString() ?? codigo;
    }
    return _afinidades[codigo] ?? codigo;
  }

  bool _esCargoCultosFamiliares(Map<String, dynamic> cargo) =>
      _claveNombreCargo(cargo['nombre']?.toString() ?? '') ==
      'encargado de cultos familiares';

  Future<void> _agregarColaboradorCultos(
    Map<String, dynamic> cargo,
  ) async {
    if (!_puedeEditar || _guardando) return;
    final cargoId = cargo['id'].toString();
    final actuales = _apoyosPorCargo[cargoId] ?? const <Map<String, dynamic>>[];
    if (actuales.length >= 3) {
      _mensaje('Cultos familiares permite exactamente tres colaboradores manuales.');
      return;
    }
    final asignadoId = cargo['asignado_miembro_id']?.toString();
    final idsActuales = actuales.map((a) => a['organizacion_miembro_id'].toString()).toSet();
    final candidatos = _miembros.where((m) =>
      m['id'].toString() != asignadoId && !idsActuales.contains(m['id'].toString())
    ).toList();
    if (candidatos.isEmpty) {
      _mensaje('No hay más miembros activos disponibles para asignar.');
      return;
    }
    final busqueda = TextEditingController();
    final elegido = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(builder: (context, refrescar) {
        final filtro = busqueda.text.trim().toLowerCase();
        final filtrados = candidatos.where((m) =>
          m['nombre'].toString().toLowerCase().contains(filtro)
        ).toList();
        return AlertDialog(
          title: Text('Colaborador ${actuales.length + 1} de 3'),
          content: SizedBox(
            width: 420,
            height: 400,
            child: Column(children: [
              TextField(
                controller: busqueda,
                autofocus: true,
                decoration: const InputDecoration(labelText: 'Buscar miembro activo', prefixIcon: Icon(Icons.search)),
                onChanged: (_) => refrescar(() {}),
              ),
              Expanded(child: ListView.builder(
                itemCount: filtrados.length,
                itemBuilder: (context, index) => ListTile(
                  title: Text(filtrados[index]['nombre'].toString()),
                  onTap: () => Navigator.pop(dialogContext, filtrados[index]),
                ),
              )),
            ]),
          ),
          actions: [TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Cancelar'))],
        );
      }),
    );
    busqueda.dispose();
    if (elegido == null || !mounted) return;
    try {
      setState(() => _guardando = true);
      await _db.from('organizacion_cargo_apoyos').insert({
        'organizacion_id': widget.organizacionId,
        'cargo_id': cargoId,
        'organizacion_miembro_id': elegido['id'],
        'permisos': <String>[],
        'creado_por': _db.auth.currentUser!.id,
        'asignacion_origen': 'manual',
      });
      await _cargar();
      _mensaje('Colaborador añadido a Cultos familiares.');
    } catch (e) {
      _mensaje('No se pudo añadir el colaborador: $e');
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  Future<void> _quitarColaboradorCultos(
    Map<String, dynamic> cargo,
    Map<String, dynamic> apoyo,
  ) async {
    if (!_puedeEditar || _guardando) return;
    try {
      setState(() => _guardando = true);
      await _db.from('organizacion_cargo_apoyos')
          .delete()
          .eq('organizacion_id', widget.organizacionId)
          .eq('cargo_id', cargo['id'].toString())
          .eq('organizacion_miembro_id', apoyo['organizacion_miembro_id'].toString());
      await _cargar();
      _mensaje('Colaborador retirado de Cultos familiares.');
    } catch (e) {
      _mensaje('No se pudo retirar el colaborador: $e');
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Directiva y equipos'), actions: [
      if (_puedeEditar) IconButton(tooltip: 'Crear automáticamente', onPressed: _guardando ? null : _crearAutomaticamente, icon: const Icon(Icons.auto_awesome_outlined)),
      IconButton(tooltip: 'Actualizar', onPressed: _cargar, icon: const Icon(Icons.refresh)),
    ]),
    floatingActionButton: _puedeEditar ? FloatingActionButton.extended(onPressed: _guardando ? null : () => _editar(), icon: const Icon(Icons.add), label: const Text('Añadir cargo')) : null,
    body: _cargando ? const Center(child: CircularProgressIndicator()) : _error != null
      ? Center(child: Padding(padding: const EdgeInsets.all(24), child: Column(mainAxisSize: MainAxisSize.min, children: [Text(_error!, textAlign: TextAlign.center), const SizedBox(height: 12), FilledButton(onPressed: _cargar, child: const Text('Reintentar'))])))
      : _cargos.isEmpty ? const Center(child: Padding(padding: EdgeInsets.all(28), child: Text('Crea los cargos de tu mesa directiva. Elige manualmente el titular de cada cargo y selecciona ayudantes o complétalos por afinidad.', textAlign: TextAlign.center)))
      : ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 96), children: [
          const Card(child: Padding(padding: EdgeInsets.all(14), child: Text('El titular de cada cargo se elige manualmente. En los cargos con equipo automático, Coral añade jóvenes activos cuya afinidad principal coincide y actualiza el equipo cuando completan el cuestionario.'))),
          ..._cargos.map((cargo) {
            final afinidad = cargo['afinidad_codigo']?.toString();
            final apoyos = _apoyosPorCargo[cargo['id'].toString()] ?? const <Map<String, dynamic>>[];
            return Card(child: ExpansionTile(
              leading: Icon(cargo['asignado_miembro_id'] == null ? Icons.person_search_outlined : Icons.badge_outlined),
              title: Text(cargo['nombre'].toString()),
              subtitle: Text(cargo['asignado_miembro_id'] == null ? 'Vacante' : cargo['persona_nombre']?.toString() ?? 'Miembro activo'),
              childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              children: [
                if ((cargo['tareas']?.toString() ?? '').isNotEmpty) Align(alignment: Alignment.centerLeft, child: Text('Trabajo: ${cargo['tareas']}')),
                if (afinidad != null) Align(alignment: Alignment.centerLeft, child: Text('Afinidad para vacante: ${_nombreAfinidad(afinidad)}')),
                const SizedBox(height: 8),
                Align(alignment: Alignment.centerLeft, child: Text('Ayudantes: ${apoyos.isEmpty ? 'Ninguno asignado' : apoyos.map((a) => a['nombre']).join(', ')}')),
                if (apoyos.isNotEmpty) ...apoyos.map((a) {
                  return Row(children: [
                    Expanded(child: Text('  • ${a['nombre']}')),
                    if (_puedeEditar && _esCargoCultosFamiliares(cargo))
                      IconButton(
                        tooltip: 'Quitar colaborador',
                        onPressed: _guardando ? null : () => _quitarColaboradorCultos(cargo, a),
                        icon: const Icon(Icons.remove_circle_outline),
                      ),
                  ]);
                }),
                if (_puedeEditar && _esCargoCultosFamiliares(cargo))
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: _guardando || apoyos.length >= 3
                          ? null
                          : () => _agregarColaboradorCultos(cargo),
                      icon: const Icon(Icons.person_add_alt_1_outlined),
                      label: Text('Añadir colaborador manual (${apoyos.length}/3)'),
                    ),
                  ),
                if (_puedeEditar) OverflowBar(alignment: MainAxisAlignment.end, children: [TextButton.icon(onPressed: _guardando ? null : () => _editar(cargo), icon: const Icon(Icons.edit_outlined), label: const Text('Editar cargo')), TextButton.icon(onPressed: _guardando ? null : () => _borrar(cargo), icon: const Icon(Icons.delete_outline), label: const Text('Eliminar'))]),
              ],
            ));
          }),
        ]),
  );
}
