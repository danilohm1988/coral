import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class OrganizacionAdminScreen extends StatefulWidget {
  final String organizacionId;

  const OrganizacionAdminScreen({super.key, required this.organizacionId});

  @override
  State<OrganizacionAdminScreen> createState() =>
      _OrganizacionAdminScreenState();
}

class _OrganizacionAdminScreenState extends State<OrganizacionAdminScreen> {
  final supabase = Supabase.instance.client;

  bool cargando = true;
  String? error;
  Map<String, dynamic>? organizacion;
  String? rol;
  Set<String> permisos = {};
  bool puedeAdministrarDirectiva = false;
  bool puedeVerTesoreria = false;
  bool puedeVerSecretaria = false;
  bool puedeVerTareas = false;
  List<Map<String, dynamic>> misCarteras = [];
  List<Map<String, dynamic>> areasServicio = [];
  Map<String, Map<String, dynamic>> carterasPorAreaServicio = {};

  @override
  void initState() {
    super.initState();
    _cargarDatos();
  }

  Future<void> _cargarDatos() async {
    try {
      final usuario = supabase.auth.currentUser;

      if (usuario == null) {
        throw Exception('No hay una sesión iniciada.');
      }

      final membresia = await supabase
          .from('organizacion_miembros')
          .select('id, rol')
          .eq('organizacion_id', widget.organizacionId)
          .eq('usuario_id', usuario.id)
          .eq('estado', 'activo')
          .maybeSingle();

      if (membresia == null) {
        throw Exception('No tienes una membresía activa en esta organización.');
      }

      final miembroId = membresia['id'].toString();
      const modulos = ['miembros', 'invitaciones', 'asignaciones', 'coro'];
      final carga = await Future.wait<dynamic>(<Future<dynamic>>[
        supabase
            .from('organizacion_cargos_directiva')
            .select('id, nombre, tareas, asignado_miembro_id')
            .eq('organizacion_id', widget.organizacionId),
        supabase
            .from('organizacion_cargo_apoyos')
            .select('cargo_id')
            .eq('organizacion_id', widget.organizacionId)
            .eq('organizacion_miembro_id', miembroId),
        supabase
            .from('organizaciones')
            .select('id, nombre, descripcion, estado')
            .eq('id', widget.organizacionId)
            .single(),
        supabase
            .from('cuestionario_areas_servicio')
            .select('codigo, nombre, descripcion, orden')
            .eq('organizacion_id', widget.organizacionId)
            .eq('activo', true)
            .order('orden'),
        for (final modulo in modulos)
          supabase.rpc(
            'coral_puede_gestionar_modulo',
            params: {
              'p_organizacion_id': widget.organizacionId,
              'p_modulo': modulo,
            },
          ),
        supabase.rpc(
          'coral_es_lider_org',
          params: {'p_organizacion_id': widget.organizacionId},
        ),
        supabase.rpc(
          'coral_puede_ver_secretaria',
          params: {'p_organizacion_id': widget.organizacionId},
        ),
        supabase.rpc(
          'coral_puede_ver_tareas',
          params: {'p_organizacion_id': widget.organizacionId},
        ),
        supabase.rpc(
          'coral_puede_ver_tesoreria',
          params: {'p_organizacion_id': widget.organizacionId},
        ),
        supabase.rpc('coral_mis_afinidades'),
      ]);

      final cargosDirectiva = List<Map<String, dynamic>>.from(carga[0] as List);
      final cargosPropios = cargosDirectiva
          .where((cargo) => cargo['asignado_miembro_id']?.toString() == miembroId)
          .map((cargo) => {...cargo, 'es_titular': true})
          .toList();
      final apoyos = carga[1] as List;
      final idsApoyo = apoyos
          .map((apoyo) => apoyo['cargo_id'].toString())
          .where((id) => !cargosPropios.any((cargo) => cargo['id'].toString() == id))
          .toList();
      final cargosApoyo = cargosDirectiva
          .where((cargo) => idsApoyo.contains(cargo['id'].toString()))
          .map((cargo) => {...cargo, 'es_titular': false})
          .toList();
      final carterasUsuario = [...cargosPropios, ...cargosApoyo];
      final carterasPorArea = <String, Map<String, dynamic>>{};
      for (final cargo in carterasUsuario) {
        final codigo = _codigoAreaServicioDeCargo(cargo['nombre']?.toString());
        if (codigo != null) carterasPorArea.putIfAbsent(codigo, () => cargo);
      }
      final carterasPersonales = carterasUsuario
          .where((cargo) =>
              _codigoAreaServicioDeCargo(cargo['nombre']?.toString()) == null)
          .toList();

      final areas = List<Map<String, dynamic>>.from(
        carga[3] as List,
      ).where((area) => area['codigo']?.toString() != 'ALB').toList();
      final cargoServicioPorCodigo = <String, Map<String, dynamic>>{};
      for (final cargo in cargosDirectiva) {
        final codigo = _codigoAreaServicioDeCargo(cargo['nombre']?.toString());
        if (codigo != null) {
          cargoServicioPorCodigo.putIfAbsent(codigo, () => cargo);
        }
      }
      final areasConCargos = areas.map((area) {
        final cargo = cargoServicioPorCodigo[area['codigo']?.toString()];
        if (cargo == null) return area;
        return {
          ...area,
          'cargo_id': cargo['id'],
          'cargo_nombre': cargo['nombre'],
          'cargo_tareas': cargo['tareas'],
        };
      }).toList();

      final resultados = carga.sublist(4, 8);
      final puedeGestionar = carga[8] as bool;
      final puedeVerSecretaria = carga[9] as bool;
      final puedeVerTareas = carga[10] as bool;
      final puedeVerTesoreria = carga[11] as bool;
      final afinidades = List<Map<String, dynamic>>.from(carga[12] as List);
      final codigosAfinidadAsignados = afinidades
          .where(
            (afinidad) =>
                afinidad['organizacion_id']?.toString() ==
                    widget.organizacionId &&
                afinidad['es_asignada'] == true,
          )
          .map((afinidad) => afinidad['afinidad_codigo']?.toString())
          .whereType<String>()
          .toSet();
      final codigosServicioVisibles = <String>{
        ...codigosAfinidadAsignados,
        ...carterasPorArea.keys,
      };
      if (!mounted) return;

      setState(() {
        rol = membresia['rol'] as String?;
        organizacion = Map<String, dynamic>.from(carga[2] as Map);
        permisos = {
          for (var i = 0; i < modulos.length; i++)
            if (resultados[i] == true) modulos[i],
        };
        puedeAdministrarDirectiva = puedeGestionar;
        this.puedeVerTesoreria = puedeVerTesoreria;
        this.puedeVerSecretaria = puedeVerSecretaria;
        this.puedeVerTareas = puedeVerTareas;
        misCarteras = carterasPersonales;
        carterasPorAreaServicio = carterasPorArea;
        areasServicio = areasConCargos.where((area) {
          final codigo = area['codigo']?.toString();
          return puedeGestionar ||
              (codigo != null && codigosServicioVisibles.contains(codigo));
        }).toList();
        cargando = false;
      });
    } catch (e) {
      if (!mounted) return;

      setState(() {
        error = e.toString();
        cargando = false;
      });
    }
  }

