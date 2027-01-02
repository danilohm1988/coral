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
  bool puedeVerResumenTesoreria = false;
  bool puedeVerSecretaria = false;
  List<Map<String, dynamic>> misCarteras = [];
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
      final rolMiembro = (membresia['rol']?.toString() ?? '').toLowerCase();
      final esAdminOrganizacion =
          rolMiembro == 'propietario' || rolMiembro == 'administrador';
      const modulos = ['miembros', 'invitaciones', 'asignaciones', 'coro'];
      final carga = await Future.wait<dynamic>(<Future<dynamic>>[
        supabase
            .from('organizacion_cargos_directiva')
            .select(
              'id, nombre, tareas, afinidad_codigo, permisos, asignado_miembro_id',
            )
            .eq('organizacion_id', widget.organizacionId),
        supabase
            .from('organizaciones')
            .select('id, nombre, descripcion, estado')
            .eq('id', widget.organizacionId)
            .single(),
        for (final modulo in modulos)
          supabase.rpc(
            'coral_puede_gestionar_modulo',
            params: {
              'p_organizacion_id': widget.organizacionId,
              'p_modulo': modulo,
            },
          ),
        supabase.rpc(
          'coral_puede_ver_resumen_tesoreria',
          params: {'p_organizacion_id': widget.organizacionId},
        ),
      ]);

      final cargosDirectiva = List<Map<String, dynamic>>.from(carga[0] as List);
      final cargosPropios = cargosDirectiva
          .where(
            (cargo) => cargo['asignado_miembro_id']?.toString() == miembroId,
          )
          .map((cargo) => {...cargo, 'es_titular': true})
          .toList();
      final apoyosPropios = await supabase
          .from('organizacion_cargo_apoyos')
          .select('cargo_id')
          .eq('organizacion_id', widget.organizacionId)
          .eq('organizacion_miembro_id', miembroId);
      final idsApoyoRefrigerio = apoyosPropios
          .map((apoyo) => apoyo['cargo_id'].toString())
          .toSet();
      final cargosApoyoRefrigerio = cargosDirectiva
          .where(
            (cargo) =>
                cargo['asignado_miembro_id']?.toString() != miembroId &&
                idsApoyoRefrigerio.contains(cargo['id'].toString()) &&
                _normalizarCargo(cargo['nombre']?.toString()) ==
                    'encargado de refrigerio',
          )
          .map((cargo) => {...cargo, 'es_titular': false, 'es_apoyo': true})
          .toList();
      // Los apoyos solo abren Refrigerio porque esa cartera tiene un equipo
      // operativo; los demás módulos siguen reservados al titular.
      final carterasUsuario = [...cargosPropios, ...cargosApoyoRefrigerio];
      final carterasPorArea = <String, Map<String, dynamic>>{};
      for (final cargo in carterasUsuario) {
        final codigo =
            _codigoAfinidadCargo(cargo) ??
            _codigoAreaServicioDeCargo(cargo['nombre']?.toString());
        if (codigo != null) carterasPorArea.putIfAbsent(codigo, () => cargo);
      }
      final carterasPersonales = carterasUsuario;

      final puedeVerTesoreria = carga[6] as bool;
      final permisosAsignados = <String>{};
      if (esAdminOrganizacion) {
        for (var i = 0; i < modulos.length; i++) {
          if (carga[2 + i] == true) permisosAsignados.add(modulos[i]);
        }
      } else {
        for (final cargo in cargosPropios) {
          final valores = cargo['permisos'];
          if (valores is List) {
            permisosAsignados.addAll(valores.map((v) => v.toString()));
          }
        }
      }
      final puedeVerSecretaria = carterasUsuario.any(
        (cargo) => _esCargoSecretaria(cargo['nombre']?.toString()),
      );
      if (!mounted) return;

      setState(() {
        rol = membresia['rol'] as String?;
        organizacion = Map<String, dynamic>.from(carga[1] as Map);
        permisos = permisosAsignados;
        puedeAdministrarDirectiva = esAdminOrganizacion;
        puedeVerResumenTesoreria = puedeVerTesoreria;
        this.puedeVerSecretaria = puedeVerSecretaria;
        misCarteras = carterasPersonales;
        carterasPorAreaServicio = carterasPorArea;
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

  void _abrirCultosFamiliares() {
    context.push('/organizacion/${widget.organizacionId}/cultos-familiares');
  }

  bool _esCargoSecretaria(String? nombre) {
    final texto = (nombre ?? '')
        .toLowerCase()
        .trim()
        .replaceAll('á', 'a')
        .replaceAll('é', 'e')
        .replaceAll('í', 'i')
        .replaceAll('ó', 'o')
        .replaceAll('ú', 'u');
    return texto.startsWith('secretaria') || texto.startsWith('secretario');
  }

  void _abrirAreaServicio(String codigo) {
    final cartera = carterasPorAreaServicio[codigo];
    if (cartera != null) {
      if (codigo == 'LOG') {
        context.push(
          '/organizacion/${widget.organizacionId}/logistica/${cartera['id']}',
        );
        return;
      }
      context.push(
        '/organizacion/${widget.organizacionId}/cartera/${cartera['id']}',
      );
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Este módulo aparece cuando tienes el cargo asignado.'),
      ),
    );
  }

  String? _codigoAreaServicioDeCargo(String? nombre) {
    final texto = (nombre ?? '')
        .toLowerCase()
        .trim()
        .replaceAll('á', 'a')
        .replaceAll('é', 'e')
        .replaceAll('í', 'i')
        .replaceAll('ó', 'o')
        .replaceAll('ú', 'u');
    if (texto == 'encargado de evangelismo') return 'EVA';
    if (texto == 'encargado de logistica') return 'LOG';
    if (texto == 'encargado de discipulado' ||
        texto == 'encargado de consolidacion y nuevos convertidos') {
      return 'ENS';
    }
    if (texto == 'encargado de ayunos y vigilias' ||
        texto == 'encargado de ayuno y vigilia') {
      return 'AYV';
    }
    if (texto == 'encargado de intercesion') return 'INT';
    if (texto == 'encargado de redes sociales') return 'ADM';
    if (texto == 'encargado de decoracion y ambientacion') return 'DEC';
    if (texto == 'encargado de multimedia y proyeccion') return 'MUL';
    return null;
  }

  String _normalizarCargo(String? nombre) => (nombre ?? '')
      .toLowerCase()
      .trim()
      .replaceAll('á', 'a')
      .replaceAll('é', 'e')
      .replaceAll('í', 'i')
      .replaceAll('ó', 'o')
      .replaceAll('ú', 'u');

  String? _codigoAfinidadCargo(Map<String, dynamic> cargo) {
    final valor = cargo['afinidad_codigo']?.toString().trim();
    return valor == null || valor.isEmpty ? null : valor.toUpperCase();
  }

  bool _esCargoDeMusicaOAlabanza(String? nombre) {
    final texto = (nombre ?? '')
        .toLowerCase()
        .trim()
        .replaceAll('á', 'a')
        .replaceAll('é', 'e')
        .replaceAll('í', 'i')
        .replaceAll('ó', 'o')
        .replaceAll('ú', 'u');
    return texto.contains('1ra directora del coral') ||
        texto.contains('1er directora del coral') ||
        texto.contains('primera directora del coral') ||
        texto.contains('primer directora del coral') ||
        texto.contains('2da directora del coral') ||
        texto.contains('2do directora del coral') ||
        texto.contains('segunda directora del coral') ||
        texto.contains('segundo directora del coral') ||
        texto.contains('3era directora del coral') ||
        texto.contains('3ra directora del coral') ||
        texto.contains('3er directora del coral') ||
        texto.contains('tercera directora del coral') ||
        texto.contains('tercer directora del coral') ||
        texto.contains('lider de musicos') ||
        texto.contains('lider de alabanza');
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
    final tieneCarteraTesoreria = misCarteras.any((cartera) {
      final nombreCartera = cartera['nombre']?.toString().toLowerCase() ?? '';
      return nombreCartera.startsWith('tesorero') ||
          nombreCartera.startsWith('tesorera');
    });
    final tieneCarteraSecretaria = misCarteras.any(
      (cartera) => _esCargoSecretaria(cartera['nombre']?.toString()),
    );
    final carterasVisibles = misCarteras.where((cartera) {
      final nombreCartera = cartera['nombre']?.toString().toLowerCase() ?? '';
      return !nombreCartera.startsWith('tesorero') &&
          !nombreCartera.startsWith('tesorera');
    }).toList();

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
            const SizedBox(height: 8),
            Card(
              child: ListTile(
                leading: const Icon(Icons.home_work_outlined),
                title: const Text('Solicitar culto familiar'),
                subtitle: const Text(
                  'Solicita un culto familiar o consulta los que están programados.',
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: _abrirCultosFamiliares,
              ),
            ),
            const SizedBox(height: 8),
            Card(
              child: ListTile(
                leading: const Icon(Icons.menu_book_outlined),
                title: const Text('Curso de Discipulado'),
                subtitle: const Text(
                  'Ver los materiales y el seguimiento del grupo en que participas.',
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.push(
                  '/organizacion/${widget.organizacionId}/discipulado',
                ),
              ),
            ),
            if (puedeVerResumenTesoreria || puedeAdministrarDirectiva)
              Card(
                child: ListTile(
                  leading: const Icon(Icons.account_balance_wallet_outlined),
                  title: Text(
                    tieneCarteraTesoreria ? 'Tesorería' : 'Saldo en caja',
                  ),
                  subtitle: Text(
                    tieneCarteraTesoreria
                        ? 'Abrir tu módulo de Tesorería.'
                        : 'Consultar el monto disponible en caja.',
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: _abrirTesoreria,
                ),
              ),

            if (carterasVisibles.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text(
                'Mis áreas de trabajo',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 4),
              ...carterasVisibles.map((cartera) {
                final nombreCartera = cartera['nombre'].toString();
                final esTesoreria =
                    cartera['es_titular'] == true &&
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
                      } else if (_esCargoSecretaria(nombreCartera)) {
                        _abrirSecretaria();
                      } else if (_normalizarCargo(nombreCartera) ==
                          'encargado de discipulado') {
                        context.push(
                          '/organizacion/${widget.organizacionId}/cartera/${cartera['id']}',
                        );
                      } else if (_esCargoDeMusicaOAlabanza(nombreCartera)) {
                        _abrirCoro();
                      } else if (_codigoAreaServicioDeCargo(nombreCartera) !=
                          null) {
                        _abrirAreaServicio(
                          _codigoAfinidadCargo(cartera) ??
                              _codigoAreaServicioDeCargo(nombreCartera)!,
                        );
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

            if (puedeVerSecretaria && !tieneCarteraSecretaria)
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

            if (puedeAdministrarDirectiva)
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
