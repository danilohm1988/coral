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
  Map<String, List<Map<String, dynamic>>> _apoyosPorCargo = {};

  static const _afinidades = <String, String>{
    'ALB': 'Coro y música', 'EVA': 'Evangelismo', 'LOG': 'Logística',
    'ENS': 'Enseñanza y cultos familiares', 'ADM': 'Multimedia', 'CUI': 'Cocina',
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
          .select('id, cargo_id, organizacion_miembro_id, permisos')
          .eq('organizacion_id', widget.organizacionId);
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
      setState(() { _miembros = listaMiembros; _cargos = listaCargos; _apoyosPorCargo = listaApoyos; _puedeEditar = puedeEditar; _cargando = false; });
    } catch (e) {
      if (!mounted) return;
      setState(() { _error = e.toString(); _cargando = false; });
    }
  }

  Future<void> _editar([Map<String, dynamic>? existente]) async {
    final nombre = TextEditingController(text: existente?['nombre']?.toString() ?? '');
    final tareas = TextEditingController(text: existente?['tareas']?.toString() ?? '');
    var asignado = existente?['asignado_miembro_id']?.toString();
    final guardar = await showDialog<bool>(context: context, builder: (dialogContext) => StatefulBuilder(builder: (context, refresh) => AlertDialog(
      title: Text(existente == null ? 'Añadir cargo' : 'Editar cargo'),
      content: SizedBox(width: 520, child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        TextField(controller: nombre, maxLength: 100, decoration: const InputDecoration(labelText: 'Nombre del cargo')),
        TextField(controller: tareas, minLines: 2, maxLines: 5, maxLength: 2000, decoration: const InputDecoration(labelText: 'Trabajo y responsabilidades')),
        const SizedBox(height: 12),
        Card(child: Padding(padding: const EdgeInsets.all(12), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Persona responsable', style: Theme.of(context).textTheme.titleSmall),
          if (_miembros.isEmpty)
            const Padding(padding: EdgeInsets.only(top: 8), child: Text('Aún no hay miembros activos para asignar a este cargo.'))
          else
            OutlinedButton.icon(
              icon: const Icon(Icons.person_search_outlined),
              label: Text(asignado == null ? 'Buscar persona responsable' :
                _miembros.firstWhere((m) => m['id'] == asignado, orElse: () => {'nombre': 'Miembro activo'})['nombre'] as String),
              onPressed: () async {
                final elegido = await _buscarMiembro(context, asignado);
                if (elegido != null) refresh(() => asignado = elegido);
              },
            ),
            if (asignado != null) TextButton(onPressed: () => refresh(() => asignado = null), child: const Text('Dejar cargo vacante')),
        ]))),
      ]))),
      actions: [TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancelar')), FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('Guardar'))],
    )));
    if (guardar != true) { nombre.dispose(); tareas.dispose(); return; }
    if (nombre.text.trim().length < 2) { _mensaje('Escribe el nombre del cargo.'); nombre.dispose(); tareas.dispose(); return; }
    final userId = _db.auth.currentUser?.id;
    if (userId == null) { _mensaje('La sesión terminó. Inicia sesión nuevamente.'); nombre.dispose(); tareas.dispose(); return; }
    setState(() => _guardando = true);
    try {
      final tesorero = nombre.text.trim().toLowerCase().contains('tesorer');
      final datos = {'nombre': nombre.text.trim(), 'tareas': tareas.text.trim(), 'permisos': tesorero ? <String>['tesoreria'] : <String>[], 'asignado_miembro_id': asignado, 'updated_at': DateTime.now().toUtc().toIso8601String()};
      if (existente == null) {
        await _db.from('organizacion_cargos_directiva').insert({...datos, 'afinidad_codigo': null, 'equipo_apoyo_automatico': false, 'organizacion_id': widget.organizacionId, 'creado_por': userId});
      } else {
        await _db.from('organizacion_cargos_directiva').update(datos).eq('id', existente['id'].toString());
      }
      await _cargar();
      _mensaje('Cargo guardado.');
    } catch (e) { _mensaje('No se pudo guardar: $e'); }
    finally { nombre.dispose(); tareas.dispose(); if (mounted) setState(() => _guardando = false); }
  }

  Future<String?> _buscarMiembro(BuildContext context, String? seleccionado) {
    final busqueda = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(builder: (context, actualizar) {
        final consulta = busqueda.text.trim().toLowerCase();
        final resultados = _miembros.where((miembro) =>
          (miembro['nombre'] as String).toLowerCase().contains(consulta)).toList();
        return AlertDialog(
          title: const Text('Buscar miembro activo'),
          content: SizedBox(width: 440, height: 420, child: Column(children: [
            TextField(
              controller: busqueda,
              autofocus: true,
              decoration: const InputDecoration(
                labelText: 'Nombre de la persona',
                prefixIcon: Icon(Icons.search),
                border: OutlineInputBorder(),
              ),
              onChanged: (_) => actualizar(() {}),
            ),
            const SizedBox(height: 8),
            Expanded(child: resultados.isEmpty
              ? const Center(child: Text('No se encontraron miembros.'))
              : ListView.builder(
                  itemCount: resultados.length,
                  itemBuilder: (context, index) {
                    final miembro = resultados[index];
                    final id = miembro['id'] as String;
                    return ListTile(
                      leading: Icon(id == seleccionado ? Icons.radio_button_checked : Icons.person_outline),
                      title: Text(miembro['nombre'] as String),
                      onTap: () => Navigator.pop(dialogContext, id),
                    );
                  },
                )),
          ])),
          actions: [TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Cancelar'))],
        );
      }),
    ).whenComplete(busqueda.dispose);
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
        ListTile(leading: const Icon(Icons.groups_2_outlined), title: const Text('Crear mi mesa directiva'), subtitle: const Text('Añade los cargos y cantidades que definiste.'), onTap: () { Navigator.pop(context); _crearPlantilla(); }),
        ListTile(leading: const Icon(Icons.auto_awesome_outlined), title: const Text('Crear equipos desde afinidades'), subtitle: const Text('Crea un cargo para cada afinidad con miembros evaluados.'), onTap: () { Navigator.pop(context); _crearDesdeAfinidades(); }),
      ]),
    )));
  }

  Future<void> _crearPlantilla() async {
    final plantilla = <Map<String, dynamic>>[
      {'nombre':'Segundo líder','afinidad_codigo':null,'equipo_apoyo_automatico':false,'tareas':'Apoyar la dirección general y coordinar a los demás responsables.'},
      {'nombre':'Tercer líder','afinidad_codigo':null,'equipo_apoyo_automatico':false,'tareas':'Apoyar la coordinación y dar seguimiento a los equipos.'},
      {'nombre':'Tesorero 1','afinidad_codigo':null,'equipo_apoyo_automatico':false,'tareas':'Registrar ingresos y gastos, cuidar el fondo y presentar informes.'},
      {'nombre':'Tesorero 2','afinidad_codigo':null,'equipo_apoyo_automatico':false,'tareas':'Registrar ingresos y gastos, cuidar el fondo y presentar informes.'},
      {'nombre':'Secretaria 1','afinidad_codigo':null,'equipo_apoyo_automatico':false,'tareas':'Registrar acuerdos, asistencia, avisos y seguimiento de tareas.'},
      {'nombre':'Secretaria 2','afinidad_codigo':null,'equipo_apoyo_automatico':false,'tareas':'Registrar acuerdos, asistencia, avisos y seguimiento de tareas.'},
      {'nombre':'Encargado de evangelismo','afinidad_codigo':'EVA','equipo_apoyo_automatico':true,'tareas':'Coordinar salidas, invitaciones y actividades de evangelismo.'},
      {'nombre':'Encargado de discipulado','afinidad_codigo':'ENS','equipo_apoyo_automatico':true,'tareas':'Organizar el discipulado y acompañar el crecimiento espiritual.'},
      {'nombre':'Encargado de consolidación y nuevos convertidos','afinidad_codigo':'ENS','equipo_apoyo_automatico':true,'tareas':'Contactar, integrar y acompañar a nuevos convertidos.'},
      {'nombre':'Encargado de ayunos y vigilias','afinidad_codigo':'ENS','equipo_apoyo_automatico':true,'tareas':'Planificar ayunos, vigilias y turnos de oración.'},
      {'nombre':'Encargado de logística','afinidad_codigo':'LOG','equipo_apoyo_automatico':true,'tareas':'Coordinar materiales, espacio, transporte y preparación de actividades.'},
      {'nombre':'Encargado de intercesión','afinidad_codigo':'ENS','equipo_apoyo_automatico':true,'tareas':'Recibir peticiones y coordinar tiempos de intercesión.'},
      {'nombre':'Encargado de redes sociales','afinidad_codigo':'ADM','equipo_apoyo_automatico':true,'tareas':'Coordinar publicaciones y comunicación digital.'},
    ];
    try {
      setState(() => _guardando = true);
      final existentes = await _db.from('organizacion_cargos_directiva').select('nombre, afinidad_codigo').eq('organizacion_id', widget.organizacionId);
      for (final cargo in plantilla) {
        final mismoNombre = existentes.where((e) => e['nombre'].toString().toLowerCase() == cargo['nombre'].toString().toLowerCase()).length;
        final cantidadPlantilla = plantilla.where((e) => e['nombre'] == cargo['nombre']).length;
        final yaCreados = plantilla.takeWhile((e) => e != cargo).where((e) => e['nombre'] == cargo['nombre']).length;
        if (mismoNombre <= yaCreados && mismoNombre < cantidadPlantilla) {
          final esTesoreria = cargo['nombre'].toString().toLowerCase().startsWith('tesorer');
          await _db.from('organizacion_cargos_directiva').insert({...cargo, 'organizacion_id': widget.organizacionId, 'permisos': esTesoreria ? <String>['tesoreria'] : <String>[], 'creado_por': _db.auth.currentUser!.id});
        }
      }
      await _cargar();
      _mensaje('Mesa directiva creada. Puedes asignar o cambiar a sus titulares y ayudantes.');
    } catch (e) { _mensaje('No se pudo crear la mesa: $e'); }
    finally { if (mounted) setState(() => _guardando = false); }
  }

  Future<void> _crearDesdeAfinidades() async {
    try {
      setState(() => _guardando = true);
      final filas = await _db.rpc('coral_listar_asignaciones', params: {'p_organizacion_id': widget.organizacionId});
      final codigos = <String>{for (final f in filas as List) if (_afinidades.containsKey(f['afinidad_sugerida']?.toString()) && ((f['puntuacion_sugerida'] as num?)?.toDouble() ?? 0) > 0) f['afinidad_sugerida'].toString()};
      final nombres = {'ALB':'Equipo de coro y música','EVA':'Equipo de evangelismo','LOG':'Equipo de logística','ENS':'Equipo de discipulado y acompañamiento','ADM':'Equipo de multimedia y redes','CUI':'Equipo de cocina'};
      if (codigos.isEmpty) { _mensaje('Todavía no hay miembros con cuestionario completado para generar equipos.'); return; }
      final existentes = await _db.from('organizacion_cargos_directiva').select('afinidad_codigo').eq('organizacion_id', widget.organizacionId);
      final afinidadesExistentes = existentes.map((e) => e['afinidad_codigo']?.toString()).toSet();
      for (final codigo in codigos) {
        if (afinidadesExistentes.contains(codigo)) continue;
        await _db.from('organizacion_cargos_directiva').insert({'organizacion_id': widget.organizacionId, 'nombre': nombres[codigo], 'tareas': 'Coordinar el equipo de ${_afinidades[codigo]}.', 'afinidad_codigo': codigo, 'equipo_apoyo_automatico': true, 'permisos': <String>[], 'creado_por': _db.auth.currentUser!.id});
      }
      await _cargar();
      _mensaje('Se crearon los equipos sugeridos por afinidad.');
    } catch (e) { _mensaje('No se pudieron generar los equipos: $e'); }
    finally { if (mounted) setState(() => _guardando = false); }
  }

  void _mensaje(String texto) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(texto))); }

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
                if (afinidad != null) Align(alignment: Alignment.centerLeft, child: Text('Afinidad para vacante: ${_afinidades[afinidad] ?? afinidad}')),
                const SizedBox(height: 8),
                Align(alignment: Alignment.centerLeft, child: Text('Ayudantes: ${apoyos.isEmpty ? 'Ninguno asignado' : apoyos.map((a) => a['nombre']).join(', ')}')),
                if (apoyos.isNotEmpty) ...apoyos.map((a) {
                  return Align(alignment: Alignment.centerLeft, child: Text('  • ${a['nombre']}'));
                }),
                if (_puedeEditar) OverflowBar(alignment: MainAxisAlignment.end, children: [TextButton.icon(onPressed: _guardando ? null : () => _editar(cargo), icon: const Icon(Icons.edit_outlined), label: const Text('Editar cargo')), TextButton.icon(onPressed: _guardando ? null : () => _borrar(cargo), icon: const Icon(Icons.delete_outline), label: const Text('Eliminar'))]),
              ],
            ));
          }),
        ]),
  );
}
