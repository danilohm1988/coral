import 'package:flutter/foundation.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class AppUpdateInfo {
  const AppUpdateInfo({
    required this.version,
    required this.buildNumber,
    required this.downloadUrl,
    required this.notes,
  });

  final String version;
  final int buildNumber;
  final String downloadUrl;
  final String notes;
}

class AppUpdateService {
  AppUpdateService._();

  static Future<AppUpdateInfo?> buscarActualizacionAndroid() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return null;

    try {
      final paquete = await PackageInfo.fromPlatform();
      final buildActual = int.tryParse(paquete.buildNumber) ?? 0;
      final version = await Supabase.instance.client
          .from('coral_versiones_app')
          .select('version_nombre, version_codigo, enlace_descarga, notas')
          .eq('plataforma', 'android')
          .eq('activa', true)
          .order('version_codigo', ascending: false)
          .limit(1)
          .maybeSingle();

      if (version == null) return null;
      final buildDisponible = (version['version_codigo'] as num?)?.toInt() ?? 0;
      final enlace = version['enlace_descarga']?.toString().trim() ?? '';
      final uri = Uri.tryParse(enlace);
      if (buildDisponible <= buildActual ||
          uri == null ||
          !const ['http', 'https'].contains(uri.scheme) ||
          uri.host.isEmpty) {
        return null;
      }

      return AppUpdateInfo(
        version: version['version_nombre']?.toString() ?? 'Nueva versión',
        buildNumber: buildDisponible,
        downloadUrl: enlace,
        notes: version['notas']?.toString().trim() ?? '',
      );
    } catch (error) {
      debugPrint('No se pudo consultar la actualización de Coral: $error');
      return null;
    }
  }
}
