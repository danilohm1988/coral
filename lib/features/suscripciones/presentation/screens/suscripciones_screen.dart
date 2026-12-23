import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

class SuscripcionesScreen extends StatefulWidget {
  const SuscripcionesScreen({super.key});

  @override
  State<SuscripcionesScreen> createState() => _SuscripcionesScreenState();
}

class _SuscripcionesScreenState extends State<SuscripcionesScreen> {
  final SupabaseClient supabase = Supabase.instance.client;

  static const double precioMensual = 70.0;
  static const String moneda = 'BOB';
  static const String numeroWhatsApp = '59169225484';

  final TextEditingController nombreOrganizacionController =
      TextEditingController();
  final TextEditingController observacionesController = TextEditingController();
  final TextEditingController observacionesAdminController =
      TextEditingController();

  bool cargando = true;
  bool enviando = false;
  bool esDuenoGlobal = false;

  String? solicitudEnRevision;

  List<Map<String, dynamic>> solicitudes = [];

  @override
  void initState() {
    super.initState();
    cargarDatos();
  }

  @override
  void dispose() {
    nombreOrganizacionController.dispose();
    observacionesController.dispose();
    observacionesAdminController.dispose();
    super.dispose();
  }

  Future<void> cargarDatos() async {
    if (mounted) {
      setState(() => cargando = true);
    }

    try {
      final usuario = supabase.auth.currentUser;

      if (usuario == null) {
        throw Exception('No hay una sesión iniciada.');
      }

      final rol = await supabase
          .from('roles_globales')
          .select('id')
          .eq('usuario_id', usuario.id)
          .eq('rol', 'dueno_global')
          .eq('estado', 'activo')
          .maybeSingle();

      esDuenoGlobal = rol != null;

      if (esDuenoGlobal) {
        final respuesta = await supabase.rpc(
          'coral_dueno_listar_solicitudes_suscripcion',
        );
        solicitudes = List<Map<String, dynamic>>.from(respuesta as List);
        return;
      }

      final respuesta = await supabase
          .from('solicitudes_suscripcion')
          .select()
          .eq('usuario_id', usuario.id)
          .order('created_at', ascending: false);

      solicitudes = List<Map<String, dynamic>>.from(respuesta);
    } catch (e) {
      mostrarMensaje('Error al cargar solicitudes: $e');
    } finally {
      if (mounted) {
        setState(() => cargando = false);
      }
    }
  }

  Future<void> contactarWhatsApp({String? nombreOrganizacion}) async {
    final nombre = nombreOrganizacion?.trim();

    final mensaje = nombre != null && nombre.isNotEmpty
        ? 'Hola, acabo de solicitar la suscripción de Coral para '
              '$nombre. Quiero coordinar el pago de Bs 70 mensuales.'
        : 'Hola, quiero solicitar la suscripción de Coral para mi '
              'iglesia o comunidad. ¿Podemos coordinar el pago?';

    final uri = Uri.parse(
      'https://wa.me/$numeroWhatsApp?text=${Uri.encodeComponent(mensaje)}',
    );

    try {
      final abierto = await launchUrl(
        uri,
        mode: LaunchMode.externalApplication,
      );

      if (!abierto && mounted) {
        mostrarMensaje('No se pudo abrir WhatsApp.');
      }
    } catch (e) {
      if (mounted) {
        mostrarMensaje('No se pudo abrir WhatsApp: $e');
      }
    }
  }

  Future<void> enviarSolicitud() async {
    final usuario = supabase.auth.currentUser;

    if (usuario == null) {
      mostrarMensaje('Debes iniciar sesión.');
      return;
    }

    final nombre = nombreOrganizacionController.text.trim();
    final observaciones = observacionesController.text.trim();

    if (nombre.isEmpty) {
      mostrarMensaje('Escribe el nombre de tu iglesia o comunidad.');
      return;
    }

    setState(() => enviando = true);

    try {
      await supabase.from('solicitudes_suscripcion').insert({
        'usuario_id': usuario.id,
        'nombre_organizacion': nombre,
        'plan_solicitado': 'Suscripción Coral',
        'monto': precioMensual,
        'moneda': moneda,
        'observaciones_usuario': observaciones.isEmpty ? null : observaciones,
        'estado': 'pendiente',
        'organizacion_id': null,
      });

      nombreOrganizacionController.clear();
      observacionesController.clear();

      mostrarMensaje('Solicitud enviada. Ahora coordina el pago por WhatsApp.');

      await cargarDatos();

      if (!mounted) return;

      await contactarWhatsApp(nombreOrganizacion: nombre);
    } catch (e) {
      mostrarMensaje('No se pudo enviar la solicitud: $e');
    } finally {
      if (mounted) {
        setState(() => enviando = false);
      }
    }
  }

