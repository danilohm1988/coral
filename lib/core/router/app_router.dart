import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../features/auth/presentation/screens/login_screen.dart';
import '../../features/auth/presentation/screens/register_screen.dart';
import '../../features/auth/presentation/screens/reset_password_screen.dart';
import '../../features/auth/presentation/screens/cuestionario_screen.dart';
import '../../features/auth/presentation/screens/perfil_miembro_screen.dart';
import '../../features/dashboard/presentation/screens/home_screen.dart';
import '../../features/dashboard/presentation/screens/resultados_screen.dart';
import '../../features/suscripciones/presentation/screens/suscripciones_screen.dart';
import '../../features/organizaciones/presentation/screens/organizacion_admin_screen.dart';
import '../../features/organizaciones/presentation/screens/invitaciones_screen.dart';
import '../../features/organizaciones/presentation/screens/solicitar_ingreso_screen.dart';
import '../../features/dashboard/presentation/screens/cuestionario_admin_screen.dart';
import '../../features/dashboard/presentation/screens/mi_asignacion_screen.dart';
import '../../features/dashboard/presentation/screens/notificaciones_screen.dart';
import '../../features/organizaciones/presentation/screens/asignaciones_screen.dart';
import '../../features/coro/presentation/screens/coro_integrantes_screen.dart';
import '../../features/coro/presentation/screens/coro_ensayos_screen.dart';
import '../../features/coro/presentation/screens/coro_asistencia_screen.dart';
import '../../features/coro/presentation/screens/coro_repertorio_screen.dart';
import '../../features/coro/presentation/screens/coro_partes_screen.dart';
import '../../features/coro/presentation/screens/coro_avisos_screen.dart';
import '../../features/organizaciones/presentation/screens/miembros_screen.dart';
import '../../features/organizaciones/presentation/screens/equipo_liderazgo_screen.dart';
import '../../features/organizaciones/presentation/screens/tesoreria_screen.dart';
import '../../features/organizaciones/presentation/screens/secretaria_screen.dart';
import '../../features/organizaciones/presentation/screens/tareas_pendientes_screen.dart';
import '../../features/organizaciones/presentation/screens/area_cargo_screen.dart';
import '../../features/organizaciones/presentation/screens/calendario_organizacion_screen.dart';
import '../../features/organizaciones/presentation/screens/cultos_familiares_screen.dart';
import '../../features/organizaciones/presentation/screens/refrigerio_solicitudes_screen.dart';
import '../../features/organizaciones/presentation/screens/logistica_screen.dart';
import '../../features/organizaciones/presentation/screens/logistica_solicitud_screen.dart';
import '../../features/organizaciones/presentation/screens/tesoreria_anticipo_screen.dart';
import '../../features/organizaciones/presentation/screens/decoracion_solicitudes_screen.dart';
import '../../features/organizaciones/presentation/screens/redes_sociales_screen.dart';
import '../../features/organizaciones/presentation/screens/discipulado_screen.dart';

