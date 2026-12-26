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
import '../../features/organizaciones/presentation/screens/area_servicio_modulo_screen.dart';
import '../../features/organizaciones/presentation/screens/calendario_organizacion_screen.dart';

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
      builder: (context, state) => CuestionarioAdminScreen(
        organizacionId: state.pathParameters['id']!,
      ),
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
      path: '/organizacion/:id/secretaria/tareas',
      builder: (context, state) => TareasPendientesScreen(
        organizacionId: state.pathParameters['id']!,
      ),
    ),
    GoRoute(
      path: '/organizacion/:id/calendario',
      builder: (context, state) => CalendarioOrganizacionScreen(
        organizacionId: state.pathParameters['id']!,
        eventoId: state.uri.queryParameters['evento'],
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
      path: '/organizacion/:id/area-servicio/:codigo',
      builder: (context, state) => AreaServicioModuloScreen(
        organizacionId: state.pathParameters['id']!,
        codigo: state.pathParameters['codigo']!,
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

    // Obtener las membresías activas del usuario.
    final membresias = await supabase
        .from('organizacion_miembros')
        .select('id, organizacion_id, estado, rol')
        .eq('usuario_id', usuario.id);

    final membresiasActivas = membresias
        .where((m) => m['estado'] == 'activo')
        .toList();

    final esDuenoGlobal = await supabase
        .from('roles_globales')
        .select('usuario_id')
        .eq('usuario_id', usuario.id)
        .eq('rol', 'dueno_global')
        .eq('estado', 'activo')
        .maybeSingle();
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

    // Conserva el Inicio del líder cuando ya completó un cuestionario en al
    // menos una de sus organizaciones. No debe quedar bloqueado por otra
    // organización a la que también pertenece y donde aún no respondió.
    var tieneEvaluacionVigente = false;
    for (final membresia in membresiasEvaluables) {
      final membresiaId = membresia['id'] as String;
      final organizacionId = membresia['organizacion_id']?.toString();
      Map<String, dynamic>? version;

      if (organizacionId != null) {
        final propia = await supabase
            .from('cuestionario_versiones')
            .select('id')
            .eq('organizacion_id', organizacionId)
            .eq('estado', 'publicada')
            .order('numero_version', ascending: false)
            .limit(1)
            .maybeSingle();
        if (propia != null) version = Map<String, dynamic>.from(propia);
      }

      version ??= await supabase
          .from('cuestionario_versiones')
          .select('id')
          .isFilter('organizacion_id', null)
          .eq('estado', 'publicada')
          .order('numero_version', ascending: false)
          .limit(1)
          .maybeSingle();

      if (version == null) continue;

      final evaluacionVigente = await supabase
          .from('cuestionario_evaluaciones')
          .select('id')
          .eq('organizacion_miembro_id', membresiaId)
          .eq('version_id', version['id'].toString())
          .eq('estado', 'completada')
          .limit(1)
          .maybeSingle();

      if (evaluacionVigente != null) {
        tieneEvaluacionVigente = true;
      }
    }

    return tieneEvaluacionVigente ? '/home' : '/cuestionario';
  }

  void _reintentar() {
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
            return const LoginScreen();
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
