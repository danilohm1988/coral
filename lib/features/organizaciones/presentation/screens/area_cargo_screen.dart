import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class AreaCargoScreen extends StatefulWidget {
  const AreaCargoScreen({
    super.key,
    required this.organizacionId,
    required this.cargoId,
  });

  final String organizacionId;
  final String cargoId;

  @override
  State<AreaCargoScreen> createState() => _AreaCargoScreenState();
}

class _AreaCargoScreenState extends State<AreaCargoScreen> {
  final _db = Supabase.instance.client;
  bool _cargando = true;
  bool _guardandoInforme = false;
  bool _guardandoEquipoRefrigerio = false;
  bool _esTitular = false;
  bool _esEncargadaRefrigerio = false;
  bool _puedeAdministrarEquipoRefrigerio = false;
  String? _error;
  Map<String, dynamic>? _cargo;
  List<Map<String, dynamic>> _equipoRefrigerio = [];
  List<Map<String, dynamic>> _actasPendientes = [];
  List<Map<String, dynamic>> _informesEnviados = [];

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    try {
      final uid = _db.auth.currentUser?.id;
      if (uid == null) throw Exception('Inicia sesión para continuar.');
      final resultadosIniciales = await Future.wait<dynamic>(
        <Future<dynamic>>[
          _db
              .from('organizacion_miembros')
              .select('id')
              .eq('organizacion_id', widget.organizacionId)
              .eq('usuario_id', uid)
              .eq('estado', 'activo')
              .maybeSingle(),
          _db
              .from('organizacion_cargos_directiva')
              .select('id, nombre, tareas, asignado_miembro_id')
              .eq('id', widget.cargoId)
              .eq('organizacion_id', widget.organizacionId)
              .maybeSingle(),
        ],
      );
      final membresia = resultadosIniciales[0];
      if (membresia == null) {
        throw Exception('No tienes membresía activa en esta organización.');
      }
      final cargo = resultadosIniciales[1];
      if (cargo == null) throw Exception('No se encontró esta cartera.');
      final miembroId = membresia['id'].toString();
      final esTitular = cargo['asignado_miembro_id']?.toString() == miembroId;
      final esEncargadaRefrigerio = _normalizar(cargo['nombre']?.toString()) ==
          'encargado de refrigerio';
      var esApoyoRefrigerio = false;
      if (!esTitular && esEncargadaRefrigerio) {
        final apoyo = await _db.from('organizacion_cargo_apoyos')
            .select('id')
            .eq('organizacion_id', widget.organizacionId)
            .eq('cargo_id', widget.cargoId)
            .eq('organizacion_miembro_id', miembroId)
            .maybeSingle();
        esApoyoRefrigerio = apoyo != null;
      }
      if (!esTitular && !esApoyoRefrigerio) {
        throw Exception(
          'Esta área solo está disponible para la persona titular asignada.',
        );
      }
      var actasPendientes = <Map<String, dynamic>>[];
      var informesEnviados = <Map<String, dynamic>>[];
      var equipoRefrigerio = <Map<String, dynamic>>[];
      if (esTitular || esApoyoRefrigerio) {
        if (esTitular) {
        final informes = await Future.wait<dynamic>(<Future<dynamic>>[
          _db
              .from('organizacion_actas')
              .select('id, titulo, fecha_reunion, fecha_consenso')
              .eq('organizacion_id', widget.organizacionId)
              .eq('estado', 'borrador')
              .order('fecha_reunion'),
          _db
              .from('organizacion_acta_informes_cargos')
              .select(
                'id, acta_id, cargo_id, cargo_nombre, responsable_nombre, contenido, enviado_en',
              )
              .eq('organizacion_id', widget.organizacionId)
              .eq('cargo_id', widget.cargoId)
              .order('enviado_en', ascending: false),
        ]);
        actasPendientes = List<Map<String, dynamic>>.from(informes[0] as List);
        informesEnviados = List<Map<String, dynamic>>.from(
          informes[1] as List,
        );
        }
        if (esEncargadaRefrigerio) {
          final equipo = await _db.rpc(
            'coral_refrigerio_lista_equipo',
            params: {'p_organizacion_id': widget.organizacionId},
          );
          equipoRefrigerio = List<Map<String, dynamic>>.from(equipo as List);
        }
      }
      if (!mounted) return;
      setState(() {
        _cargo = Map<String, dynamic>.from(cargo);
        _esTitular = esTitular;
        _esEncargadaRefrigerio = esEncargadaRefrigerio;
        _puedeAdministrarEquipoRefrigerio = esTitular && esEncargadaRefrigerio;
        _equipoRefrigerio = equipoRefrigerio;
        _actasPendientes = actasPendientes;
        _informesEnviados = informesEnviados;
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

  String _fecha(Object? value) {
    final fecha = DateTime.tryParse(value?.toString() ?? '');
    if (fecha == null) return 'Sin fecha';
    return '${fecha.day.toString().padLeft(2, '0')}/${fecha.month.toString().padLeft(2, '0')}/${fecha.year}';
  }

  String _normalizar(String? texto) => (texto ?? '')
      .toLowerCase()
      .replaceAll('á', 'a')
      .replaceAll('é', 'e')
      .replaceAll('í', 'i')
      .replaceAll('ó', 'o')
      .replaceAll('ú', 'u')
      .trim();

  Future<void> _agregarColaboradorRefrigerio() async {
    if (!_esEncargadaRefrigerio || _guardandoEquipoRefrigerio) return;
    try {
      final resultado = await _db.rpc(
        'coral_refrigerio_lista_candidatos',
        params: {'p_organizacion_id': widget.organizacionId},
      );
      final candidatos = List<Map<String, dynamic>>.from(resultado as List);
      final yaEnEquipo = _equipoRefrigerio
          .map((fila) => fila['miembro_id'].toString())
          .toSet();
      final busqueda = TextEditingController();
      if (!mounted) {
        busqueda.dispose();
        return;
      }
      final elegido = await showDialog<Map<String, dynamic>>(
        context: context,
        builder: (dialogContext) => StatefulBuilder(
          builder: (context, refrescar) {
            final texto = busqueda.text.trim().toLowerCase();
            final filtrados = candidatos.where((fila) {
              final nombre = fila['persona_nombre']?.toString().toLowerCase() ?? '';
              return !yaEnEquipo.contains(fila['miembro_id'].toString()) &&
                  (texto.isEmpty || nombre.contains(texto));
            }).toList();
            return AlertDialog(
              title: const Text('Añadir colaborador manual'),
              content: SizedBox(
                width: 420,
                height: 420,
                child: Column(
                  children: [
                    TextField(
                      controller: busqueda,
                      autofocus: true,
                      decoration: const InputDecoration(
                        labelText: 'Buscar miembro activo',
                        prefixIcon: Icon(Icons.search),
                      ),
                      onChanged: (_) => refrescar(() {}),
                    ),
                    const SizedBox(height: 8),
                    Expanded(
                      child: filtrados.isEmpty
                          ? const Center(child: Text('No hay miembros disponibles.'))
                          : ListView.builder(
                              itemCount: filtrados.length,
                              itemBuilder: (context, index) {
                                final fila = filtrados[index];
                                return ListTile(
                                  title: Text(fila['persona_nombre']?.toString() ?? 'Miembro'),
                                  onTap: () => Navigator.pop(dialogContext, fila),
                                );
                              },
                            ),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext),
                  child: const Text('Cancelar'),
                ),
              ],
            );
          },
        ),
      );
      busqueda.dispose();
      if (elegido == null || !mounted) return;
      setState(() => _guardandoEquipoRefrigerio = true);
      await _db.rpc(
        'coral_refrigerio_agregar_colaborador',
        params: {
          'p_organizacion_id': widget.organizacionId,
          'p_miembro_id': elegido['miembro_id'],
        },
      );
      await _cargar();
      _mensaje('Colaborador añadido al equipo de Refrigerio.');
    } catch (e) {
      _mensaje('No se pudo añadir al colaborador: $e');
    } finally {
      if (mounted) setState(() => _guardandoEquipoRefrigerio = false);
    }
  }

  Future<void> _quitarColaboradorRefrigerio(Map<String, dynamic> colaborador) async {
    if (!_esEncargadaRefrigerio ||
        colaborador['asignacion_origen']?.toString() != 'manual' ||
        _guardandoEquipoRefrigerio) {
      return;
    }
    setState(() => _guardandoEquipoRefrigerio = true);
    try {
      await _db.rpc(
        'coral_refrigerio_quitar_colaborador',
        params: {
          'p_organizacion_id': widget.organizacionId,
          'p_miembro_id': colaborador['miembro_id'],
        },
      );
      await _cargar();
      _mensaje('Colaborador manual retirado del equipo.');
    } catch (e) {
      _mensaje('No se pudo retirar al colaborador: $e');
    } finally {
      if (mounted) setState(() => _guardandoEquipoRefrigerio = false);
    }
  }

  Future<void> _enviarInforme(Map<String, dynamic> acta) async {
    if (!_esTitular || _guardandoInforme) return;
    final contenido = TextEditingController();
    final enviar = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
        constraints: const BoxConstraints(maxWidth: 560),
        title: const Text('Enviar informe a Secretaría'),
        content: SizedBox(
          width: double.maxFinite,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  acta['titulo'].toString(),
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                Text('Reunión: ${_fecha(acta['fecha_reunion'])}'),
                const SizedBox(height: 12),
                TextField(
                  controller: contenido,
                  autofocus: true,
                  minLines: 5,
                  maxLines: 12,
                  maxLength: 12000,
                  decoration: const InputDecoration(
                    labelText: 'Informe mensual de esta cartera',
                    hintText:
                        'Resume el trabajo realizado, resultados y asuntos que la directiva debe conocer.',
                    alignLabelWithHint: true,
                    border: OutlineInputBorder(),
                  ),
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
          FilledButton.icon(
            onPressed: () => Navigator.pop(dialogContext, true),
            icon: const Icon(Icons.send_outlined),
            label: const Text('Enviar informe'),
          ),
        ],
      ),
    );
    if (enviar != true) {
      contenido.dispose();
      return;
    }
    final texto = contenido.text.trim();
    contenido.dispose();
    if (texto.length < 10) {
      _mensaje('El informe debe tener al menos 10 caracteres.');
      return;
    }
    final usuario = _db.auth.currentUser;
    if (usuario == null) {
      _mensaje('La sesión terminó. Inicia sesión nuevamente.');
      return;
    }
    setState(() => _guardandoInforme = true);
    try {
      Map<String, dynamic>? perfil;
      try {
        perfil = await _db
            .from('perfiles_miembros')
            .select('nombre_completo')
            .eq('usuario_id', usuario.id)
            .maybeSingle();
      } catch (_) {
        perfil = null;
      }
      final nombre = perfil?['nombre_completo']?.toString().trim();
      final candidato = nombre?.isNotEmpty == true
          ? nombre!
          : usuario.email?.split('@').first ?? '';
      final responsable = candidato.length >= 2
          ? candidato
          : 'Responsable de ${_cargo?['nombre'] ?? 'la cartera'}';
      await _db.from('organizacion_acta_informes_cargos').insert({
        'organizacion_id': widget.organizacionId,
        'acta_id': acta['id'],
        'cargo_id': widget.cargoId,
        'miembro_id': _cargo?['asignado_miembro_id'],
        'cargo_nombre': _cargo?['nombre'],
        'responsable_nombre': responsable,
        'contenido': texto,
        'enviado_por': usuario.id,
      });
      await _cargar();
      _mensaje('Informe enviado a Secretaría.');
    } catch (e) {
      _mensaje('No se pudo enviar el informe: $e');
    } finally {
      if (mounted) setState(() => _guardandoInforme = false);
    }
  }

  Future<void> _editarInforme(Map<String, dynamic> informe) async {
    final contenido = TextEditingController(
      text: informe['contenido']?.toString() ?? '',
    );
    final guardar = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
        constraints: const BoxConstraints(maxWidth: 560),
        title: const Text('Corregir informe'),
        content: SizedBox(
          width: double.maxFinite,
          child: TextField(
            controller: contenido,
            autofocus: true,
            minLines: 5,
            maxLines: 12,
            maxLength: 12000,
            decoration: const InputDecoration(
              labelText: 'Informe mensual de esta cartera',
              alignLabelWithHint: true,
              border: OutlineInputBorder(),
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
            child: const Text('Guardar corrección'),
          ),
        ],
      ),
    );
    if (guardar != true) {
      contenido.dispose();
      return;
    }
    final texto = contenido.text.trim();
    contenido.dispose();
    if (texto.length < 10) {
      _mensaje('El informe debe tener al menos 10 caracteres.');
      return;
    }
    setState(() => _guardandoInforme = true);
    try {
      await _db
          .from('organizacion_acta_informes_cargos')
          .update({'contenido': texto})
          .eq('id', informe['id'].toString());
      await _cargar();
      _mensaje('Informe corregido. Secretaría verá la versión actualizada.');
    } catch (e) {
      _mensaje('No se pudo corregir el informe: $e');
    } finally {
      if (mounted) setState(() => _guardandoInforme = false);
    }
  }

  void _mensaje(String mensaje) {
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(mensaje)));
  }

