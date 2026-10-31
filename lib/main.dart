import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'core/router/app_router.dart';
import 'core/theme/app_theme.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Inicializar Supabase con flujo PKCE para móviles
  await Supabase.initialize(
    url: 'https://dscqhykwsfdxgswsvjdb.supabase.co',
    publishableKey: 'sb_publishable_GKVPw440ne4dkUnrl5or5Q_WBwxD2vp',
    authOptions: const FlutterAuthClientOptions(
      authFlowType: AuthFlowType.pkce,
    ),
  );

  // Escuchador global: redirige al cuestionario en cuanto Google autentica
  Supabase.instance.client.auth.onAuthStateChange.listen((data) {
    if (data.event == AuthChangeEvent.signedIn) {
      appRouter.go('/cuestionario');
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
