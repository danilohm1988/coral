import 'package:go_router/go_router.dart';
import 'package:flutter/material.dart';
import '../../features/auth/presentation/screens/login_screen.dart';
import '../../features/auth/presentation/screens/register_screen.dart';
import '../../features/auth/presentation/screens/cuestionario_screen.dart';
import '../../features/dashboard/presentation/screens/home_screen.dart';

final appRouter = GoRouter(
  initialLocation: '/login',
  // Interceptor global: Atrapa cualquier variante del callback de Google (con o sin parámetros)
  redirect: (context, state) {
    final uriString = state.uri.toString();
    if (uriString.contains('login-callback')) {
      return '/cuestionario';
    }
    return null;
  },
  routes: [
    GoRoute(path: '/login', builder: (context, state) => const LoginScreen()),
    GoRoute(
      path: '/register',
      builder: (context, state) => const RegisterScreen(),
    ),
    GoRoute(
      path: '/cuestionario',
      builder: (context, state) => const CuestionarioScreen(),
    ),
    GoRoute(
      path: '/resultados/:perfil',
      builder: (context, state) {
        final perfil = Uri.decodeComponent(
          state.pathParameters['perfil'] ?? 'Desconocido',
        );
        return Scaffold(
          appBar: AppBar(title: const Text('¡Felicidades!')),
          body: Center(
            child: Text(
              'Tu ministerio es:\n$perfil',
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
            ),
          ),
        );
      },
    ),
    GoRoute(path: '/home', builder: (context, state) => const HomeScreen()),
  ],
);