  @override
  Widget build(BuildContext context) {
    if (_cargando) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (_error != null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Área de trabajo')),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(_error!, textAlign: TextAlign.center),
          ),
        ),
      );
    }
    final cargo = _cargo!;
    final nombre = cargo['nombre']?.toString() ?? 'Cartera';
    final tareas = cargo['tareas']?.toString().trim() ?? '';
    final esPrimeraDirectoraCoral = _esPrimeraDirectoraCoral(nombre);
    final esSegundaDirectoraCoral = _esSegundaDirectoraCoral(nombre);
    final esTerceraDirectoraCoral = _esTerceraDirectoraCoral(nombre);
    final esCuartaDirectoraCoral = _esCuartaDirectoraCoral(nombre);
    final esLiderMusicos = _esLiderMusicos(nombre);
    return Scaffold(
      appBar: AppBar(title: Text(nombre)),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Card(
            child: ListTile(
              leading: const Icon(Icons.badge_outlined),
              title: Text(nombre),
              subtitle: Text(
                tareas.isEmpty ? 'Área de trabajo de la directiva.' : tareas,
              ),
            ),
          ),
          if (_esEncargadaRefrigerio) ...[
            const SizedBox(height: 12),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Equipo de Refrigerio', style: Theme.of(context).textTheme.titleMedium),
                    const SizedBox(height: 4),
                    const Text('Las personas sugeridas por afinidad se agregan automáticamente y permanecen en el equipo. Puedes sumar colaboradores manualmente.'),
                    const SizedBox(height: 8),
                    if (_equipoRefrigerio.isEmpty)
                      const Text('Aún no hay colaboradores asignados.'),
                    ..._equipoRefrigerio.map((colaborador) {
                      final esAfinidad = colaborador['asignacion_origen']?.toString() == 'afinidad';
                      return ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(esAfinidad ? Icons.auto_awesome_outlined : Icons.person_outline),
                        title: Text(colaborador['persona_nombre']?.toString() ?? 'Miembro activo'),
                        subtitle: Text(esAfinidad ? 'Asignado por afinidad' : 'Añadido manualmente'),
                        trailing: esAfinidad || !_puedeAdministrarEquipoRefrigerio
                            ? null
                            : IconButton(
                                tooltip: 'Quitar colaborador manual',
                                onPressed: _guardandoEquipoRefrigerio
                                    ? null
                                    : () => _quitarColaboradorRefrigerio(colaborador),
                                icon: const Icon(Icons.person_remove_outlined),
                              ),
                      );
                    }),
                    const SizedBox(height: 8),
                    if (_puedeAdministrarEquipoRefrigerio) SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        onPressed: _guardandoEquipoRefrigerio ? null : _agregarColaboradorRefrigerio,
                        icon: _guardandoEquipoRefrigerio
                            ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                            : const Icon(Icons.person_add_alt_1_outlined),
                        label: const Text('Añadir colaborador manual'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Card(
              child: ListTile(
                leading: const Icon(Icons.inbox_outlined),
                title: const Text('Solicitudes de Refrigerio'),
                subtitle: const Text('Revisar actividades que piden servicio de refrigerio.'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.push(
                  '/organizacion/${widget.organizacionId}/refrigerio-solicitudes',
                ),
              ),
            ),
          ],
          if (_esTitular && !_esEncargadaRefrigerio)
            Card(
              child: ListTile(
                leading: const Icon(Icons.restaurant_outlined),
                title: const Text('Solicitar servicio de Refrigerio'),
                subtitle: const Text('Pedir apoyo para una actividad de esta área.'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.push(
                  '/organizacion/${widget.organizacionId}/refrigerio-solicitudes?cargo=${widget.cargoId}',
                ),
              ),
            ),
          if (_esTitular)
            Card(
              child: ListTile(
                leading: const Icon(Icons.local_shipping_outlined),
                title: const Text('Solicitar apoyo de Logística'),
                subtitle: const Text(
                  'Pedir transporte, materiales o iluminación para una actividad de esta cartera.',
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.push(
                  '/organizacion/${widget.organizacionId}/calendario?cargo=${widget.cargoId}',
                ),
              ),
            ),
          const SizedBox(height: 12),
          if (esLiderMusicos)
            Card(
              child: ListTile(
                leading: const Icon(Icons.library_music_outlined),
                title: const Text('Repertorio y preparación musical'),
                subtitle: const Text(
                  'Revisar canciones, materiales, solistas e instrumentos asignados.',
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.push(
                  '/organizacion/${widget.organizacionId}/coro/repertorio',
                ),
              ),
            ),
          if (esPrimeraDirectoraCoral || esSegundaDirectoraCoral) ...[
            Text(
              'Gestión del coral',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            Card(
              child: ListTile(
                leading: const Icon(Icons.groups_2_outlined),
                title: const Text('Integrantes, voces y músicos'),
                subtitle: const Text(
                  'Clasificar las voces por rango y registrar a los músicos sin rango vocal.',
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () =>
                    context.push('/organizacion/${widget.organizacionId}/coro'),
              ),
            ),
            Card(
              child: ListTile(
                leading: const Icon(Icons.event_note_outlined),
                title: const Text('Ensayos y asistencia'),
                subtitle: const Text(
                  'Programar ensayos, pasar asistencia y revisar el resumen de cada fecha.',
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.push(
                  '/organizacion/${widget.organizacionId}/coro/ensayos',
                ),
              ),
            ),
            Card(
              child: ListTile(
                leading: const Icon(Icons.library_music_outlined),
                title: const Text('Repertorio de canciones'),
                subtitle: const Text(
                  'Registrar canciones, tono original, letras, acordes, pistas y solistas.',
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.push(
                  '/organizacion/${widget.organizacionId}/coro/repertorio',
                ),
              ),
            ),
            const SizedBox(height: 12),
          ],
          if (esTerceraDirectoraCoral) ...[
            Text(
              'Integrantes y voces',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            Card(
              child: ListTile(
                leading: const Icon(Icons.groups_2_outlined),
                title: const Text('Integrantes, voces y músicos'),
                subtitle: const Text(
                  'Actualizar los rangos de voz y la participación de los músicos.',
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () =>
                    context.push('/organizacion/${widget.organizacionId}/coro'),
              ),
            ),
            Card(
              child: ListTile(
                leading: const Icon(Icons.library_music_outlined),
                title: const Text('Asignar solistas'),
                subtitle: const Text(
                  'Elegir quiénes cantarán como solistas en las canciones del repertorio.',
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.push(
                  '/organizacion/${widget.organizacionId}/coro/repertorio',
                ),
              ),
            ),
            const SizedBox(height: 12),
          ],
          if (esCuartaDirectoraCoral) ...[
            Text(
              'Actividades e invitaciones',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            Card(
              child: ListTile(
                leading: const Icon(Icons.calendar_month_outlined),
                title: const Text('Calendario general'),
                subtitle: const Text(
                  'Agendar invitaciones, presentaciones y el aniversario del coral.',
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.push(
                  '/organizacion/${widget.organizacionId}/calendario',
                ),
              ),
            ),
            const SizedBox(height: 12),
          ],
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Informes para Secretaría',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _esTitular
                        ? 'Envía el resumen mensual de tu cartera para que se incorpore al acta.'
                        : 'La persona titular de este cargo envía el informe mensual.',
                  ),
                  if (_esTitular && _actasPendientes.isEmpty)
                    const Padding(
                      padding: EdgeInsets.only(top: 12),
                      child: Text(
                        'No hay reuniones en borrador para enviar un informe.',
                      ),
                    ),
                  if (_esTitular)
                    ..._actasPendientes.map((acta) {
                      final informe = _informesEnviados.where(
                        (fila) =>
                            fila['acta_id'].toString() == acta['id'].toString(),
                      );
                      final enviado = informe.isNotEmpty;
                      return Card(
                        margin: const EdgeInsets.only(top: 12),
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                acta['titulo'].toString(),
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              Text('Reunión: ${_fecha(acta['fecha_reunion'])}'),
                              const SizedBox(height: 8),
                              if (enviado) ...[
                                const Row(
                                  children: [
                                    Icon(Icons.check_circle_outline, size: 18),
                                    SizedBox(width: 6),
                                    Text('Informe recibido por Secretaría'),
                                  ],
                                ),
                                Text(
                                  'Enviado: ${_fecha(informe.first['enviado_en'])}',
                                ),
                                const SizedBox(height: 8),
                                SizedBox(
                                  width: double.infinity,
                                  child: OutlinedButton.icon(
                                    onPressed: _guardandoInforme
                                        ? null
                                        : () => _editarInforme(informe.first),
                                    icon: const Icon(Icons.edit_outlined),
                                    label: const Text('Corregir informe'),
                                  ),
                                ),
                              ] else
                                SizedBox(
                                  width: double.infinity,
                                  child: FilledButton.tonalIcon(
                                    onPressed: _guardandoInforme
                                        ? null
                                        : () => _enviarInforme(acta),
                                    icon: const Icon(Icons.send_outlined),
                                    label: const Text(
                                      'Enviar informe a Secretaría',
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      );
                    }),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Card(
            child: ListTile(
              leading: const Icon(Icons.task_alt_outlined),
              title: const Text('Tareas pendientes'),
              subtitle: const Text(
                'Consulta las tareas compartidas por Secretaría y la directiva.',
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => context.push(
                '/organizacion/${widget.organizacionId}/secretaria/tareas',
              ),
            ),
          ),
          const SizedBox(height: 10),
        ],
      ),
    );
  }

  bool _esPrimeraDirectoraCoral(String nombre) {
    final normalizado = nombre
        .toLowerCase()
        .replaceAll('á', 'a')
        .replaceAll('é', 'e')
        .replaceAll('í', 'i')
        .replaceAll('ó', 'o')
        .replaceAll('ú', 'u');
    return normalizado.contains('1ra directora del coral') ||
        normalizado.contains('1er directora del coral') ||
        normalizado.contains('primera directora del coral') ||
        normalizado.contains('primer directora del coral');
  }

  bool _esSegundaDirectoraCoral(String nombre) {
    final normalizado = _normalizarCargo(nombre);
    return normalizado.contains('2da directora del coral') ||
        normalizado.contains('2do directora del coral') ||
        normalizado.contains('segunda directora del coral') ||
        normalizado.contains('segundo directora del coral');
  }

  bool _esTerceraDirectoraCoral(String nombre) {
    final normalizado = _normalizarCargo(nombre);
    return normalizado.contains('3ra directora del coral') ||
        normalizado.contains('3er directora del coral') ||
        normalizado.contains('tercera directora del coral') ||
        normalizado.contains('tercer directora del coral');
  }

  bool _esCuartaDirectoraCoral(String nombre) {
    final normalizado = _normalizarCargo(nombre);
    return normalizado.contains('4ta directora del coral') ||
        normalizado.contains('4to directora del coral') ||
        normalizado.contains('cuarta directora del coral') ||
        normalizado.contains('cuarto directora del coral');
  }

  String _normalizarCargo(String nombre) => nombre
      .toLowerCase()
      .replaceAll('á', 'a')
      .replaceAll('é', 'e')
      .replaceAll('í', 'i')
      .replaceAll('ó', 'o')
      .replaceAll('ú', 'u');

  bool _esLiderMusicos(String nombre) {
    final normalizado = nombre
        .toLowerCase()
        .replaceAll('á', 'a')
        .replaceAll('é', 'e')
        .replaceAll('í', 'i')
        .replaceAll('ó', 'o')
        .replaceAll('ú', 'u');
    return normalizado.contains('1er lider de musicos') ||
        normalizado.contains('primer lider de musicos') ||
        normalizado.contains('2do lider de musicos') ||
        normalizado.contains('segundo lider de musicos');
  }
}