  String _nombreRol(String? valor) {
    switch (valor) {
      case 'propietario':
        return 'Propietario';
      case 'administrador':
        return 'Administrador';
      case 'lider':
        return 'Líder';
      case 'miembro':
        return 'Miembro';
      default:
        return 'Usuario';
    }
  }

  bool get _puedeGestionarInvitaciones {
    return permisos.contains('invitaciones');
  }

  void _abrirInvitaciones() {
    context.push('/organizacion/${widget.organizacionId}/invitaciones');
  }

  void _abrirAsignaciones() {
    context.push('/organizacion/${widget.organizacionId}/asignaciones');
  }

  void _abrirCoro() {
    context.push('/organizacion/${widget.organizacionId}/coro');
  }

  void _abrirMiembros() {
    context.push('/organizacion/${widget.organizacionId}/miembros');
  }

  Future<void> _abrirEquipo() async {
    await context.push('/organizacion/${widget.organizacionId}/equipo');
    // Cargo assignments are edited in the team screen. Reload this page when
    // returning so the newly assigned role appears in "Mis áreas de trabajo".
    if (mounted) await _cargarDatos();
  }

  void _abrirTesoreria() {
    context.push('/organizacion/${widget.organizacionId}/tesoreria');
  }

  void _abrirSecretaria() {
    context.push('/organizacion/${widget.organizacionId}/secretaria');
  }

  void _abrirAreaServicio(String codigo) {
    final cartera = carterasPorAreaServicio[codigo];
    if (cartera != null) {
      context.push(
        '/organizacion/${widget.organizacionId}/cartera/${cartera['id']}',
      );
      return;
    }
    if (codigo == 'ALB') {
      _abrirCoro();
      return;
    }
    context.push(
      '/organizacion/${widget.organizacionId}/area-servicio/$codigo',
    );
  }