  Future<void> revisarSolicitud(
    Map<String, dynamic> solicitud,
    String nuevoEstado,
  ) async {
    final usuario = supabase.auth.currentUser;

    if (usuario == null || !esDuenoGlobal) return;

    final solicitudId = solicitud['id']?.toString();

    if (solicitudId == null || solicitudId.isEmpty) {
      mostrarMensaje('No se encontró el identificador de la solicitud.');
      return;
    }

    if (nuevoEstado == 'aprobada') {
      final confirmar = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Confirmar pago recibido'),
          content: const Text(
            'Antes de aprobar, verifica que el pago de Bs 70 '
            'haya ingresado correctamente en tu aplicación bancaria. '
            '¿Confirmas que recibiste el pago?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Sí, recibí el pago'),
            ),
          ],
        ),
      );

      if (!mounted || confirmar != true) return;
    }

    observacionesAdminController.clear();

    final observacion = await showDialog<String>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: Text(
            nuevoEstado == 'aprobada'
                ? 'Aprobar solicitud'
                : 'Rechazar solicitud',
          ),
          content: TextField(
            controller: observacionesAdminController,
            maxLines: 3,
            decoration: const InputDecoration(
              labelText: 'Observaciones del administrador',
              border: OutlineInputBorder(),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(
                dialogContext,
                observacionesAdminController.text.trim(),
              ),
              child: const Text('Confirmar'),
            ),
          ],
        );
      },
    );

    if (observacion == null) return;
    if (!mounted) return;

    setState(() => solicitudEnRevision = solicitudId);

    try {
      final resultado = await supabase.rpc(
        'coral_dueno_revisar_solicitud_suscripcion',
        params: {
          'p_solicitud_id': solicitud['id'],
          'p_aprobar': nuevoEstado == 'aprobada',
          'p_observaciones': observacion.isEmpty ? null : observacion,
        },
      );
      final datos = Map<String, dynamic>.from(resultado as Map);
      mostrarMensaje(
        nuevoEstado == 'aprobada'
            ? 'Pago confirmado. Iglesia creada: ${datos['organizacion_id']}'
            : 'Solicitud rechazada.',
      );

      await cargarDatos();
    } catch (e) {
      mostrarMensaje('No se pudo revisar la solicitud: $e');
    } finally {
      if (mounted) {
        setState(() => solicitudEnRevision = null);
      }
    }
  }

  void mostrarMensaje(String mensaje) {
    if (!mounted) return;

    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(mensaje)));
  }

  String fechaLegible(dynamic valor) {
    if (valor == null) return 'Sin fecha';

    final fecha = DateTime.tryParse(valor.toString());

    if (fecha == null) return 'Fecha no disponible';

    final local = fecha.toLocal();

    return '${local.day.toString().padLeft(2, '0')}/'
        '${local.month.toString().padLeft(2, '0')}/'
        '${local.year}';
  }

  Color colorEstado(String estado) {
    switch (estado) {
      case 'aprobada':
        return Colors.green;
      case 'rechazada':
        return Colors.red;
      case 'cancelada':
        return Colors.grey;
      default:
        return Colors.orange;
    }
  }

  Widget construirFormulario() {
    if (esDuenoGlobal) return const SizedBox.shrink();

    return Card(
      margin: const EdgeInsets.only(bottom: 20),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Solicitar suscripción',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            const Text(
              'Solicita tu propio espacio independiente dentro de Coral.',
            ),
            const SizedBox(height: 16),

            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.primaryContainer,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Suscripción Coral',
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 6),
                  const Text('Acceso a todas las funcionalidades.'),
                  const SizedBox(height: 12),
                  Text(
                    'Bs ${precioMensual.toStringAsFixed(0)} / mes',
                    style: const TextStyle(
                      fontSize: 25,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'Un único tipo de suscripción.',
                    style: TextStyle(fontSize: 12),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 18),

            TextField(
              controller: nombreOrganizacionController,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(
                labelText: 'Nombre de la iglesia o comunidad',
                hintText: 'Ej. Comunidad Vida Nueva',
                border: OutlineInputBorder(),
                prefixIcon: Icon(Icons.church),
              ),
            ),

            const SizedBox(height: 14),

            TextField(
              controller: observacionesController,
              maxLines: 3,
              decoration: const InputDecoration(
                labelText: 'Comentario adicional (opcional)',
                border: OutlineInputBorder(),
                alignLabelWithHint: true,
              ),
            ),

            const SizedBox(height: 14),

            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                border: Border.all(
                  color: Theme.of(context).colorScheme.outlineVariant,
                ),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.info_outline),
                      SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          '¿Cómo realizar el pago?',
                          style: TextStyle(fontWeight: FontWeight.bold),
                        ),
                      ),
                    ],
                  ),
                  SizedBox(height: 8),
                  Text(
                    'Primero envía tu solicitud. Después, conversa con '
                    'el administrador por WhatsApp para recibir el QR '
                    'y coordinar el pago. Tu suscripción se activará '
                    'cuando el pago sea verificado.',
                  ),
                ],
              ),
            ),

            const SizedBox(height: 18),

            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: enviando ? null : enviarSolicitud,
                icon: enviando
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.send),
                label: Text(enviando ? 'Enviando...' : 'Enviar solicitud'),
              ),
            ),

            const SizedBox(height: 10),

            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: enviando ? null : () => contactarWhatsApp(),
                icon: const Icon(Icons.chat),
                label: const Text('Contactar por WhatsApp'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget construirTarjeta(Map<String, dynamic> solicitud) {
    final estado = solicitud['estado']?.toString() ?? 'pendiente';

    final nombreOrganizacion =
        solicitud['nombre_organizacion']?.toString() ?? 'Sin nombre registrado';

    final solicitudId = solicitud['id']?.toString();

    final revisando =
        solicitudEnRevision != null && solicitudEnRevision == solicitudId;

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    nombreOrganizacion,
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                Chip(
                  label: Text(estado.toUpperCase()),
                  backgroundColor: colorEstado(estado).withValues(alpha: 0.15),
                  labelStyle: TextStyle(
                    color: colorEstado(estado),
                    fontWeight: FontWeight.bold,
                    fontSize: 11,
                  ),
                ),
              ],
            ),

            const SizedBox(height: 8),

            const Text(
              'Suscripción Coral',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),

            Text(
              'Importe: Bs ${solicitud['monto'] ?? 70} '
              '${solicitud['moneda'] ?? 'BOB'} / mes',
            ),

            if (esDuenoGlobal)
              Text(
                'Líder: ${solicitud['usuario_email'] ?? solicitud['usuario_id']}',
              ),

            Text('Solicitud: ${fechaLegible(solicitud['created_at'])}'),

            if (solicitud['observaciones_usuario'] != null)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  'Comentario del usuario: '
                  '${solicitud['observaciones_usuario']}',
                ),
              ),

            if (solicitud['observaciones_admin'] != null)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text('Respuesta: ${solicitud['observaciones_admin']}'),
              ),

            if (solicitud['organizacion_id'] != null)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  'Organización: ${solicitud['organizacion_id']}',
                  style: const TextStyle(fontSize: 12),
                ),
              ),

            if (esDuenoGlobal && estado == 'pendiente') ...[
              const Divider(height: 24),

              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: revisando
                          ? null
                          : () => revisarSolicitud(solicitud, 'rechazada'),
                      child: const Text('Rechazar'),
                    ),
                  ),

                  const SizedBox(width: 10),

                  Expanded(
                    child: FilledButton(
                      onPressed: revisando
                          ? null
                          : () => revisarSolicitud(solicitud, 'aprobada'),
                      child: revisando
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Text('Aprobar'),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(esDuenoGlobal ? 'Solicitudes de suscripción' : 'Mis suscripciones'),
        actions: [
          IconButton(
            onPressed: cargarDatos,
            icon: const Icon(Icons.refresh),
            tooltip: 'Actualizar',
          ),
        ],
      ),
      body: cargando
          ? const Center(child: CircularProgressIndicator())
          : esDuenoGlobal
              ? RefreshIndicator(
                  onRefresh: cargarDatos,
                  child: ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      const Text(
                        'Confirma el pago de Bs 70 para crear la iglesia y activar un mes de servicio.',
                        style: TextStyle(fontSize: 15),
                      ),
                      const SizedBox(height: 14),
                      if (solicitudes.isEmpty)
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 30),
                          child: Center(child: Text('Todavía no hay solicitudes.')),
                        )
                      else
                        ...solicitudes.map(construirTarjeta),
                    ],
                  ),
                )
          : RefreshIndicator(
              onRefresh: cargarDatos,
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  if (esDuenoGlobal)
                    const Padding(
                      padding: EdgeInsets.only(bottom: 16),
                      child: Text(
                        'Administración de solicitudes de suscripción',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),

                  construirFormulario(),

                  Text(
                    esDuenoGlobal
                        ? 'Solicitudes recibidas'
                        : 'Historial de solicitudes',
                    style: const TextStyle(
                      fontSize: 19,
                      fontWeight: FontWeight.bold,
                    ),
                  ),

                  const SizedBox(height: 12),

                  if (solicitudes.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 30),
                      child: Center(child: Text('Todavía no hay solicitudes.')),
                    )
                  else
                    ...solicitudes.map(construirTarjeta),
                ],
              ),
            ),
    );
  }
}