final appRouter = GoRouter(
  initialLocation: '/inicio',
  redirect: (context, state) {
    final uriString = state.uri.toString();

    if (uriString.contains('login-callback')) {
      return '/inicio';
    }

    // En web el navegador puede conservar /home después de un hot restart.
    // Pasar por /inicio vuelve a comprobar la versión vigente del cuestionario.
    if (state.matchedLocation == '/home') {
      return '/inicio';
    }

    return null;
  },
  routes: [
    GoRoute(path: '/login', builder: (context, state) => const LoginScreen()),
    GoRoute(
      path: '/reset-password',
      builder: (context, state) => const ResetPasswordScreen(),
    ),
    GoRoute(
      path: '/register',
      builder: (context, state) => const RegisterScreen(),
    ),
    GoRoute(
      path: '/inicio',
      builder: (context, state) => const InicioCoralScreen(),
    ),
    GoRoute(
      path: '/notificaciones',
      builder: (context, state) => const NotificacionesScreen(),
    ),
    GoRoute(
      path: '/cuestionario',
      builder: (context, state) => const CuestionarioScreen(),
    ),
    GoRoute(
      path: '/perfil-miembro',
      builder: (context, state) => const PerfilMiembroScreen(),
    ),
    GoRoute(
      path: '/resultados/:perfil',
      builder: (context, state) {
        final perfil = state.pathParameters['perfil'] ?? 'Desconocido';
        return ResultadosScreen(perfil: perfil);
      },
    ),
    GoRoute(
      path: '/admin/cuestionario',
      builder: (context, state) => const CuestionarioAdminScreen(),
    ),
    GoRoute(
      path: '/organizacion/:id/cuestionario',
      builder: (context, state) =>
          CuestionarioAdminScreen(organizacionId: state.pathParameters['id']!),
    ),
    GoRoute(
      path: '/mi-asignacion',
      builder: (context, state) => const MiAsignacionScreen(),
    ),
    GoRoute(path: '/home', builder: (context, state) => const HomeScreen()),
    GoRoute(
      path: '/suscripciones',
      builder: (context, state) => const SuscripcionesScreen(),
    ),
    GoRoute(
      path: '/organizacion/:id/miembros',
      builder: (context, state) =>
          MiembrosScreen(organizacionId: state.pathParameters['id']!),
    ),
    GoRoute(
      path: '/organizacion/:id/equipo',
      builder: (context, state) =>
          EquipoLiderazgoScreen(organizacionId: state.pathParameters['id']!),
    ),
    GoRoute(
      path: '/organizacion/:id/tesoreria',
      builder: (context, state) =>
          TesoreriaScreen(organizacionId: state.pathParameters['id']!),
    ),
    GoRoute(
      path: '/organizacion/:id/secretaria',
      builder: (context, state) =>
          SecretariaScreen(organizacionId: state.pathParameters['id']!),
    ),
    GoRoute(
      path: '/organizacion/:id/discipulado',
      builder: (context, state) => DiscipuladoScreen(
        organizacionId: state.pathParameters['id']!,
        modoEncargado:
            state.uri.queryParameters['modo'] == 'encargado',
      ),
    ),
    GoRoute(
      path: '/organizacion/:id/secretaria/tareas',
      builder: (context, state) =>
          TareasPendientesScreen(organizacionId: state.pathParameters['id']!),
    ),
    GoRoute(
      path: '/organizacion/:id/calendario',
      builder: (context, state) => CalendarioOrganizacionScreen(
        organizacionId: state.pathParameters['id']!,
        eventoId: state.uri.queryParameters['evento'],
      ),
    ),
    GoRoute(
      path: '/organizacion/:id/cultos-familiares',
      builder: (context, state) => CultosFamiliaresScreen(
        organizacionId: state.pathParameters['id']!,
        modoEncargado: state.uri.queryParameters['modo'] == 'encargado',
        modoAireLibre: state.uri.queryParameters['modo'] == 'aire-libre',
        eventoIdInicial: state.uri.queryParameters['evento'],
      ),
    ),
    GoRoute(
      path: '/organizacion/:id/refrigerio-solicitudes',
      builder: (context, state) => RefrigerioSolicitudesScreen(
        organizacionId: state.pathParameters['id']!,
        cargoId: state.uri.queryParameters['cargo'],
      ),
    ),
    GoRoute(
      path: '/organizacion/:id/decoracion-solicitudes',
      builder: (context, state) => DecoracionSolicitudesScreen(
        organizacionId: state.pathParameters['id']!,
        cargoId: state.uri.queryParameters['cargo'],
      ),
    ),
    GoRoute(
      path: '/organizacion/:id/redes-sociales',
      builder: (context, state) => RedesSocialesScreen(
        organizacionId: state.pathParameters['id']!,
        cargoId: state.uri.queryParameters['cargo']!,
      ),
    ),
    GoRoute(
      path: '/organizacion/:id/logistica/:cargoId',
      builder: (context, state) => LogisticaScreen(
        organizacionId: state.pathParameters['id']!,
        cargoId: state.pathParameters['cargoId']!,
      ),
    ),
    GoRoute(
      path: '/organizacion/:id/logistica-solicitud/:cargoId',
      builder: (context, state) => LogisticaSolicitudScreen(
        organizacionId: state.pathParameters['id']!,
        cargoId: state.pathParameters['cargoId']!,
      ),
    ),
    GoRoute(
      path: '/organizacion/:id/cartera/:cargoId/anticipos',
      builder: (context, state) => TesoreriaAnticipoScreen(
        organizacionId: state.pathParameters['id']!,
        cargoId: state.pathParameters['cargoId']!,
      ),
    ),
    GoRoute(
      path: '/organizacion/:id/cartera/:cargoId',
      builder: (context, state) => AreaCargoScreen(
        organizacionId: state.pathParameters['id']!,
        cargoId: state.pathParameters['cargoId']!,
      ),
    ),
    GoRoute(
      path: '/organizacion/:id/invitaciones',
      builder: (context, state) {
        final organizacionId = state.pathParameters['id']!;
        return InvitacionesScreen(organizacionId: organizacionId);
      },
    ),
    GoRoute(
      path: '/organizacion/:id/asignaciones',
      builder: (context, state) =>
          AsignacionesScreen(organizacionId: state.pathParameters['id']!),
    ),
    GoRoute(
      path: '/organizacion/:id',
      builder: (context, state) {
        final organizacionId = state.pathParameters['id']!;
        return OrganizacionAdminScreen(organizacionId: organizacionId);
      },
    ),
    GoRoute(
      path: '/organizacion/:id/coro',
      builder: (context, state) =>
          CoroIntegrantesScreen(organizacionId: state.pathParameters['id']!),
    ),
    GoRoute(
      path: '/organizacion/:id/coro/ensayos',
      builder: (context, state) =>
          CoroEnsayosScreen(organizacionId: state.pathParameters['id']!),
    ),
    GoRoute(
      path: '/organizacion/:id/coro/avisos',
      builder: (context, state) =>
          CoroAvisosScreen(organizacionId: state.pathParameters['id']!),
    ),
    GoRoute(
      path: '/organizacion/:id/coro/ensayos/:ensayoId/asistencia',
      builder: (context, state) => CoroAsistenciaScreen(
        organizacionId: state.pathParameters['id']!,
        ensayoId: state.pathParameters['ensayoId']!,
      ),
    ),
    GoRoute(
      path: '/organizacion/:id/coro/repertorio',
      builder: (context, state) =>
          CoroRepertorioScreen(organizacionId: state.pathParameters['id']!),
    ),
    GoRoute(
      path: '/organizacion/:id/coro/repertorio/:cancionId/preparacion',
      builder: (context, state) => CoroPartesScreen(
        organizacionId: state.pathParameters['id']!,
        cancionId: state.pathParameters['cancionId']!,
      ),
    ),
    GoRoute(
      path: '/solicitar-ingreso',
      builder: (context, state) => const SolicitarIngresoScreen(),
    ),
  ],
);

