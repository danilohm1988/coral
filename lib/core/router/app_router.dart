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

final appRouter = GoRouter(
  initialLocation: '/login',
  redirect: (context, state) {
    final uriString = state.uri.toString();

    if (uriString.contains('login-callback')) {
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

    // Obtener las membresías activas del usuario.
    final membresias = await supabase
        .from('organizacion_miembros')
        .select('id, estado, rol')
        .eq('usuario_id', usuario.id);

    final todasLasMembresias = membresias
        .map((m) => m['id'] as String)
        .toList();

    final idsMembresiasActivas = membresias
        .where((m) => m['estado'] == 'activo')
        .map((m) => m['id'] as String)
        .toList();

    final rolesActivos = membresias
        .where((m) => m['estado'] == 'activo')
        .map((m) => m['rol']?.toString())
        .toList();
    const rolesLiderazgo = {'propietario', 'administrador', 'lider'};
    if (rolesActivos.isNotEmpty &&
        rolesActivos.every((rol) => rolesLiderazgo.contains(rol))) {
      return '/home';
    }

    final esDuenoGlobal = await supabase
        .from('roles_globales')
        .select('usuario_id')
        .eq('usuario_id', usuario.id)
        .eq('rol', 'dueno_global')
        .eq('estado', 'activo')
        .maybeSingle();
    if (esDuenoGlobal != null) return '/home';

    final perfil = await supabase
        .from('perfiles_miembros')
        .select('usuario_id')
        .eq('usuario_id', usuario.id)
        .maybeSingle();
    if (perfil == null) return '/perfil-miembro';

    if (idsMembresiasActivas.isEmpty) {
      return '/home';
    }

    final evaluaciones = await supabase
        .from('cuestionario_evaluaciones')
        .select('id')
        .inFilter('organizacion_miembro_id', todasLasMembresias)
        .eq('estado', 'completada')
        .limit(1);

    if (evaluaciones.isNotEmpty) {
      return '/home';
    }

    final version = await supabase
        .from('cuestionario_versiones')
        .select('id')
        .eq('estado', 'publicada')
        .order('numero_version', ascending: false)
        .limit(1)
        .maybeSingle();
    if (version == null) return '/home';

    return '/cuestionario';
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
