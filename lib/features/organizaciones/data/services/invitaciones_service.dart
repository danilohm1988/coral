import 'package:supabase_flutter/supabase_flutter.dart';

class InvitacionesService {
  final SupabaseClient _supabase = Supabase.instance.client;

  Future<String> crearInvitacion({required String organizacionId}) async {
    final resultado = await _supabase.rpc(
      'crear_invitacion_organizacion',
      params: {'p_organizacion_id': organizacionId, 'p_expira_en': null},
    );

    if (resultado == null || resultado.toString().isEmpty) {
      throw Exception('No se pudo generar el código de invitación.');
    }

    return resultado.toString();
  }

  Future<List<Map<String, dynamic>>> obtenerInvitaciones({
    required String organizacionId,
  }) async {
    final resultado = await _supabase
        .from('organizacion_invitaciones')
        .select('id, codigo, estado, expira_en, created_at')
        .eq('organizacion_id', organizacionId)
        .order('created_at', ascending: false);

    return List<Map<String, dynamic>>.from(resultado);
  }

  Future<List<Map<String, dynamic>>> obtenerSolicitudes({
    required String organizacionId,
  }) async {
    final resultado = await _supabase
        .from('solicitudes_ingreso')
        .select('id, usuario_id, estado, invitacion_id, created_at')
        .eq('organizacion_id', organizacionId)
        .order('created_at', ascending: false);

    final solicitudes = List<Map<String, dynamic>>.from(resultado);

    if (solicitudes.isEmpty) {
      return solicitudes;
    }

    final usuariosIds = solicitudes
        .map((solicitud) => solicitud['usuario_id'].toString())
        .toSet()
        .toList();

    final resultadoUsuarios = await _supabase
        .from('usuarios')
        .select('id, nombre, usuario')
        .inFilter('id', usuariosIds);

    final usuariosPorId = {
      for (final usuario in resultadoUsuarios)
        usuario['id'].toString(): usuario,
    };

    return solicitudes.map((solicitud) {
      final datosUsuario = usuariosPorId[solicitud['usuario_id'].toString()];

      return {
        ...solicitud,
        'nombre_solicitante': datosUsuario?['nombre'],
        'usuario_solicitante': datosUsuario?['usuario'],
      };
    }).toList();
  }

  Future<void> resolverSolicitud({
    required String solicitudId,
    required bool aprobar,
  }) async {
    await _supabase.rpc(
      'resolver_solicitud_ingreso',
      params: {'p_solicitud_id': solicitudId, 'p_aprobar': aprobar},
    );
  }

  Future<void> revocarInvitacion({required String invitacionId}) async {
    await _supabase.rpc(
      'revocar_invitacion_organizacion',
      params: {'p_invitacion_id': invitacionId},
    );
  }

  Future<String> solicitarIngresoPorCodigo({required String codigo}) async {
    final resultado = await _supabase.rpc(
      'solicitar_ingreso_por_codigo',
      params: {'p_codigo': codigo.trim()},
    );

    if (resultado == null) {
      throw Exception('No se pudo enviar la solicitud de ingreso.');
    }

    return resultado.toString();
  }
}