class InicioCoralScreen extends StatefulWidget {
  const InicioCoralScreen({super.key});

  @override
  State<InicioCoralScreen> createState() => _InicioCoralScreenState();
}

class _InicioCoralScreenState extends State<InicioCoralScreen> {
  late Future<String> _destinoFuture;

  @override
  void initState() {
    super.initState();
    _destinoFuture = _determinarDestino();
  }

  Future<String> _determinarDestino() async {
    final supabase = Supabase.instance.client;
    final usuario = supabase.auth.currentUser;

    if (usuario == null) {
      return '/login';
    }

    // Membership and global role do not depend on each other, so load them
    // together. Profile lookup stays after membership validation so pending
    // applicants keep the existing request-access route.
    final comprobaciones = await Future.wait<dynamic>(<Future<dynamic>>[
      supabase
          .from('organizacion_miembros')
          .select('id, organizacion_id, estado, rol')
          .eq('usuario_id', usuario.id),
      supabase
          .from('roles_globales')
          .select('usuario_id')
          .eq('usuario_id', usuario.id)
          .eq('rol', 'dueno_global')
          .eq('estado', 'activo')
          .maybeSingle(),
    ]);
    final membresias = comprobaciones[0] as List<dynamic>;

    final membresiasActivas = membresias
        .where((m) => m['estado'] == 'activo')
        .toList();

    final esDuenoGlobal = comprobaciones[1];
    if (esDuenoGlobal != null) return '/home';

    // Una persona primero debe solicitar ingreso con el código de su
    // organización. El perfil de miembro y el cuestionario se habilitan
    // después de que el líder apruebe la membresía.
    if (membresiasActivas.isEmpty) return '/solicitar-ingreso';

    final perfil = await supabase
        .from('perfiles_miembros')
        .select('usuario_id')
        .eq('usuario_id', usuario.id)
        .maybeSingle();
    if (perfil == null) return '/perfil-miembro';

    // La persona propietaria es quien compra la membresía y queda exenta.
    // Los demás líderes y miembros sí deben completar el cuestionario.
    final membresiasEvaluables = membresiasActivas
        .where((m) => m['rol']?.toString().toLowerCase() != 'propietario')
        .toList();
    if (membresiasEvaluables.isEmpty) return '/home';

    // Fetch published versions and completed evaluations in three requests
    // instead of making two or three sequential requests per membership.
    final organizacionIds = membresiasEvaluables
        .map((m) => m['organizacion_id']?.toString())
        .whereType<String>()
        .toSet()
        .toList();
    final miembroIds = membresiasEvaluables
        .map((m) => m['id'].toString())
        .toList();
    final consultasCuestionario = await Future.wait<dynamic>(<Future<dynamic>>[
      supabase
          .from('cuestionario_versiones')
          .select('id, organizacion_id, numero_version')
          .inFilter('organizacion_id', organizacionIds)
          .eq('estado', 'publicada')
          .order('numero_version', ascending: false),
      supabase
          .from('cuestionario_versiones')
          .select('id, organizacion_id, numero_version')
          .isFilter('organizacion_id', null)
          .eq('estado', 'publicada')
          .order('numero_version', ascending: false)
          .limit(1),
      supabase
          .from('cuestionario_evaluaciones')
          .select('organizacion_miembro_id, version_id')
          .inFilter('organizacion_miembro_id', miembroIds)
          .eq('estado', 'completada'),
    ]);
    final versionesPropias = List<Map<String, dynamic>>.from(
      consultasCuestionario[0] as List,
    );
    final versionesPorOrganizacion = <String, String>{};
    for (final version in versionesPropias) {
      versionesPorOrganizacion.putIfAbsent(
        version['organizacion_id'].toString(),
        () => version['id'].toString(),
      );
    }
    final versionesGlobales = List<Map<String, dynamic>>.from(
      consultasCuestionario[1] as List,
    );
    final versionGlobal = versionesGlobales.isEmpty
        ? null
        : versionesGlobales.first['id'].toString();
    final evaluaciones = List<Map<String, dynamic>>.from(
      consultasCuestionario[2] as List,
    );
    final evaluacionesCompletadas = evaluaciones
        .map((e) => '${e['organizacion_miembro_id']}::${e['version_id']}')
        .toSet();

    // Preserve the behavior: one completed evaluation in any active
    // membership is enough to reach Home.
    final tieneEvaluacionVigente = membresiasEvaluables.any((membresia) {
      final organizacionId = membresia['organizacion_id']?.toString();
      final versionId = organizacionId == null
          ? versionGlobal
          : versionesPorOrganizacion[organizacionId] ?? versionGlobal;
      if (versionId == null) return false;
      return evaluacionesCompletadas.contains('${membresia['id']}::$versionId');
    });

    return tieneEvaluacionVigente ? '/home' : '/cuestionario';
  }

  void _reintentar() {
    if (!mounted) return;
    setState(() {
      _destinoFuture = _determinarDestino();
    });
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<String>(
      future: _destinoFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }

        if (snapshot.hasError) {
          return Scaffold(
            body: Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.cloud_off_rounded,
                      size: 48,
                      color: Colors.redAccent,
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      'No pudimos comprobar tu cuestionario.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'Comprueba tu conexión e inténtalo nuevamente.',
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 20),
                    ElevatedButton(
                      onPressed: _reintentar,
                      child: const Text('Reintentar'),
                    ),
                  ],
                ),
              ),
            ),
          );
        }

        switch (snapshot.data) {
          case '/login':
            return LoginScreen(onLoginSuccess: _reintentar);
          case '/perfil-miembro':
            return const PerfilMiembroScreen();
          case '/cuestionario':
            return const CuestionarioScreen();
          case '/home':
          default:
            return const HomeScreen();
        }
      },
    );
  }
}
