import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../data/services/invitaciones_service.dart';

class InvitacionesScreen extends StatefulWidget {
  final String organizacionId;

  const InvitacionesScreen({super.key, required this.organizacionId});

  @override
  State<InvitacionesScreen> createState() => _InvitacionesScreenState();
}

class _InvitacionesScreenState extends State<InvitacionesScreen> {
  final InvitacionesService _service = InvitacionesService();

  List<Map<String, dynamic>> _invitaciones = [];
  List<Map<String, dynamic>> _solicitudes = [];

  bool _cargando = true;
  bool _generando = false;
  String? _error;

  static const Color _azul = Color(0xFF1264E8);
  static const Color _turquesa = Color(0xFF10BFB4);
  static const Color _fondo = Color(0xFFF3F6FC);
  static const Color _texto = Color(0xFF172B4D);
  static const Color _verde = Color(0xFF10A779);
  static const Color _rojo = Color(0xFFEF5350);

  @override
  void initState() {
    super.initState();
    _cargarDatos();
  }

  Future<void> _cargarDatos() async {
    setState(() {
      _cargando = true;
      _error = null;
    });

    try {
      final resultados = await Future.wait([
        _service.obtenerInvitaciones(organizacionId: widget.organizacionId),
        _service.obtenerSolicitudes(organizacionId: widget.organizacionId),
      ]);

      if (!mounted) return;

      setState(() {
        _invitaciones = resultados[0];
        _solicitudes = resultados[1];
        _cargando = false;
      });
    } catch (e) {
      if (!mounted) return;

      setState(() {
        _error = _mensajeError(e);
        _cargando = false;
      });
    }
  }

  String _mensajeError(Object error) {
    final mensaje = error.toString();

    if (mensaje.contains('permission denied') || mensaje.contains('42501')) {
      return 'No tienes permisos para consultar esta información.';
    }

    if (mensaje.contains('JWT') || mensaje.contains('authenticated')) {
      return 'Tu sesión no está disponible. Inicia sesión nuevamente.';
    }

    return mensaje.replaceFirst('Exception: ', '');
  }

