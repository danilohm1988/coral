import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'core/router/app_router.dart';
import 'core/services/push_notification_service.dart';
import 'core/theme/app_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await Supabase.initialize(
    url: 'https://dscqhykwsfdxgswsvjdb.supabase.co',
    publishableKey: 'sb_publishable_GKVPw440ne4dkUnrl5or5Q_WBwxD2vp',
    authOptions: const FlutterAuthClientOptions(
      authFlowType: AuthFlowType.pkce,
    ),
  );

  Supabase.instance.client.auth.onAuthStateChange.listen((state) {
    if (state.event == AuthChangeEvent.passwordRecovery) {
      appRouter.go('/reset-password');
    }
    if (state.event == AuthChangeEvent.signedIn) {
      unawaited(PushNotificationService.solicitarPermisoYRegistrar());
    }
  });

  runApp(const CoralApp());

  // Push is optional during startup. Let the first screen render while the
  // Firebase SDK initializes in the background.
  unawaited(PushNotificationService.inicializar());
  if (Supabase.instance.client.auth.currentUser != null) {
    unawaited(PushNotificationService.solicitarPermisoYRegistrar());
  }
}

class CoralApp extends StatelessWidget {
  const CoralApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: 'Coral App',
      debugShowCheckedModeBanner: false,
      locale: const Locale('es'),
      supportedLocales: const [Locale('es')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: AppTheme.getTheme(),
      routerConfig: appRouter,
    );
  }
}