  String? _codigoAreaServicioDeCargo(String? nombre) {
    final texto = (nombre ?? '').toLowerCase().trim();
    if (texto == 'encargado de discipulado') return 'ENS';
    if (texto == 'encargado de ayunos y vigilias' ||
        texto == 'encargado de ayuno y vigilia') {
      return 'AYV';
    }
    if (texto == 'encargado de intercesión' ||
        texto == 'encargado de intercesion') {
      return 'INT';
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    if (cargando) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    if (error != null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Organización')),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(error!, textAlign: TextAlign.center),
          ),
        ),
      );
    }

    final nombre = organizacion?['nombre'] ?? 'Organización';

    final descripcion = organizacion?['descripcion'] ?? '';

    final estado = organizacion?['estado'] ?? 'desconocido';

    return Scaffold(
      appBar: AppBar(title: Text(nombre.toString())),
      body: RefreshIndicator(
        onRefresh: _cargarDatos,
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            // INFORMACIÓN DE LA ORGANIZACIÓN
            Card(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      nombre.toString(),
                      style: Theme.of(context).textTheme.headlineSmall,
                    ),
                    if (descripcion.toString().isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Text(descripcion.toString()),
                    ],
                    const SizedBox(height: 16),
                    Text('Tu rol: ${_nombreRol(rol)}'),
                    Text('Estado: ${estado.toString()}'),
                  ],
                ),
              ),
            ),

            const SizedBox(height: 12),
            Card(
              child: ListTile(
                leading: const Icon(Icons.calendar_month_outlined),
                title: const Text('Calendario general'),
                subtitle: const Text(
                  'Consulta las actividades de toda la organización y sus detalles.',
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.push(
                  '/organizacion/${widget.organizacionId}/calendario',
                ),
              ),
            ),
            const SizedBox(height: 8),
            Card(
              child: ListTile(
                leading: const Icon(Icons.music_note_outlined),
                title: const Text('Ensayos del coral'),
                subtitle: const Text(
                  'Consultar los próximos ensayos y justificar una ausencia.',
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.push(
                  '/organizacion/${widget.organizacionId}/coro/ensayos',
                ),
              ),
            ),

            if (areasServicio.isNotEmpty) ...[
              const SizedBox(height: 20),
              Text(
                'Áreas de servicio',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 4),
              const Text(
                'Módulos de las áreas de afinidad de esta organización.',
              ),
              const SizedBox(height: 8),
              ...areasServicio.map((area) {
                final nombre = area['nombre']?.toString() ?? 'Área de servicio';
                final descripcion = area['descripcion']?.toString().trim() ?? '';
                final cargoNombre = area['cargo_nombre']?.toString();
                final cargoTareas = area['cargo_tareas']?.toString().trim() ?? '';
                final subtitulo = [
                  if (descripcion.isNotEmpty) descripcion,
                  if (cargoTareas.isNotEmpty) cargoTareas,
                ].join('\n');
                return Card(
                  child: ListTile(
                    leading: Icon(_iconoAreaServicio(area['codigo']?.toString())),
                    title: Text(cargoNombre ?? nombre),
                    subtitle: Text(
                      cargoNombre == null
                          ? (subtitulo.isEmpty ? 'Abrir módulo de trabajo.' : subtitulo)
                          : '$nombre${subtitulo.isEmpty ? '' : '\n$subtitulo'}',
                    ),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => _abrirAreaServicio(
                      area['codigo'].toString(),
                    ),
                  ),
                );
              }),
            ],

            if (misCarteras.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text('Mis áreas de trabajo', style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 4),
              ...misCarteras.map((cartera) {
                final nombreCartera = cartera['nombre'].toString();
                final esTesoreria = cartera['es_titular'] == true &&
                    nombreCartera.toLowerCase().startsWith('tesorer');
                return Card(
                  child: ListTile(
                    leading: const Icon(Icons.work_outline),
                    title: Text(nombreCartera),
                    subtitle: Text(
                      cartera['tareas']?.toString().trim().isNotEmpty == true
                          ? cartera['tareas'].toString()
                          : cartera['es_titular'] == true
                              ? 'Tu cargo en la mesa directiva.'
                              : 'Formas parte del equipo de este cargo.',
                    ),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () {
                      if (esTesoreria) {
                        _abrirTesoreria();
                      } else {
                        context.push(
                          '/organizacion/${widget.organizacionId}/cartera/${cartera['id']}',
                        );
                      }
                    },
                  ),
                );
              }),
            ],

            const SizedBox(height: 20),

            // INVITACIONES E INGRESOS
            if (_puedeGestionarInvitaciones)
              Card(
                child: ListTile(
                  leading: const Icon(Icons.group_add_outlined),
                  title: const Text('Invitaciones e ingresos'),
                  subtitle: const Text(
                    'Generar códigos y gestionar solicitudes de ingreso.',
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: _abrirInvitaciones,
                ),
              ),

            if (permisos.contains('coro') && !puedeAdministrarDirectiva)
              Card(
                child: ListTile(
                  leading: const Icon(Icons.mic_none_outlined),
                  title: const Text('Equipos de música y alabanza'),
                  subtitle: const Text(
                    'Coordinar a las directoras, músicos, líderes de alabanza, ensayos e integrantes.',
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: _abrirCoro,
                ),
              ),

            if (permisos.contains('asignaciones'))
              Card(
                child: ListTile(
                  leading: const Icon(Icons.assignment_ind_outlined),
                  title: const Text('Asignaciones de jóvenes'),
                  subtitle: const Text(
                    'Revisar afinidades sugeridas y cambiar el área asignada.',
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: _abrirAsignaciones,
                ),
              ),

            const SizedBox(height: 10),

            // MÓDULOS DE LA ORGANIZACIÓN
            if (permisos.contains('miembros'))
              Card(
                child: ListTile(
                  leading: const Icon(Icons.people_outline),
                  title: const Text('Miembros'),
                  subtitle: const Text(
                    'Consultar integrantes activos y sus datos de contacto.',
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: _abrirMiembros,
                ),
              ),

            if (puedeAdministrarDirectiva)
              Card(
                child: ListTile(
                  leading: const Icon(Icons.groups_outlined),
                  title: const Text('Líderes y equipos'),
                  subtitle: const Text(
                    'Crear cargos, asignar miembros y configurar permisos.',
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: _abrirEquipo,
                ),
              ),

            if (puedeAdministrarDirectiva)
              Card(
                child: ListTile(
                  leading: const Icon(Icons.quiz_outlined),
                  title: const Text('Cuestionario de mi organización'),
                  subtitle: const Text(
                    'Ver, adaptar y publicar las preguntas para tus miembros.',
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => context.push(
                    '/organizacion/${widget.organizacionId}/cuestionario',
                  ),
                ),
              ),

            if (puedeVerTesoreria)
              Card(
                child: ListTile(
                  leading: const Icon(Icons.account_balance_wallet_outlined),
                  title: const Text('Tesorería'),
                  subtitle: const Text(
                    'Ver actividades, ganancia neta y saldo de caja.',
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: _abrirTesoreria,
                ),
              ),

            if (puedeVerSecretaria)
              Card(
                child: ListTile(
                  leading: const Icon(Icons.description_outlined),
                  title: const Text('Secretaría y actas'),
                  subtitle: const Text(
                    'Registrar reuniones, acuerdos, anexos y actas aprobadas.',
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: _abrirSecretaria,
                ),
              ),

            if (puedeVerTareas)
              Card(
                child: ListTile(
                  leading: const Icon(Icons.task_alt_outlined),
                  title: const Text('Tareas pendientes'),
                  subtitle: const Text(
                    'Consulta las tareas de la directiva y sus encargados.',
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => context.push(
                    '/organizacion/${widget.organizacionId}/secretaria/tareas',
                  ),
                ),
              ),

            if (puedeAdministrarDirectiva)
              _modulo('Estadísticas', Icons.bar_chart_outlined),
          ],
        ),
      ),
    );
  }

  IconData _iconoAreaServicio(String? codigo) {
    switch (codigo) {
      case 'ALB': return Icons.mic_none_outlined;
      case 'EVA': return Icons.campaign_outlined;
      case 'ENS': return Icons.menu_book_outlined;
      case 'CON': return Icons.waving_hand_outlined;
      case 'AYV': return Icons.nightlight_outlined;
      case 'LOG': return Icons.inventory_2_outlined;
      case 'INT': return Icons.volunteer_activism_outlined;
      case 'ADM': return Icons.share_outlined;
      case 'DEC': return Icons.auto_awesome_outlined;
      case 'MUL': return Icons.present_to_all_outlined;
      default: return Icons.work_outline;
    }
  }

  Widget _modulo(String titulo, IconData icono) {
    return Card(
      child: ListTile(
        leading: Icon(icono),
        title: Text(titulo),
        subtitle: const Text('Disponible en una siguiente etapa'),
        trailing: const Icon(Icons.lock_outline),
      ),
    );
  }
}