  Future<void> _crearInvitacion() async {
    if (_generando) return;

    setState(() {
      _generando = true;
    });

    try {
      final codigo = await _service.crearInvitacion(
        organizacionId: widget.organizacionId,
      );

      if (!mounted) return;

      await Clipboard.setData(ClipboardData(text: codigo));

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Invitación creada. Código copiado.')),
      );

      await _cargarDatos();
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(_mensajeError(e)), backgroundColor: _rojo),
      );
    } finally {
      if (mounted) {
        setState(() {
          _generando = false;
        });
      }
    }
  }

  Future<void> _copiarCodigo(String codigo) async {
    await Clipboard.setData(ClipboardData(text: codigo));

    if (!mounted) return;

    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Código copiado.')));
  }

  Future<void> _revocarInvitacion(Map<String, dynamic> invitacion) async {
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Revocar invitación'),
          content: const Text(
            '¿Quieres desactivar este código? '
            'Los usuarios ya no podrán utilizarlo para solicitar ingreso.',
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(dialogContext, false);
              },
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () {
                Navigator.pop(dialogContext, true);
              },
              child: const Text('Revocar'),
            ),
          ],
        );
      },
    );

    if (!mounted || confirmar != true) return;

    try {
      await _service.revocarInvitacion(
        invitacionId: invitacion['id'].toString(),
      );

      if (!mounted) return;

      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Invitación revocada.')));

      await _cargarDatos();
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(_mensajeError(e)), backgroundColor: _rojo),
      );
    }
  }

  Future<void> _resolverSolicitud(
    Map<String, dynamic> solicitud, {
    required bool aprobar,
  }) async {
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: Text(aprobar ? 'Aprobar ingreso' : 'Rechazar solicitud'),
          content: Text(
            aprobar
                ? '¿Confirmas que deseas permitir el ingreso de este usuario a la organización?'
                : '¿Confirmas que deseas rechazar esta solicitud?',
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(dialogContext, false);
              },
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () {
                Navigator.pop(dialogContext, true);
              },
              child: Text(aprobar ? 'Aprobar' : 'Rechazar'),
            ),
          ],
        );
      },
    );

    if (!mounted || confirmar != true) return;

    try {
      await _service.resolverSolicitud(
        solicitudId: solicitud['id'].toString(),
        aprobar: aprobar,
      );

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            aprobar
                ? 'Solicitud aprobada. El usuario ya pertenece a la organización.'
                : 'Solicitud rechazada.',
          ),
        ),
      );

      await _cargarDatos();
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(_mensajeError(e)), backgroundColor: _rojo),
      );
    }
  }

  String _formatearFecha(dynamic valor) {
    if (valor == null) return 'Sin fecha';

    final fecha = DateTime.tryParse(valor.toString());

    if (fecha == null) return 'Fecha no disponible';

    final local = fecha.toLocal();

    final dia = local.day.toString().padLeft(2, '0');
    final mes = local.month.toString().padLeft(2, '0');
    final anio = local.year.toString();

    return '$dia/$mes/$anio';
  }

  bool _estaExpirada(Map<String, dynamic> invitacion) {
    final expiraEn = invitacion['expira_en'];

    if (expiraEn == null) return false;

    final fecha = DateTime.tryParse(expiraEn.toString());

    if (fecha == null) return true;

    return fecha.isBefore(DateTime.now());
  }

  bool _estaActiva(Map<String, dynamic> invitacion) {
    return invitacion['estado'] == 'activo' && !_estaExpirada(invitacion);
  }

  @override
  Widget build(BuildContext context) {
    final solicitudesPendientes = _solicitudes
        .where((s) => s['estado'] == 'pendiente')
        .toList();

    final activas = _invitaciones.where(_estaActiva).length;

    return Scaffold(
      backgroundColor: _fondo,
      appBar: AppBar(
        backgroundColor: _azul,
        foregroundColor: Colors.white,
        elevation: 0,
        title: const Text(
          'Invitaciones e ingresos',
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
        ),
        actions: [
          IconButton(
            tooltip: 'Actualizar',
            onPressed: _cargando ? null : _cargarDatos,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: _cargando
          ? const Center(child: CircularProgressIndicator(color: _azul))
          : _error != null
          ? _construirError()
          : RefreshIndicator(
              color: _azul,
              onRefresh: _cargarDatos,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 28),
                children: [
                  _construirEncabezado(),
                  const SizedBox(height: 18),
                  _construirResumen(activas, solicitudesPendientes.length),
                  const SizedBox(height: 16),
                  _construirBotonInvitacion(),
                  const SizedBox(height: 26),
                  _construirTitulo(
                    'Solicitudes pendientes',
                    Icons.people_alt_outlined,
                    solicitudesPendientes.length,
                  ),
                  const SizedBox(height: 12),
                  _construirSolicitudes(solicitudesPendientes),
                  const SizedBox(height: 26),
                  _construirTitulo('Historial de solicitudes', Icons.history),
                  const SizedBox(height: 12),
                  _construirHistorial(),
                  const SizedBox(height: 26),
                  _construirTitulo('Códigos de invitación', Icons.link),
                  const SizedBox(height: 12),
                  _construirInvitaciones(),
                ],
              ),
            ),
    );
  }

  Widget _construirEncabezado() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(20, 22, 20, 28),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [Color(0xFF104DAF), Color(0xFF1264E8), Color(0xFF10BFB4)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.only(
          bottomLeft: Radius.circular(28),
          bottomRight: Radius.circular(28),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(9),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Icon(
                  Icons.account_tree_rounded,
                  color: Colors.white,
                  size: 30,
                ),
              ),
              const SizedBox(width: 10),
              const Text(
                'Coral',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 27,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 0.3,
                ),
              ),
            ],
          ),
          const SizedBox(height: 25),
          const Text(
            'Invitaciones e ingresos',
            style: TextStyle(
              color: Colors.white,
              fontSize: 23,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 7),
          Text(
            'Gestiona el acceso a tu organización',
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.9),
              fontSize: 14,
            ),
          ),
        ],
      ),
    );
  }

  Widget _construirResumen(int activas, int pendientes) {
    return Row(
      children: [
        Expanded(
          child: _tarjetaResumen(
            titulo: 'Invitaciones activas',
            valor: activas.toString(),
            icono: Icons.link_rounded,
            color: _azul,
            fondo: const Color(0xFFE2EDFF),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: _tarjetaResumen(
            titulo: 'Solicitudes pendientes',
            valor: pendientes.toString(),
            icono: Icons.people_alt_rounded,
            color: _turquesa,
            fondo: const Color(0xFFDDF8F5),
          ),
        ),
      ],
    );
  }

  Widget _tarjetaResumen({
    required String titulo,
    required String valor,
    required IconData icono,
    required Color color,
    required Color fondo,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 17),
      decoration: BoxDecoration(
        color: fondo,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icono, color: color, size: 29),
          const SizedBox(height: 10),
          Text(
            valor,
            style: const TextStyle(
              color: _texto,
              fontSize: 27,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            titulo,
            style: const TextStyle(
              color: _texto,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  Widget _construirBotonInvitacion() {
    return SizedBox(
      height: 55,
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: const LinearGradient(colors: [_azul, _turquesa]),
          borderRadius: BorderRadius.circular(17),
          boxShadow: [
            BoxShadow(
              color: _azul.withValues(alpha: 0.20),
              blurRadius: 12,
              offset: const Offset(0, 5),
            ),
          ],
        ),
        child: ElevatedButton.icon(
          onPressed: _generando ? null : _crearInvitacion,
          icon: _generando
              ? const SizedBox(
                  width: 19,
                  height: 19,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : const Icon(Icons.add_link_rounded),
          label: Text(
            _generando
                ? 'Generando invitación...'
                : 'Generar código de invitación',
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
          ),
          style: ElevatedButton.styleFrom(
            backgroundColor: Colors.transparent,
            foregroundColor: Colors.white,
            disabledBackgroundColor: Colors.transparent,
            shadowColor: Colors.transparent,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(17),
            ),
          ),
        ),
      ),
    );
  }

  Widget _construirTitulo(String titulo, IconData icono, [int? cantidad]) {
    return Row(
      children: [
        Icon(icono, color: _azul, size: 23),
        const SizedBox(width: 9),
        Expanded(
          child: Text(
            titulo,
            style: const TextStyle(
              color: _texto,
              fontSize: 16,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
        if (cantidad != null && cantidad > 0)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: const BoxDecoration(
              color: _azul,
              shape: BoxShape.circle,
            ),
            child: Text(
              cantidad.toString(),
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
                fontSize: 12,
              ),
            ),
          ),
      ],
    );
  }

  Widget _construirSolicitudes(List<Map<String, dynamic>> solicitudes) {
    if (solicitudes.isEmpty) {
      return _tarjetaVacia(
        Icons.person_add_alt_1,
        'No hay solicitudes pendientes.',
      );
    }

    return Column(
      children: solicitudes.map((solicitud) {
        final nombre = solicitud['nombre_solicitante']?.toString().trim();
        final usuario = solicitud['usuario_solicitante']?.toString().trim();

        return Container(
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: const Color(0xFFE5ECF8)),
            boxShadow: [
              BoxShadow(
                color: _azul.withValues(alpha: 0.06),
                blurRadius: 12,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Column(
            children: [
              Row(
                children: [
                  CircleAvatar(
                    radius: 29,
                    backgroundColor: const Color(0xFFDCE9FF),
                    child: const Icon(
                      Icons.person_rounded,
                      color: _azul,
                      size: 34,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          nombre != null && nombre.isNotEmpty
                              ? nombre
                              : 'Nombre no disponible',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: _texto,
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          usuario != null && usuario.isNotEmpty
                              ? '@$usuario'
                              : 'Usuario no disponible',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Color(0xFF64748B),
                            fontSize: 13,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            const Icon(
                              Icons.calendar_today_outlined,
                              size: 13,
                              color: Color(0xFF64748B),
                            ),
                            const SizedBox(width: 5),
                            Flexible(
                              child: Text(
                                _formatearFecha(solicitud['created_at']),
                                style: const TextStyle(
                                  color: Color(0xFF64748B),
                                  fontSize: 12,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 15),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () {
                        _resolverSolicitud(solicitud, aprobar: false);
                      },
                      icon: const Icon(Icons.close, size: 18),
                      label: const Text('Rechazar'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: _rojo,
                        side: const BorderSide(color: _rojo),
                        padding: const EdgeInsets.symmetric(vertical: 11),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: () {
                        _resolverSolicitud(solicitud, aprobar: true);
                      },
                      icon: const Icon(Icons.check, size: 18),
                      label: const Text('Aprobar'),
                      style: FilledButton.styleFrom(
                        backgroundColor: _verde,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 11),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      }).toList(),
    );
  }

  Widget _construirHistorial() {
    final historial = _solicitudes
        .where((s) => s['estado'] != 'pendiente')
        .toList();

    if (historial.isEmpty) {
      return _tarjetaVacia(
        Icons.history,
        'Todavía no hay solicitudes resueltas.',
      );
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFE5ECF8)),
      ),
      child: Column(
        children: historial.map((solicitud) {
          final estado = solicitud['estado'].toString();
          final aprobado = estado == 'aprobada';

          final nombre = solicitud['nombre_solicitante']?.toString().trim();
          final usuario = solicitud['usuario_solicitante']?.toString().trim();

          return ListTile(
            contentPadding: const EdgeInsets.symmetric(vertical: 5),
            leading: CircleAvatar(
              backgroundColor: aprobado
                  ? const Color(0xFFDDF8EE)
                  : const Color(0xFFFFE5E5),
              child: Icon(
                aprobado ? Icons.check_circle_outline : Icons.cancel_outlined,
                color: aprobado ? _verde : _rojo,
              ),
            ),
            title: Text(
              nombre != null && nombre.isNotEmpty
                  ? nombre
                  : 'Nombre no disponible',
              style: const TextStyle(
                color: _texto,
                fontWeight: FontWeight.bold,
                fontSize: 14,
              ),
            ),
            subtitle: Text(
              '${usuario != null && usuario.isNotEmpty ? '@$usuario' : 'Usuario no disponible'}\n'
              '${aprobado ? 'Aprobada' : 'Rechazada'} · ${_formatearFecha(solicitud['created_at'])}',
              style: const TextStyle(fontSize: 12),
            ),
            isThreeLine: true,
          );
        }).toList(),
      ),
    );
  }

  Widget _construirInvitaciones() {
    if (_invitaciones.isEmpty) {
      return _tarjetaVacia(
        Icons.link_off,
        'Todavía no has generado invitaciones.',
      );
    }

    return Column(
      children: _invitaciones.map((invitacion) {
        final codigo = invitacion['codigo'].toString();
        final activa = _estaActiva(invitacion);

        return Container(
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.all(15),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: const Color(0xFFE5ECF8)),
            boxShadow: [
              BoxShadow(
                color: _azul.withValues(alpha: 0.04),
                blurRadius: 10,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.link_rounded,
                    color: activa ? _turquesa : Colors.grey,
                    size: 24,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      activa ? 'Invitación activa' : 'Invitación inactiva',
                      style: const TextStyle(
                        color: _texto,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 11,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: activa
                          ? const Color(0xFFDDF8EE)
                          : const Color(0xFFEEEEEE),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      activa ? 'Activa' : 'Inactiva',
                      style: TextStyle(
                        color: activa ? _verde : Colors.grey[700],
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 13),
              Row(
                children: [
                  Expanded(
                    child: SelectableText(
                      codigo,
                      style: const TextStyle(
                        color: _texto,
                        fontFamily: 'monospace',
                        fontWeight: FontWeight.bold,
                        fontSize: 17,
                        letterSpacing: 0.5,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Copiar código',
                    onPressed: () => _copiarCodigo(codigo),
                    icon: const Icon(Icons.copy_rounded, color: _azul),
                  ),
                ],
              ),
              const SizedBox(height: 5),
              Row(
                children: [
                  const Icon(
                    Icons.calendar_today_outlined,
                    size: 14,
                    color: Color(0xFF64748B),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'Creada: ${_formatearFecha(invitacion['created_at'])}',
                      style: const TextStyle(
                        color: Color(0xFF64748B),
                        fontSize: 12,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 5),
              Text(
                invitacion['expira_en'] == null
                    ? 'Sin fecha de expiración'
                    : 'Expira: ${_formatearFecha(invitacion['expira_en'])}',
                style: const TextStyle(color: Color(0xFF64748B), fontSize: 12),
              ),
              if (invitacion['estado'] == 'activo') ...[
                const Divider(height: 22),
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton.icon(
                    onPressed: () {
                      _revocarInvitacion(invitacion);
                    },
                    icon: const Icon(Icons.link_off, color: _rojo, size: 18),
                    label: const Text(
                      'Revocar invitación',
                      style: TextStyle(color: _rojo),
                    ),
                  ),
                ),
              ],
            ],
          ),
        );
      }).toList(),
    );
  }

  Widget _tarjetaVacia(IconData icono, String mensaje) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 24),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFE5ECF8)),
      ),
      child: Column(
        children: [
          Icon(icono, size: 32, color: const Color(0xFF9AAAC2)),
          const SizedBox(height: 9),
          Text(
            mensaje,
            textAlign: TextAlign.center,
            style: const TextStyle(color: Color(0xFF64748B), fontSize: 13),
          ),
        ],
      ),
    );
  }

  Widget _construirError() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.error_outline, size: 48, color: _rojo),
            const SizedBox(height: 12),
            Text(
              _error!,
              textAlign: TextAlign.center,
              style: const TextStyle(color: _texto),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: _cargarDatos,
              icon: const Icon(Icons.refresh),
              label: const Text('Reintentar'),
            ),
          ],
        ),
      ),
    );
  }
}
