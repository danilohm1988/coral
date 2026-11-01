import 'package:go_router/go_router.dart';
import 'package:flutter/material.dart';

import '../../features/auth/presentation/screens/login_screen.dart';
import '../../features/auth/presentation/screens/register_screen.dart';
import '../../features/auth/presentation/screens/cuestionario_screen.dart';
import '../../features/auth/presentation/screens/reset_password_screen.dart';
import '../../features/dashboard/presentation/screens/home_screen.dart';

final appRouter = GoRouter(
  initialLocation: '/login',

  redirect: (context, state) {
    // No redirigir automáticamente los callbacks de autenticación.
    // main.dart decidirá el destino según el evento de Supabase.
    return null;
  },

  routes: [
    GoRoute(path: '/login', builder: (context, state) => const LoginScreen()),

    GoRoute(
      path: '/register',
      builder: (context, state) => const RegisterScreen(),
    ),

    // Pantalla para establecer una nueva contraseña.
    GoRoute(
      path: '/reset-password',
      builder: (context, state) => const ResetPasswordScreen(),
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
