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
      final cargosPropios = List<Map<String, dynamic>>.from(
        await supabase
            .from('organizacion_cargos_directiva')
            .select('id, nombre, tareas')
            .eq('organizacion_id', widget.organizacionId)
            .eq('asignado_miembro_id', miembroId),
      ).map((cargo) => {...cargo, 'es_titular': true}).toList();
      final apoyos = await supabase
          .from('organizacion_cargo_apoyos')
          .select('cargo_id')
          .eq('organizacion_id', widget.organizacionId)
          .eq('organizacion_miembro_id', miembroId);
      final idsApoyo = apoyos
          .map((apoyo) => apoyo['cargo_id'].toString())
          .where((id) => !cargosPropios.any((cargo) => cargo['id'].toString() == id))
          .toList();
      final cargosApoyo = idsApoyo.isEmpty
          ? <Map<String, dynamic>>[]
          : List<Map<String, dynamic>>.from(
              await supabase
                  .from('organizacion_cargos_directiva')
                  .select('id, nombre, tareas')
                  .eq('organizacion_id', widget.organizacionId)
                  .inFilter('id', idsApoyo),
            ).map((cargo) => {...cargo, 'es_titular': false}).toList();
      final carterasUsuario = [...cargosPropios, ...cargosApoyo];

      final datos = await supabase
          .from('organizaciones')
          .select('id, nombre, descripcion, estado')
          .eq('id', widget.organizacionId)
          .single();

      const modulos = ['miembros', 'invitaciones', 'asignaciones', 'coro'];
      final resultados = await Future.wait([
        for (final modulo in modulos)
          supabase.rpc(
            'coral_puede_gestionar_modulo',
            params: {
              'p_organizacion_id': widget.organizacionId,
              'p_modulo': modulo,
            },
          ),
      ]);
      final puedeGestionar =
          await supabase.rpc(
                'coral_es_lider_org',
                params: {'p_organizacion_id': widget.organizacionId},
              )
              as bool;
      final puedeVerSecretaria =
          await supabase.rpc(
                'coral_puede_ver_secretaria',
                params: {'p_organizacion_id': widget.organizacionId},
              )
              as bool;
      final puedeVerTareas = await supabase.rpc(
        'coral_puede_ver_tareas',
        params: {'p_organizacion_id': widget.organizacionId},
      ) as bool;
      if (!mounted) return;

      setState(() {
        rol = membresia['rol'] as String?;
        organizacion = datos;
        permisos = {
          for (var i = 0; i < modulos.length; i++)
            if (resultados[i] == true) modulos[i],
        };
        puedeAdministrarDirectiva = puedeGestionar;
        // Every active member may open the public activity summary. The
        // treasury screen separately gates private ledger details and edits.
        puedeVerTesoreria = true;
        this.puedeVerSecretaria = puedeVerSecretaria;
        this.puedeVerTareas = puedeVerTareas;
        misCarteras = carterasUsuario;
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

  void _abrirEquipo() {
    context.push('/organizacion/${widget.organizacionId}/equipo');
  }

  void _abrirTesoreria() {
    context.push('/organizacion/${widget.organizacionId}/tesoreria');
  }

  void _abrirSecretaria() {
    context.push('/organizacion/${widget.organizacionId}/secretaria');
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

            if (permisos.contains('coro'))
              Card(
                child: ListTile(
                  leading: const Icon(Icons.mic_none_outlined),
                  title: const Text('Coro e integrantes'),
                  subtitle: const Text(
                    'Registrar voces y revisar la lista por sección vocal.',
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

            _modulo('Estadísticas', Icons.bar_chart_outlined),
          ],
        ),
      ),
    );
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
