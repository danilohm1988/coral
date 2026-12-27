import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../router/app_router.dart';

class PushNotificationService {
  PushNotificationService._();

  static const _apiKey = String.fromEnvironment(
    'FIREBASE_API_KEY',
    defaultValue: 'AIzaSyCC77Aj3ZaiXyH5wRWb91lukSx-GVLVKTo',
  );
  static const _iosApiKey = String.fromEnvironment(
    'FIREBASE_IOS_API_KEY',
    defaultValue: 'AIzaSyBVXAp_BqK-0XfQvgtx2ggBZgoRyPpp3Jg',
  );
  static const _projectId = String.fromEnvironment(
    'FIREBASE_PROJECT_ID',
    defaultValue: 'coral-c570f',
  );
  static const _senderId = String.fromEnvironment(
    'FIREBASE_MESSAGING_SENDER_ID',
    defaultValue: '463775479185',
  );
  static const _androidAppId = String.fromEnvironment(
    'FIREBASE_ANDROID_APP_ID',
    defaultValue: '1:463775479185:android:cf03a8d839f15e8a5a9630',
  );
  static const _iosAppId = String.fromEnvironment(
    'FIREBASE_IOS_APP_ID',
    defaultValue: '1:463775479185:ios:8fee3c095de8af945a9630',
  );
  static const _iosBundleId = String.fromEnvironment(
    'FIREBASE_IOS_BUNDLE_ID',
    defaultValue: 'com.example.coral',
  );
  static const _webAppId = String.fromEnvironment('FIREBASE_WEB_APP_ID');
  static const _authDomain = String.fromEnvironment('FIREBASE_AUTH_DOMAIN');
  static const _storageBucket = String.fromEnvironment(
    'FIREBASE_STORAGE_BUCKET',
    defaultValue: 'coral-c570f.firebasestorage.app',
  );
  static const _vapidKey = String.fromEnvironment('FIREBASE_WEB_VAPID_KEY');

  static FirebaseMessaging? _messaging;
  static bool _initializado = false;
  static bool _disponible = false;
  static Future<void>? _inicializando;
  static Completer<String>? _fidPendiente;

  static bool get disponible => _disponible;

  static String? get _appId {
    if (kIsWeb) return _webAppId;
    return switch (defaultTargetPlatform) {
      TargetPlatform.android => _androidAppId,
      TargetPlatform.iOS => _iosAppId,
      _ => null,
    };
  }

  static String get _apiKeyForPlatform =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS ? _iosApiKey : _apiKey;

  static Future<void> inicializar() {
    if (_initializado) return Future<void>.value();
    return _inicializando ??= _inicializar();
  }

  static Future<void> _inicializar() async {
    final appId = _appId;
    if (_apiKeyForPlatform.isEmpty ||
        _projectId.isEmpty ||
        _senderId.isEmpty ||
        appId == null ||
        appId.isEmpty ||
        (kIsWeb && _vapidKey.isEmpty)) {
      debugPrint('Firebase push no está configurado; se omite el registro del dispositivo.');
      _initializado = true;
      _inicializando = null;
      return;
    }
    try {
      await Firebase.initializeApp(
        options: FirebaseOptions(
          apiKey: _apiKeyForPlatform,
          appId: appId,
          messagingSenderId: _senderId,
          projectId: _projectId,
          authDomain: _authDomain.isEmpty ? null : _authDomain,
          storageBucket: _storageBucket.isEmpty ? null : _storageBucket,
          iosBundleId: !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS
              ? _iosBundleId
              : null,
        ),
      );
      _messaging = FirebaseMessaging.instance;
      FirebaseMessaging.onMessageOpenedApp.listen(_abrirNotificacion);
      final inicial = await _messaging!.getInitialMessage();
      if (inicial != null) _abrirNotificacion(inicial);
      _messaging!.onRegistered.listen((fid) {
        final pendiente = _fidPendiente;
        if (pendiente != null && !pendiente.isCompleted) {
          pendiente.complete(fid);
        }
        unawaited(_guardarFidSeguro(fid));
      }, onError: (Object error) {
        debugPrint('No se pudo registrar el dispositivo en Firebase: $error');
        final pendiente = _fidPendiente;
        if (pendiente != null && !pendiente.isCompleted) {
          pendiente.completeError(error);
        }
      });
      _disponible = true;
    } catch (error) {
      debugPrint('No se pudo inicializar Firebase Messaging: $error');
    } finally {
      _initializado = true;
      _inicializando = null;
    }
  }

  static Future<bool> solicitarPermisoYRegistrar() async {
    await inicializar();
    final messaging = _messaging;
    if (!_disponible || messaging == null) return false;
    try {
      final permiso = await messaging.requestPermission(
        alert: true,
        badge: true,
        sound: true,
      );
      if (permiso.authorizationStatus != AuthorizationStatus.authorized &&
          permiso.authorizationStatus != AuthorizationStatus.provisional) {
        return false;
      }
      if (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS) {
        var tokenApns = await messaging.getAPNSToken();
        for (var intento = 0; tokenApns == null && intento < 10; intento++) {
          await Future<void>.delayed(const Duration(milliseconds: 500));
          tokenApns = await messaging.getAPNSToken();
        }
        if (tokenApns == null) return false;
      }
      final registro = Completer<String>();
      _fidPendiente = registro;
      await messaging.register(vapidKey: kIsWeb ? _vapidKey : null);
      final fid = await registro.future.timeout(const Duration(seconds: 15));
      await _guardarFid(fid);
      return fid.isNotEmpty;
    } catch (error) {
      debugPrint('No se pudo registrar este dispositivo para notificaciones: $error');
      return false;
    } finally {
      _fidPendiente = null;
    }
  }

  static Future<void> _guardarFidSeguro(String fid) async {
    try {
      await _guardarFid(fid);
    } catch (error) {
      debugPrint('No se pudo guardar el registro de notificaciones: $error');
    }
  }

  static Future<void> _guardarFid(String fid) async {
    final usuario = Supabase.instance.client.auth.currentUser;
    if (usuario == null || fid.isEmpty) return;
    final plataforma = kIsWeb
        ? 'web'
        : switch (defaultTargetPlatform) {
            TargetPlatform.android => 'android',
            TargetPlatform.iOS => 'ios',
            _ => 'otra',
          };
    await Supabase.instance.client.from('coral_dispositivos_push').upsert({
      'installation_id': fid,
      'user_id': usuario.id,
      'plataforma': plataforma,
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    });
  }

  static void _abrirNotificacion(RemoteMessage mensaje) {
    final ruta = mensaje.data['route']?.toString();
    final notificacionId = mensaje.data['notification_id']?.toString();
    final usuarioId = Supabase.instance.client.auth.currentUser?.id;
    if (notificacionId != null && usuarioId != null) {
      unawaited(
        Supabase.instance.client
            .from('coral_notificaciones')
            .update({'leida_en': DateTime.now().toUtc().toIso8601String()})
            .eq('id', notificacionId)
            .eq('usuario_id', usuarioId)
            .then((_) {})
            .catchError((Object error) {
              debugPrint('No se pudo marcar la notificación como leída: $error');
            }),
      );
    }
    if (ruta != null && ruta.startsWith('/')) appRouter.go(ruta);
  }
}
