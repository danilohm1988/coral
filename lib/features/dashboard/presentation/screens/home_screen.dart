import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../core/services/app_update_service.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final SupabaseClient _supabase = Supabase.instance.client;

  static const Color _azul = Color(0xFF1769AA);
  static const Color _azulOscuro = Color(0xFF104B80);
  static const Color _turquesa = Color(0xFF20BFA9);
  static const Color _fondo = Color(0xFFF3F8FC);
  static const Color _texto = Color(0xFF18344D);
  static const Color _textoSecundario = Color(0xFF718397);
  static const String _numeroWhatsApp = '59169225484';

  List<Map<String, dynamic>> _organizaciones = [];
  List<Map<String, dynamic>> _misAfinidades = [];
  List<Map<String, dynamic>> _solicitudesGlobales = [];
  List<Map<String, dynamic>> _avisosSuscripcion = [];
  Map<String, int> _conteoMiembros = {};
  String? _errorSolicitudesGlobales;

  bool _cargando = true;
  bool _esDuenoGlobal = false;
  bool _operando = false;
  bool _avisoActualizacionMostrado = false;
  int _notificacionesSinLeer = 0;
  String? _error;

  int get _totalOrganizaciones => _organizaciones.length;

  int get _organizacionesActivas =>
      _organizaciones.where((o) => o['estado'] == 'activa').length;

  int get _suscripcionesActivas => _organizaciones.where((o) {
    if (o['suscripcion_estado'] != 'activa') return false;
    final fin = DateTime.tryParse(o['periodo_hasta']?.toString() ?? '');
    return fin != null && fin.isAfter(DateTime.now());
  }).length;

  int get _suscripcionesVencidas => _organizaciones.where((o) {
    final estado = o['suscripcion_estado']?.toString();
    if (estado == 'vencida') return true;
    final fin = DateTime.tryParse(o['periodo_hasta']?.toString() ?? '');
    return estado == 'activa' && fin != null && !fin.isAfter(DateTime.now());
  }).length;

  int get _pagosEsteMes => _organizaciones.fold<int>(
    0,
    (total, o) => total + ((o['pagos_mes'] as num?)?.toInt() ?? 0),
  );

  int get _solicitudesPendientes => _solicitudesGlobales
      .where((solicitud) => solicitud['estado'] == 'pendiente')
      .length;

  double get _ingresosEsteMes => _organizaciones.fold<double>(
    0,
    (total, o) => total + ((o['ingresos_mes'] as num?)?.toDouble() ?? 0),
  );

  @override
  void initState() {
    super.initState();
    _cargarDatos();
    _revisarActualizacion();
  }

  Future<void> _revisarActualizacion() async {
    final actualizacion = await AppUpdateService.buscarActualizacionAndroid();
    if (!mounted || actualizacion == null || _avisoActualizacionMostrado) {
      return;
    }
    _avisoActualizacionMostrado = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Hay una nueva actualización de Coral'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Versión ${actualizacion.version} disponible.'),
                if (actualizacion.notes.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Text(actualizacion.notes),
                ],
                const SizedBox(height: 12),
                const Text(
                  'Al descargar el APK, Android te pedirá confirmar la instalación.',
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Más tarde'),
            ),
            FilledButton.icon(
              onPressed: () async {
                Navigator.of(dialogContext).pop();
                final abierta = await launchUrl(
                  Uri.parse(actualizacion.downloadUrl),
                  mode: LaunchMode.externalApplication,
                );
                if (!abierta && mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('No se pudo abrir la descarga del APK.'),
                    ),
                  );
                }
              },
              icon: const Icon(Icons.download_outlined),
              label: const Text('Descargar'),
            ),
          ],
        ),
      );
    });
  }

  Future<void> _cargarDatos() async {
    if (!mounted) return;

    setState(() {
      _cargando = true;
      _error = null;
    });

    try {
      final user = _supabase.auth.currentUser;
      if (user == null) {
        throw Exception('No hay una sesión iniciada.');
      }

      final rol = await _supabase
          .from('roles_globales')
          .select('rol, estado')
          .eq('usuario_id', user.id)
          .eq('rol', 'dueno_global')
          .eq('estado', 'activo')
          .maybeSingle();

      final esGlobal = rol != null;

      var notificacionesSinLeer = 0;
      Future<void> cargarNotificaciones() async {
        try {
          final notificaciones = await _supabase
              .from('coral_notificaciones')
              .select('id')
              .eq('usuario_id', user.id)
              .isFilter('leida_en', null);
          notificacionesSinLeer = notificaciones.length;
        } catch (_) {
          // The home screen stays available if the inbox is not configured.
        }
      }

      if (esGlobal) {
        await Future.wait([
          _cargarTodasLasOrganizaciones(),
          _cargarSolicitudesGlobales(),
          cargarNotificaciones(),
        ]);
        _misAfinidades = [];
      } else {
        await Future.wait([
          _cargarOrganizacionesDelUsuario(user.id),
          _cargarMisAfinidades(),
          _cargarAvisosSuscripcion(),
          cargarNotificaciones(),
        ]);
      }

      if (!mounted) return;

      setState(() {
        _esDuenoGlobal = esGlobal;
        _notificacionesSinLeer = notificacionesSinLeer;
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

  Future<void> _cargarSolicitudesGlobales() async {
    try {
      final respuesta = await _supabase.rpc(
        'coral_dueno_listar_solicitudes_suscripcion',
      );
      _solicitudesGlobales = List<Map<String, dynamic>>.from(respuesta as List);
      _errorSolicitudesGlobales = null;
    } catch (e) {
      _solicitudesGlobales = [];
      _errorSolicitudesGlobales = _mensajeError(e);
    }
  }

  Future<void> _abrirSolicitudesGlobales() async {
    await context.push('/suscripciones');
    if (mounted) await _cargarDatos();
  }

  Future<void> _cargarMisAfinidades() async {
    try {
      final respuesta = await _supabase.rpc('coral_mis_afinidades');
      _misAfinidades = List<Map<String, dynamic>>.from(respuesta as List);
    } catch (_) {
      _misAfinidades = [];
    }
  }

  Future<void> _cargarAvisosSuscripcion() async {
    try {
      final respuesta = await _supabase.rpc(
        'coral_mis_suscripciones_por_vencer',
      );
      _avisosSuscripcion = List<Map<String, dynamic>>.from(respuesta as List);
    } catch (_) {
      // La pantalla principal sigue disponible si la migración aún no se aplica.
      _avisosSuscripcion = [];
    }
  }

  Future<void> _contactarParaRenovar(String organizacion) async {
    final mensaje =
        'Hola, quiero renovar la suscripción mensual de Coral '
        'para $organizacion. ¿Me indican cómo realizar el pago de Bs 70?';
    final uri = Uri.parse(
      'https://wa.me/$_numeroWhatsApp?text=${Uri.encodeComponent(mensaje)}',
    );
    try {
      final abierto = await launchUrl(
        uri,
        mode: LaunchMode.externalApplication,
      );
      if (!abierto && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('No se pudo abrir WhatsApp.')),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('No se pudo abrir WhatsApp.')),
        );
      }
    }
  }

  Widget _tarjetaAvisosSuscripcion() {
    if (_avisosSuscripcion.isEmpty) return const SizedBox.shrink();
    return Column(
      children: _avisosSuscripcion.map((aviso) {
        final nombre = aviso['organizacion_nombre']?.toString() ?? 'tu iglesia';
        final dias = (aviso['dias_restantes'] as num?)?.toInt() ?? 0;
        final texto = dias <= 1
            ? 'La suscripción de $nombre vence en 1 día. Renueva para mantener Coral activa.'
            : 'La suscripción de $nombre vence en $dias días. Puedes coordinar la renovación desde ahora.';
        return Container(
          width: double.infinity,
          margin: const EdgeInsets.only(bottom: 14),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: const Color(0xFFFFF5E5),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: const Color(0xFFFFD28A)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Row(
                children: [
                  Icon(
                    Icons.notifications_active_outlined,
                    color: Color(0xFF9A5B00),
                  ),
                  SizedBox(width: 9),
                  Expanded(
                    child: Text(
                      'Suscripción próxima a vencer',
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        color: _texto,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 9),
              Text(texto, style: const TextStyle(color: _texto, height: 1.4)),
              const SizedBox(height: 10),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton.icon(
                  onPressed: () => _contactarParaRenovar(nombre),
                  icon: const Icon(Icons.chat_outlined),
                  label: const Text('Contactar para renovar'),
                ),
              ),
            ],
          ),
        );
      }).toList(),
    );
  }

  String _nombreAfinidad(String? codigo) {
    switch (codigo) {
      case 'ALB':
        return 'Dirección del coral';
      case 'EVA':
        return 'Evangelismo';
      case 'LOG':
        return 'Logística';
      case 'ENS':
        return 'Cultos familiares';
      case 'ADM':
        return 'Multimedia';
      default:
        return 'Sin afinidad';
    }
  }

  Widget _tarjetaAfinidades() {
    if (_misAfinidades.isEmpty) return const SizedBox.shrink();
    final principal = _misAfinidades.firstWhere(
      (fila) => fila['es_asignada'] == true,
      orElse: () => _misAfinidades.first,
    );
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(18),
      decoration: _decoracionTarjeta(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Tus afinidades de servicio',
            style: TextStyle(color: _texto, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 6),
          Text(
            'Área principal: ${principal['afinidad_nombre']?.toString() ?? _nombreAfinidad((principal['afinidad_asignada'] ?? principal['afinidad_codigo'])?.toString())}',
            style: const TextStyle(color: _azul, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 14),
          for (final afinidad in _misAfinidades) ...[
            Row(
              children: [
                Expanded(
                  child: Text(
                    afinidad['afinidad_nombre']?.toString() ??
                        _nombreAfinidad(
                          afinidad['afinidad_codigo']?.toString(),
                        ),
                    style: const TextStyle(color: _texto, fontSize: 12),
                  ),
                ),
                if (afinidad['es_asignada'] == true)
                  const Padding(
                    padding: EdgeInsets.only(right: 8),
                    child: Text(
                      'Asignada',
                      style: TextStyle(
                        color: _turquesa,
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                Text(
                  '${((afinidad['puntuacion'] as num?)?.toDouble() ?? 0).toStringAsFixed(0)}%',
                  style: const TextStyle(
                    color: _texto,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 5),
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: LinearProgressIndicator(
                value:
                    ((afinidad['puntuacion'] as num?)?.toDouble() ?? 0).clamp(
                      0.0,
                      100.0,
                    ) /
                    100,
                minHeight: 6,
                backgroundColor: const Color(0xFFE5EDF4),
                color: _turquesa,
              ),
            ),
            const SizedBox(height: 10),
          ],
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              onPressed: () => context.push('/mi-asignacion'),
              icon: const Icon(Icons.info_outline, size: 17),
              label: const Text('Ver por qué'),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _cargarTodasLasOrganizaciones() async {
    final respuesta = await _supabase.rpc(
      'coral_dueno_listar_organizaciones_v2',
    );
    final filas = List<Map<String, dynamic>>.from(respuesta as List);
    final organizaciones = filas.map((fila) {
      return {
        ...fila,
        'id': fila['organizacion_id'],
        'nombre': fila['organizacion_nombre'],
        'descripcion': fila['organizacion_descripcion'],
        'estado': fila['organizacion_estado'],
        'created_at': fila['creada_en'],
      };
    }).toList();
    final conteos = <String, int>{};
    for (final organizacion in organizaciones) {
      conteos[organizacion['id'].toString()] =
          (organizacion['miembros_activos'] as num?)?.toInt() ?? 0;
    }

    if (!mounted) return;

    setState(() {
      _organizaciones = organizaciones;
      _conteoMiembros = conteos;
    });
  }

  Future<void> _cargarOrganizacionesDelUsuario(String userId) async {
    final respuestaMembresias = await _supabase
        .from('organizacion_miembros')
        .select('id, organizacion_id, usuario_id, rol, estado')
        .eq('usuario_id', userId)
        .eq('estado', 'activo')
        .order('created_at');

    final registros = List<Map<String, dynamic>>.from(respuestaMembresias);
    final organizacionIds = registros
        .map((m) => m['organizacion_id']?.toString())
        .whereType<String>()
        .toSet()
        .toList();
    final organizacionesPorId = <String, Map<String, dynamic>>{};
    if (organizacionIds.isNotEmpty) {
      final respuestaOrganizaciones = await _supabase
          .from('organizaciones')
          .select('id, nombre, descripcion, estado, created_at')
          .inFilter('id', organizacionIds);
      for (final organizacion in List<Map<String, dynamic>>.from(
        respuestaOrganizaciones,
      )) {
        organizacionesPorId[organizacion['id'].toString()] = organizacion;
      }
    }

    final membresiaIds = registros.map((m) => m['id'].toString()).toList();
    final cargos = membresiaIds.isEmpty
        ? <Map<String, dynamic>>[]
        : List<Map<String, dynamic>>.from(
            await _supabase
                .from('organizacion_cargos_directiva')
                .select('organizacion_id, asignado_miembro_id, nombre, tareas')
                .inFilter('asignado_miembro_id', membresiaIds),
          );

    final organizaciones = registros
        .where(
          (m) =>
              organizacionesPorId.containsKey(m['organizacion_id'].toString()),
        )
        .map((m) {
          final org = Map<String, dynamic>.from(
            organizacionesPorId[m['organizacion_id'].toString()]!,
          );
          org['mi_rol'] = m['rol'];
          final coincidencias = cargos
              .where(
                (c) =>
                    c['asignado_miembro_id'] == m['id'] &&
                    c['organizacion_id'] == m['organizacion_id'],
              )
              .toList();
          final cargo = coincidencias.isEmpty ? null : coincidencias.first;
          if (cargo != null) {
            org['mi_cargo'] = cargo['nombre'];
            org['mi_cargo_tareas'] = cargo['tareas'];
          }
          return org;
        })
        .toList();

    if (!mounted) return;

    setState(() {
      _organizaciones = organizaciones;
      _conteoMiembros = {};
    });
  }

  String _mensajeError(Object error) {
    final mensaje = error.toString();

    if (mensaje.contains('permission denied') ||
        mensaje.contains('row-level security')) {
      return 'No tienes permisos para realizar esta operación. '
          'Revisa las políticas RLS de Supabase.';
    }

    if (mensaje.contains('schema cache') || mensaje.contains('relationship')) {
      return 'No se pudo consultar la relación entre las tablas. '
          'Revisa la estructura de Supabase.';
    }

    return mensaje.replaceFirst('Exception: ', '');
  }

  void _mostrarMensaje(String mensaje) {
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(mensaje),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    );
  }

  // =========================================================
  // ESTILOS VISUALES
  // =========================================================

  BoxDecoration _decoracionTarjeta({
    double radio = 20,
    Color color = Colors.white,
  }) {
    return BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(radio),
      border: Border.all(color: const Color(0xFFE5EDF4)),
      boxShadow: [
        BoxShadow(
          color: _azulOscuro.withValues(alpha: 0.045),
          blurRadius: 18,
          offset: const Offset(0, 6),
        ),
      ],
    );
  }

  Widget _encabezadoSeccion(String titulo, {Widget? accion}) {
    return Row(
      children: [
        Expanded(
          child: Text(
            titulo,
            style: const TextStyle(
              color: _texto,
              fontSize: 19,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
        if (accion != null) accion,
      ],
    );
  }

  // =========================================================
  // ACCESO A SUSCRIPCIONES
  // =========================================================

  void _abrirSuscripciones() {
    context.push('/suscripciones');
  }

  Widget _botonSuscripciones({
    required String titulo,
    required String descripcion,
    required IconData icono,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      decoration: _decoracionTarjeta(),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(20),
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: _abrirSuscripciones,
          child: Padding(
            padding: const EdgeInsets.all(17),
            child: Row(
              children: [
                Container(
                  width: 50,
                  height: 50,
                  decoration: BoxDecoration(
                    color: const Color(0xFFE8F2FC),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Icon(icono, color: _azul, size: 25),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        titulo,
                        style: const TextStyle(
                          color: _texto,
                          fontWeight: FontWeight.w800,
                          fontSize: 15,
                        ),
                      ),
                      const SizedBox(height: 5),
                      Text(
                        descripcion,
                        style: const TextStyle(
                          color: _textoSecundario,
                          fontSize: 12,
                          height: 1.4,
                        ),
                      ),
                    ],
                  ),
                ),
                const Icon(Icons.chevron_right_rounded, color: _azul, size: 26),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // =========================================================
  // ACCESO PARA SOLICITAR INGRESO A UNA ORGANIZACIÓN
  // =========================================================

  void _abrirSolicitarIngreso() {
    context.push('/solicitar-ingreso');
  }

  Widget _botonSolicitarIngreso() {
    return Container(
      margin: const EdgeInsets.only(bottom: 22),
      decoration: _decoracionTarjeta(),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(20),
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: _abrirSolicitarIngreso,
          child: Padding(
            padding: const EdgeInsets.all(17),
            child: Row(
              children: [
                Container(
                  width: 50,
                  height: 50,
                  decoration: BoxDecoration(
                    color: const Color(0xFFE2F8F4),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: const Icon(
                    Icons.group_add_outlined,
                    color: _turquesa,
                    size: 26,
                  ),
                ),
                const SizedBox(width: 14),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Unirme a una organización',
                        style: TextStyle(
                          color: _texto,
                          fontWeight: FontWeight.w800,
                          fontSize: 15,
                        ),
                      ),
                      SizedBox(height: 5),
                      Text(
                        'Introduce un código de invitación para solicitar ingreso.',
                        style: TextStyle(
                          color: _textoSecundario,
                          fontSize: 12,
                          height: 1.4,
                        ),
                      ),
                    ],
                  ),
                ),
                const Icon(
                  Icons.chevron_right_rounded,
                  color: _turquesa,
                  size: 26,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _editarOrganizacion(Map<String, dynamic> organizacion) async {
    final nombreController = TextEditingController(
      text: organizacion['nombre']?.toString() ?? '',
    );

    final descripcionController = TextEditingController(
      text: organizacion['descripcion']?.toString() ?? '',
    );

    final formulario = GlobalKey<FormState>();

    final confirmado = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Editar organización'),
        content: Form(
          key: formulario,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  controller: nombreController,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(
                    labelText: 'Nombre de la organización',
                    border: OutlineInputBorder(),
                    prefixIcon: Icon(Icons.church_outlined),
                  ),
                  validator: (value) {
                    if (value == null || value.trim().length < 3) {
                      return 'Escribe un nombre de al menos 3 caracteres.';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: descripcionController,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'Descripción',
                    border: OutlineInputBorder(),
                    alignLabelWithHint: true,
                  ),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () {
              if (formulario.currentState!.validate()) {
                Navigator.pop(dialogContext, true);
              }
            },
            child: const Text('Guardar cambios'),
          ),
        ],
      ),
    );

    final nombre = nombreController.text.trim();
    final descripcion = descripcionController.text.trim();

    nombreController.dispose();
    descripcionController.dispose();

    if (confirmado != true) return;

    await _ejecutarOperacion(() async {
      await _supabase.rpc(
        'coral_dueno_editar_organizacion',
        params: {
          'p_organizacion_id': organizacion['id'],
          'p_nombre': nombre,
          'p_descripcion': descripcion.isEmpty ? null : descripcion,
        },
      );

      await _cargarTodasLasOrganizaciones();
    }, 'Organización actualizada correctamente.');
  }

  Future<void> _cambiarEstado(Map<String, dynamic> organizacion) async {
    final estaActiva = organizacion['estado'] == 'activa';
    final nuevoEstado = estaActiva ? 'suspendida' : 'activa';
    final nombre = organizacion['nombre']?.toString() ?? 'esta organización';

    final confirmado = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(
          estaActiva ? 'Suspender organización' : 'Reactivar organización',
        ),
        content: Text(
          estaActiva
              ? '¿Deseas suspender "$nombre"? '
                    'La organización quedará marcada como suspendida.'
              : '¿Deseas reactivar "$nombre"?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: estaActiva ? Colors.red : Colors.green,
            ),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(estaActiva ? 'Suspender' : 'Reactivar'),
          ),
        ],
      ),
    );

    if (confirmado != true) return;

    await _ejecutarOperacion(() async {
      await _supabase.rpc(
        'coral_dueno_cambiar_estado_organizacion',
        params: {
          'p_organizacion_id': organizacion['id'],
          'p_estado': nuevoEstado,
        },
      );

      await _cargarTodasLasOrganizaciones();
    }, estaActiva ? 'Organización suspendida.' : 'Organización reactivada.');
  }

  Future<void> _confirmarPago(Map<String, dynamic> organizacion) async {
    final nombre = organizacion['nombre']?.toString() ?? 'esta iglesia';
    final confirmado = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Confirmar pago mensual'),
        content: Text(
          'Confirma que recibiste Bs 70 de "$nombre". '
          'La suscripción se renovará por un mes desde su vencimiento actual '
          'o desde hoy si ya venció.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Confirmar pago y renovar'),
          ),
        ],
      ),
    );
    if (confirmado != true) return;

    await _ejecutarOperacion(() async {
      final resultado = await _supabase.rpc(
        'coral_dueno_confirmar_pago_y_renovar',
        params: {'p_organizacion_id': organizacion['id']},
      );
      final datos = Map<String, dynamic>.from(resultado as Map);
      final vence = _formatearFecha(datos['periodo_hasta']);
      await _cargarTodasLasOrganizaciones();
      _mostrarMensaje('Pago de Bs 70 registrado. Vence el $vence.');
    }, '');
  }

  Future<void> _ejecutarOperacion(
    Future<void> Function() operacion,
    String mensajeExito,
  ) async {
    if (_operando) return;

    setState(() => _operando = true);

    try {
      await operacion();

      if (!mounted) return;
      if (mensajeExito.isNotEmpty) _mostrarMensaje(mensajeExito);
    } catch (e) {
      if (!mounted) return;

      _mostrarMensaje(
        'No se pudo completar la operación: '
        '${_mensajeError(e)}',
      );
    } finally {
      if (mounted) {
        setState(() => _operando = false);
      }
    }
  }

  Future<void> _mostrarDetalle(Map<String, dynamic> organizacion) async {
    final id = organizacion['id'].toString();
    final miembros = _conteoMiembros[id] ?? 0;

    await showDialog<void>(
      context: context,
      builder: (dialogContext) {
        final activa = organizacion['estado'] == 'activa';

        return AlertDialog(
          title: Text(organizacion['nombre']?.toString() ?? 'Organización'),
          content: SizedBox(
            width: 420,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _filaDetalle(
                  'Estado',
                  activa ? 'Activa' : 'Suspendida',
                  color: activa ? Colors.green : Colors.red,
                ),
                const SizedBox(height: 12),
                _filaDetalle('Miembros activos', '$miembros'),
                const SizedBox(height: 12),
                _filaDetalle(
                  'Líder propietario',
                  organizacion['lider_nombre']?.toString() ?? 'Sin perfil',
                ),
                if ((organizacion['lider_email']?.toString() ?? '').isNotEmpty)
                  _filaDetalle(
                    'Correo',
                    organizacion['lider_email'].toString(),
                  ),
                if ((organizacion['lider_celular']?.toString() ?? '')
                    .isNotEmpty)
                  _filaDetalle(
                    'Celular',
                    organizacion['lider_celular'].toString(),
                  ),
                const SizedBox(height: 12),
                _filaDetalle(
                  'Suscripción',
                  organizacion['suscripcion_estado']?.toString() ??
                      'Sin suscripción',
                ),
                _filaDetalle(
                  'Plan',
                  organizacion['plan']?.toString() ?? 'Sin plan',
                ),
                _filaDetalle(
                  organizacion['suscripcion_estado'] == 'prueba'
                      ? 'Prueba hasta'
                      : 'Vence',
                  _formatearFecha(
                    organizacion['suscripcion_estado'] == 'prueba'
                        ? organizacion['prueba_hasta']
                        : organizacion['periodo_hasta'],
                  ),
                ),
                _filaDetalle(
                  'Pagos este mes',
                  '${organizacion['pagos_mes'] ?? 0} · Bs ${((organizacion['ingresos_mes'] as num?)?.toDouble() ?? 0).toStringAsFixed(2)}',
                ),
                _filaDetalle(
                  'Último pago confirmado',
                  _formatearFecha(organizacion['ultimo_pago_en']),
                ),
                const SizedBox(height: 12),
                const Text(
                  'Descripción',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 5),
                Text(
                  (organizacion['descripcion']?.toString().isNotEmpty ?? false)
                      ? organizacion['descripcion'].toString()
                      : 'Sin descripción.',
                ),
                const SizedBox(height: 12),
                const Text(
                  'Fecha de registro',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 5),
                Text(_formatearFecha(organizacion['created_at'])),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Cerrar'),
            ),
            if (_esDuenoGlobal)
              FilledButton.icon(
                onPressed: () {
                  Navigator.pop(dialogContext);
                  _editarOrganizacion(organizacion);
                },
                icon: const Icon(Icons.edit_outlined),
                label: const Text('Editar'),
              ),
          ],
        );
      },
    );
  }

  Widget _filaDetalle(String titulo, String valor, {Color? color}) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(titulo),
        Text(
          valor,
          style: TextStyle(fontWeight: FontWeight.bold, color: color),
        ),
      ],
    );
  }

  String _formatearFecha(dynamic valor) {
    if (valor == null) return 'No disponible';

    final fecha = DateTime.tryParse(valor.toString());
    if (fecha == null) return 'No disponible';

    final local = fecha.toLocal();

    return '${local.day.toString().padLeft(2, '0')}/'
        '${local.month.toString().padLeft(2, '0')}/'
        '${local.year}';
  }

  Future<void> _cerrarSesion() async {
    try {
      await _supabase.auth.signOut();

      if (!mounted) return;
      context.go('/login');
    } on AuthException catch (e) {
      _mostrarMensaje('No se pudo cerrar la sesión: ${e.message}');
    } catch (e) {
      _mostrarMensaje('Error al cerrar sesión: $e');
    }
  }

  Widget _construirIndicador(
    String titulo,
    int valor,
    IconData icono,
    Color color,
  ) {
    return Expanded(
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 5),
        padding: const EdgeInsets.symmetric(vertical: 19, horizontal: 10),
        decoration: _decoracionTarjeta(),
        child: Column(
          children: [
            Container(
              width: 43,
              height: 43,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Icon(icono, color: color, size: 23),
            ),
            const SizedBox(height: 12),
            Text(
              '$valor',
              style: const TextStyle(
                color: _texto,
                fontSize: 25,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 5),
            Text(
              titulo,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: _textoSecundario,
                fontSize: 11,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _construirOrganizacion(Map<String, dynamic> organizacion) {
    final id = organizacion['id'].toString();
    final nombre = organizacion['nombre']?.toString() ?? 'Sin nombre';
    final descripcion = organizacion['descripcion']?.toString() ?? '';
    final estado = organizacion['estado']?.toString() ?? 'activa';
    final activa = estado == 'activa';
    final miembros = _conteoMiembros[id] ?? 0;
    final suscripcionEstado = organizacion['suscripcion_estado']?.toString();
    final fechaSuscripcion = suscripcionEstado == 'prueba'
        ? organizacion['prueba_hasta']
        : organizacion['periodo_hasta'];

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: _decoracionTarjeta(),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 15, vertical: 9),
        leading: Container(
          width: 46,
          height: 46,
          decoration: BoxDecoration(
            color: activa ? const Color(0xFFE8F2FC) : const Color(0xFFFFEAEA),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Icon(
            Icons.church_outlined,
            color: activa ? _azul : Colors.red,
          ),
        ),
        title: Text(
          nombre,
          style: const TextStyle(color: _texto, fontWeight: FontWeight.w800),
        ),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (descripcion.isNotEmpty) Text(descripcion),
              Text(
                'Líder: ${organizacion['lider_nombre'] ?? 'Sin perfil'}',
                style: const TextStyle(color: _textoSecundario),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 12,
                runSpacing: 5,
                children: [
                  Text(
                    activa ? 'Activa' : 'Suspendida',
                    style: TextStyle(
                      color: activa ? Colors.green : Colors.red,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Text(
                    '$miembros miembros activos',
                    style: const TextStyle(
                      color: _textoSecundario,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  Text(
                    'Suscripción: ${suscripcionEstado ?? 'sin suscripción'}',
                    style: const TextStyle(
                      color: _textoSecundario,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  Text(
                    suscripcionEstado == 'prueba'
                        ? 'Prueba hasta ${_formatearFecha(fechaSuscripcion)}'
                        : 'Vence ${_formatearFecha(fechaSuscripcion)}',
                    style: const TextStyle(
                      color: _textoSecundario,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  Text(
                    'Pagos este mes: ${organizacion['pagos_mes'] ?? 0}',
                    style: const TextStyle(
                      color: _textoSecundario,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  Text(
                    'Último pago: ${_formatearFecha(organizacion['ultimo_pago_en'])}',
                    style: const TextStyle(
                      color: _textoSecundario,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        trailing: PopupMenuButton<String>(
          tooltip: 'Acciones',
          enabled: _esDuenoGlobal && !_operando,
          onSelected: (accion) {
            if (accion == 'detalle') {
              _mostrarDetalle(organizacion);
            } else if (accion == 'editar') {
              _editarOrganizacion(organizacion);
            } else if (accion == 'estado') {
              _cambiarEstado(organizacion);
            } else if (accion == 'pago') {
              _confirmarPago(organizacion);
            }
          },
          itemBuilder: (context) => [
            const PopupMenuItem(
              value: 'detalle',
              child: ListTile(
                leading: Icon(Icons.visibility_outlined),
                title: Text('Ver detalles'),
                contentPadding: EdgeInsets.zero,
              ),
            ),
            const PopupMenuItem(
              value: 'editar',
              child: ListTile(
                leading: Icon(Icons.edit_outlined),
                title: Text('Editar'),
                contentPadding: EdgeInsets.zero,
              ),
            ),
            const PopupMenuItem(
              value: 'pago',
              child: ListTile(
                leading: Icon(Icons.payments_outlined),
                title: Text('Confirmar pago y renovar'),
                contentPadding: EdgeInsets.zero,
              ),
            ),
            PopupMenuItem(
              value: 'estado',
              child: ListTile(
                leading: Icon(
                  activa ? Icons.pause_circle_outline : Icons.play_circle,
                  color: activa ? Colors.red : Colors.green,
                ),
                title: Text(
                  activa ? 'Suspender' : 'Reactivar',
                  style: TextStyle(color: activa ? Colors.red : Colors.green),
                ),
                contentPadding: EdgeInsets.zero,
              ),
            ),
          ],
        ),
        onTap: () => _mostrarDetalle(organizacion),
      ),
    );
  }

  Widget _construirPanelGlobal(String email) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(22),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [_azulOscuro, _azul, _turquesa],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(24),
            boxShadow: [
              BoxShadow(
                color: _azul.withValues(alpha: 0.20),
                blurRadius: 20,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(
                Icons.admin_panel_settings_outlined,
                color: Colors.white,
                size: 38,
              ),
              const SizedBox(height: 15),
              const Text(
                'Administración de Coral',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 24,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 7),
              Text(
                'Panel global de administración de la plataforma.',
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.88),
                  height: 1.4,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        Container(
          padding: const EdgeInsets.all(17),
          decoration: _decoracionTarjeta(),
          child: Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: const Color(0xFFE2F8F4),
                  borderRadius: BorderRadius.circular(15),
                ),
                child: const Icon(
                  Icons.verified_user_outlined,
                  color: _turquesa,
                ),
              ),
              const SizedBox(width: 13),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Dueño global de Coral',
                      style: TextStyle(
                        color: _texto,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 5),
                    SelectableText(
                      email,
                      style: const TextStyle(
                        color: _textoSecundario,
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Card(
          child: ListTile(
            leading: const Icon(Icons.quiz_outlined, color: _azul),
            title: const Text('Preguntas del cuestionario'),
            subtitle: const Text('Revisar y editar preguntas y opciones.'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => context.push('/admin/cuestionario'),
          ),
        ),
        Card(
          child: ListTile(
            leading: const Icon(Icons.receipt_long_outlined, color: _turquesa),
            title: Text(
              _solicitudesPendientes == 0
                  ? 'Solicitudes de suscripción'
                  : 'Solicitudes de suscripción · $_solicitudesPendientes pendientes',
            ),
            subtitle: Text(
              _errorSolicitudesGlobales == null
                  ? 'Revisar las solicitudes y confirmar cada pago recibido.'
                  : 'No se pudieron cargar las solicitudes. Actualiza para reintentar.',
            ),
            trailing: _solicitudesPendientes > 0
                ? Badge(
                    label: Text('$_solicitudesPendientes'),
                    child: const Icon(Icons.chevron_right),
                  )
                : const Icon(Icons.chevron_right),
            onTap: _abrirSolicitudesGlobales,
          ),
        ),
        if (_solicitudesPendientes > 0)
          Container(
            width: double.infinity,
            margin: const EdgeInsets.only(top: 2, bottom: 10),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFFFFF4DB),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFFF0D18C)),
            ),
            child: Text(
              'Tienes $_solicitudesPendientes solicitud(es) por revisar. '
              'Verifica primero que el pago haya sido recibido antes de aprobar.',
              style: const TextStyle(color: Color(0xFF72520B), fontSize: 12),
            ),
          ),
        const SizedBox(height: 4),
        Row(
          children: [
            _construirIndicador(
              'Organizaciones registradas',
              _totalOrganizaciones,
              Icons.apartment,
              _azul,
            ),
            _construirIndicador(
              'Organizaciones activas',
              _organizacionesActivas,
              Icons.check_circle_outline,
              _turquesa,
            ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            _construirIndicador(
              'Suscripciones activas',
              _suscripcionesActivas,
              Icons.verified_outlined,
              _turquesa,
            ),
            _construirIndicador(
              'Suscripciones vencidas',
              _suscripcionesVencidas,
              Icons.warning_amber_outlined,
              Colors.red,
            ),
            _construirIndicador(
              'Pagos confirmados este mes',
              _pagosEsteMes,
              Icons.payments_outlined,
              _azul,
            ),
          ],
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(6, 4, 6, 0),
          child: Text(
            'Ingresos registrados este mes: Bs ${_ingresosEsteMes.toStringAsFixed(2)}',
            style: const TextStyle(
              color: _textoSecundario,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        const SizedBox(height: 27),
        _encabezadoSeccion(
          'Todas las organizaciones',
          accion: IconButton(
            tooltip: 'Actualizar',
            onPressed: _cargando || _operando ? null : _cargarDatos,
            icon: const Icon(Icons.refresh, color: _azul),
          ),
        ),
        const SizedBox(height: 12),
        if (_organizaciones.isEmpty)
          Container(
            padding: const EdgeInsets.all(28),
            decoration: _decoracionTarjeta(),
            child: const Column(
              children: [
                Icon(Icons.apartment_outlined, size: 48, color: _azul),
                SizedBox(height: 12),
                Text(
                  'Todavía no hay organizaciones registradas.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: _texto, fontWeight: FontWeight.w700),
                ),
                SizedBox(height: 6),
                Text(
                  'Cuando una iglesia complete su registro, '
                  'aparecerá en esta sección.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: _textoSecundario, height: 1.4),
                ),
              ],
            ),
          )
        else
          ..._organizaciones.map(_construirOrganizacion),
      ],
    );
  }

  Widget _construirPanelUsuario(String email) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(22, 26, 22, 25),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [_azulOscuro, _azul, _turquesa],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(25),
            boxShadow: [
              BoxShadow(
                color: _azul.withValues(alpha: 0.20),
                blurRadius: 22,
                offset: const Offset(0, 9),
              ),
            ],
          ),
          child: Column(
            children: [
              Container(
                width: 76,
                height: 76,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.16),
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.35),
                    width: 1.5,
                  ),
                ),
                child: const Icon(
                  Icons.church_outlined,
                  size: 40,
                  color: Colors.white,
                ),
              ),
              const SizedBox(height: 17),
              const Text(
                'Bienvenido',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 25,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 9),
              Text(
                'Tu espacio para administrar y acompañar '
                'la comunidad de tu iglesia.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.90),
                  fontSize: 13,
                  height: 1.5,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        Container(
          padding: const EdgeInsets.all(17),
          decoration: _decoracionTarjeta(),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: const Color(0xFFE8F2FC),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Icon(Icons.person_outline_rounded, color: _azul),
              ),
              const SizedBox(width: 13),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Sesión actual',
                      style: TextStyle(
                        color: _texto,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 5),
                    SelectableText(
                      email,
                      style: const TextStyle(
                        color: _textoSecundario,
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.check_circle, color: _turquesa, size: 21),
            ],
          ),
        ),
        const SizedBox(height: 23),
        _tarjetaAvisosSuscripcion(),
        Card(
          child: ListTile(
            leading: const Icon(Icons.account_circle_outlined, color: _azul),
            title: const Text('Mi información'),
            subtitle: const Text('Editar tus datos y foto de perfil.'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => context.push('/perfil-miembro'),
          ),
        ),
        Card(
          child: ListTile(
            leading: const Icon(
              Icons.volunteer_activism_outlined,
              color: _azul,
            ),
            title: const Text('Mi área de servicio'),
            subtitle: const Text(
              'Ver tu afinidad y la asignación de tu líder.',
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => context.push('/mi-asignacion'),
          ),
        ),
        _tarjetaAfinidades(),
        _botonSuscripciones(
          titulo: 'Mis suscripciones',
          descripcion:
              'Enviar una solicitud y consultar el estado de tus solicitudes.',
          icono: Icons.receipt_long_outlined,
        ),
        _botonSolicitarIngreso(),
        _encabezadoSeccion('Mis organizaciones'),
        const SizedBox(height: 13),
        if (_organizaciones.isEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(25),
            decoration: _decoracionTarjeta(),
            child: const Column(
              children: [
                Icon(Icons.groups_outlined, size: 42, color: _turquesa),
                SizedBox(height: 12),
                Text(
                  'Todavía no perteneces a una organización.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: _textoSecundario,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          )
        else
          ..._organizaciones.map((organizacion) {
            final id = organizacion['id']?.toString();
            final nombre = organizacion['nombre']?.toString() ?? 'Sin nombre';
            final descripcion = organizacion['descripcion']?.toString() ?? '';
            final rol = organizacion['mi_rol']?.toString() ?? 'miembro';
            final estado = organizacion['estado']?.toString() ?? 'activa';
            final activa = estado == 'activa';
            final cargo = organizacion['mi_cargo']?.toString();
            final tareasCargo =
                organizacion['mi_cargo_tareas']?.toString() ?? '';

            return Container(
              margin: const EdgeInsets.only(bottom: 12),
              decoration: _decoracionTarjeta(),
              child: Material(
                color: Colors.transparent,
                borderRadius: BorderRadius.circular(20),
                child: InkWell(
                  borderRadius: BorderRadius.circular(20),
                  onTap: id == null
                      ? null
                      : () {
                          context.push('/organizacion/$id');
                        },
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Row(
                      children: [
                        Container(
                          width: 49,
                          height: 49,
                          decoration: BoxDecoration(
                            color: const Color(0xFFE2F8F4),
                            borderRadius: BorderRadius.circular(15),
                          ),
                          child: const Icon(
                            Icons.church_outlined,
                            color: _turquesa,
                            size: 25,
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                nombre,
                                style: const TextStyle(
                                  color: _texto,
                                  fontWeight: FontWeight.w800,
                                  fontSize: 15,
                                ),
                              ),
                              if (descripcion.isNotEmpty) ...[
                                const SizedBox(height: 4),
                                Text(
                                  descripcion,
                                  style: const TextStyle(
                                    color: _textoSecundario,
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                              const SizedBox(height: 7),
                              Wrap(
                                spacing: 7,
                                runSpacing: 5,
                                children: [
                                  _etiqueta('Rol: ${_nombreRol(rol)}', _azul),
                                  _etiqueta(
                                    activa ? 'Activa' : 'Suspendida',
                                    activa ? _turquesa : Colors.red,
                                  ),
                                ],
                              ),
                              if (cargo != null) ...[
                                const SizedBox(height: 8),
                                Text(
                                  'Tu cargo: $cargo',
                                  style: const TextStyle(
                                    color: _azulOscuro,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                if (tareasCargo.isNotEmpty) ...[
                                  const SizedBox(height: 3),
                                  Text(
                                    tareasCargo,
                                    style: const TextStyle(
                                      color: _textoSecundario,
                                      fontSize: 12,
                                      height: 1.35,
                                    ),
                                  ),
                                ],
                              ],
                            ],
                          ),
                        ),
                        const Icon(
                          Icons.chevron_right_rounded,
                          color: _azul,
                          size: 25,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          }),
      ],
    );
  }

  Widget _etiqueta(String texto, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        texto,
        style: TextStyle(
          color: color,
          fontSize: 10,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }

  String _nombreRol(String rol) {
    switch (rol) {
      case 'propietario':
        return 'Propietario';
      case 'administrador':
        return 'Administrador';
      case 'lider':
        return 'Líder';
      default:
        return 'Miembro';
    }
  }

  @override
  Widget build(BuildContext context) {
    final email = _supabase.auth.currentUser?.email ?? 'Usuario autenticado';

    return Scaffold(
      backgroundColor: _fondo,
      appBar: AppBar(
        backgroundColor: _fondo,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        titleSpacing: 22,
        title: const Row(
          children: [
            Icon(Icons.water_drop_rounded, color: _turquesa, size: 25),
            SizedBox(width: 8),
            Text(
              'Inicio',
              style: TextStyle(
                color: _azulOscuro,
                fontWeight: FontWeight.w900,
                fontSize: 22,
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: _notificacionesSinLeer == 0
                ? 'Notificaciones'
                : '$_notificacionesSinLeer notificaciones sin leer',
            onPressed: () async {
              await context.push('/notificaciones');
              if (mounted) await _cargarDatos();
            },
            icon: Badge(
              isLabelVisible: _notificacionesSinLeer > 0,
              label: Text('$_notificacionesSinLeer'),
              child: const Icon(Icons.notifications_outlined, color: _azul),
            ),
          ),
          IconButton(
            tooltip: 'Actualizar',
            onPressed: _cargando || _operando ? null : _cargarDatos,
            icon: const Icon(Icons.refresh_rounded, color: _azul),
          ),
          IconButton(
            tooltip: 'Cerrar sesión',
            onPressed: _cerrarSesion,
            icon: const Icon(Icons.logout_rounded, color: _azul),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 850),
            child: RefreshIndicator(
              color: _azul,
              onRefresh: _cargarDatos,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
                children: [
                  if (_cargando)
                    const Padding(
                      padding: EdgeInsets.all(40),
                      child: Center(child: CircularProgressIndicator()),
                    )
                  else if (_error != null)
                    Container(
                      padding: const EdgeInsets.all(22),
                      decoration: _decoracionTarjeta(),
                      child: Column(
                        children: [
                          const Icon(
                            Icons.error_outline,
                            size: 42,
                            color: Colors.red,
                          ),
                          const SizedBox(height: 12),
                          Text(
                            _error!,
                            textAlign: TextAlign.center,
                            style: const TextStyle(color: _texto),
                          ),
                          const SizedBox(height: 15),
                          FilledButton.icon(
                            style: FilledButton.styleFrom(
                              backgroundColor: _azul,
                            ),
                            onPressed: _cargarDatos,
                            icon: const Icon(Icons.refresh),
                            label: const Text('Reintentar'),
                          ),
                        ],
                      ),
                    )
                  else if (_esDuenoGlobal)
                    _construirPanelGlobal(email)
                  else
                    _construirPanelUsuario(email),
                  if (_operando) ...[
                    const SizedBox(height: 16),
                    const LinearProgressIndicator(
                      color: _turquesa,
                      backgroundColor: Color(0xFFDDEBF4),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'Procesando cambios...',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: _textoSecundario, fontSize: 12),
                    ),
                  ],
                  const SizedBox(height: 25),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: _azul,
                      side: const BorderSide(color: Color(0xFFB8D1E5)),
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(15),
                      ),
                    ),
                    onPressed: _cerrarSesion,
                    icon: const Icon(Icons.logout_rounded, size: 19),
                    label: const Text(
                      'Cerrar sesión',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
