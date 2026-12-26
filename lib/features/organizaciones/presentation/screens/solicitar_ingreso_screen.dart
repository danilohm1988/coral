import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../data/services/invitaciones_service.dart';

class SolicitarIngresoScreen extends StatefulWidget {
  const SolicitarIngresoScreen({super.key});

  @override
  State<SolicitarIngresoScreen> createState() => _SolicitarIngresoScreenState();
}

class _SolicitarIngresoScreenState extends State<SolicitarIngresoScreen> {
  final _formKey = GlobalKey<FormState>();
  final _codigoController = TextEditingController();
  final _service = InvitacionesService();
  final _supabase = Supabase.instance.client;

  bool _enviando = false;
  bool _cargandoSolicitudes = true;

  List<Map<String, dynamic>> _solicitudes = [];

  @override
  void initState() {
    super.initState();
    _cargarSolicitudes();
  }

  @override
  void dispose() {
    _codigoController.dispose();
    super.dispose();
  }

  Future<void> _cargarSolicitudes() async {
    final usuario = _supabase.auth.currentUser;

    if (usuario == null) {
      if (mounted) {
        setState(() => _cargandoSolicitudes = false);
      }
      return;
    }

    try {
      final resultado = await _supabase
          .from('solicitudes_ingreso')
          .select('id, organizacion_id, estado, created_at')
          .eq('usuario_id', usuario.id)
          .order('created_at', ascending: false);

      final membresiaActiva = await _supabase
          .from('organizacion_miembros')
          .select('id')
          .eq('usuario_id', usuario.id)
          .eq('estado', 'activo')
          .limit(1)
          .maybeSingle();

      if (membresiaActiva != null) {
        if (mounted) context.go('/inicio');
        return;
      }

      if (!mounted) return;

      setState(() {
        _solicitudes = List<Map<String, dynamic>>.from(resultado);
        _cargandoSolicitudes = false;
      });
    } catch (e) {
      if (!mounted) return;

      setState(() => _cargandoSolicitudes = false);
      _mostrarMensaje('No se pudieron cargar tus solicitudes: $e');
    }
  }

  Future<void> _enviarSolicitud() async {
    if (!_formKey.currentState!.validate()) return;

    if (_supabase.auth.currentUser == null) {
      _mostrarMensaje('Debes iniciar sesión para solicitar ingreso.');
      return;
    }

    setState(() => _enviando = true);

    try {
      await _service.solicitarIngresoPorCodigo(codigo: _codigoController.text);

      if (!mounted) return;

      _codigoController.clear();
      _mostrarMensaje(
        'Solicitud enviada. El responsable de la organización debe aprobarla.',
      );

      await _cargarSolicitudes();
    } on PostgrestException catch (e) {
      if (!mounted) return;

      _mostrarMensaje(e.message);
    } catch (e) {
      if (!mounted) return;

      _mostrarMensaje('No se pudo enviar la solicitud: $e');
    } finally {
      if (mounted) {
        setState(() => _enviando = false);
      }
    }
  }

  void _mostrarMensaje(String mensaje) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(mensaje)));
  }

  String _nombreEstado(String estado) {
    switch (estado) {
      case 'pendiente':
        return 'Pendiente de aprobación';
      case 'aprobada':
        return 'Aprobada';
      case 'rechazada':
        return 'Rechazada';
      case 'cancelada':
        return 'Cancelada';
      default:
        return estado;
    }
  }

  Color _colorEstado(String estado) {
    switch (estado) {
      case 'aprobada':
        return Colors.green;
      case 'rechazada':
      case 'cancelada':
        return Colors.red;
      default:
        return Colors.orange;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Unirme a una organización')),
      body: RefreshIndicator(
        onRefresh: _cargarSolicitudes,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Icon(Icons.group_add_outlined, size: 44),
                      const SizedBox(height: 12),
                      const Text(
                        'Ingresar con código de invitación',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'Introduce el código que te compartió el responsable '
                        'de la organización. Tu ingreso quedará pendiente '
                        'hasta que sea aprobado.',
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 20),
                      TextFormField(
                        controller: _codigoController,
                        textCapitalization: TextCapitalization.none,
                        autocorrect: false,
                        decoration: const InputDecoration(
                          labelText: 'Código de invitación',
                          hintText: 'Pega aquí tu código',
                          border: OutlineInputBorder(),
                          prefixIcon: Icon(Icons.key),
                        ),
                        validator: (valor) {
                          if (valor == null || valor.trim().isEmpty) {
                            return 'Introduce el código de invitación.';
                          }

                          if (valor.trim().length < 16) {
                            return 'El código no parece válido.';
                          }

                          return null;
                        },
                      ),
                      const SizedBox(height: 16),
                      FilledButton.icon(
                        onPressed: _enviando ? null : _enviarSolicitud,
                        icon: _enviando
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(Icons.send),
                        label: Text(
                          _enviando
                              ? 'Enviando solicitud...'
                              : 'Enviar solicitud',
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 24),
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'Mis solicitudes de ingreso',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                ),
                IconButton(
                  onPressed: _cargarSolicitudes,
                  icon: const Icon(Icons.refresh),
                  tooltip: 'Actualizar',
                ),
              ],
            ),
            if (_cargandoSolicitudes)
              const Center(
                child: Padding(
                  padding: EdgeInsets.all(24),
                  child: CircularProgressIndicator(),
                ),
              )
            else if (_solicitudes.isEmpty)
              const Card(
                child: Padding(
                  padding: EdgeInsets.all(16),
                  child: Text(
                    'Todavía no has enviado solicitudes de ingreso.',
                    textAlign: TextAlign.center,
                  ),
                ),
              )
            else
              ..._solicitudes.map((solicitud) {
                final estado = solicitud['estado']?.toString() ?? 'desconocido';

                return Card(
                  child: ListTile(
                    leading: const Icon(Icons.apartment),
                    title: Text(
                      'Organización ${solicitud['organizacion_id']}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: Text(_nombreEstado(estado)),
                    trailing: Icon(
                      estado == 'aprobada'
                          ? Icons.check_circle
                          : estado == 'rechazada' || estado == 'cancelada'
                          ? Icons.cancel
                          : Icons.hourglass_top,
                      color: _colorEstado(estado),
                    ),
                  ),
                );
              }),
          ],
        ),
      ),
    );
  }
}
