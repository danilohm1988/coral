import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:app_links/app_links.dart';

import 'core/router/app_router.dart';
import 'core/theme/app_theme.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await Supabase.initialize(
    url: 'https://dscqhykwsfdxgswsvjdb.supabase.co',
    publishableKey: 'sb_publishable_GKVPw440ne4dkUnrl5or5Q_WBwxD2vp',
    authOptions: const FlutterAuthClientOptions(
      authFlowType: AuthFlowType.pkce,
      detectSessionInUri: false,
    ),
  );

  final supabase = Supabase.instance.client;

  // Escuchar los eventos de autenticación de Supabase.
  supabase.auth.onAuthStateChange.listen((data) {
    if (data.event == AuthChangeEvent.passwordRecovery) {
      appRouter.go('/reset-password');
      return;
    }

    if (data.event == AuthChangeEvent.signedIn) {
      final currentPath =
          appRouter.routerDelegate.currentConfiguration.uri.path;

      if (currentPath != '/reset-password') {
        appRouter.go('/cuestionario');
      }
    }
  });

  // Escuchar los enlaces que recibe Android.
  final appLinks = AppLinks();

  appLinks.uriLinkStream.listen((uri) async {
    debugPrint('ENLACE RECIBIDO: ${uri.scheme}://${uri.host}');

    if (uri.scheme == 'io.supabase.coral' &&
        uri.host == 'login-callback' &&
        uri.queryParameters.containsKey('code')) {
      try {
        await supabase.auth.getSessionFromUrl(uri);
        debugPrint('SESIÓN DE RECUPERACIÓN PROCESADA');
      } catch (e) {
        debugPrint('ERROR AL PROCESAR EL ENLACE: $e');
      }
    }
  });

  runApp(const CoralApp());
}

class CoralApp extends StatelessWidget {
  const CoralApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: 'Coral App',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.getTheme(),
      routerConfig: appRouter,
    );
  }
}
