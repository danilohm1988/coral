import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class LogisticaScreen extends StatefulWidget {
  const LogisticaScreen({
    super.key,
    required this.organizacionId,
    required this.cargoId,
  });

  final String organizacionId;
  final String cargoId;

  @override
  State<LogisticaScreen> createState() => _LogisticaScreenState();
}

class _LogisticaScreenState extends State<LogisticaScreen> {
  final _db = Supabase.instance.client;
  bool _cargando = true;
  bool _guardando = false;
  String _filtroSolicitudes = 'pendiente';
  String? _error;
  String? _miembroId;
  List<Map<String, dynamic>> _eventos = [];
  List<Map<String, dynamic>> _comisiones = [];
  List<Map<String, dynamic>> _solicitudes = [];
  List<Map<String, dynamic>> _miembros = [];
  Map<String, String> _nombres = {};

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  String _normalizar(String? value) => (value ?? '')
      .toLowerCase()
      .trim()
      .replaceAll('á', 'a')
      .replaceAll('é', 'e')
      .replaceAll('í', 'i')
      .replaceAll('ó', 'o')
      .replaceAll('ú', 'u');

  Future<void> _cargar() async {
    try {
      final uid = _db.auth.currentUser?.id;
      if (uid == null) {
        throw Exception('Inicia sesión para continuar.');
      }
      final inicio = await Future.wait<dynamic>(<Future<dynamic>>[
        _db
            .from('organizacion_miembros')
            .select('id, usuario_id')
            .eq('organizacion_id', widget.organizacionId)
            .eq('usuario_id', uid)
            .eq('estado', 'activo')
            .maybeSingle(),
        _db
            .from('organizacion_cargos_directiva')
            .select('id, nombre, asignado_miembro_id')
            .eq('id', widget.cargoId)
            .eq('organizacion_id', widget.organizacionId)
            .maybeSingle(),
        _db
            .from('cultos_familiares_eventos')
            .select(
              'id, titulo, empieza_en, anfitrion_miembro_id, lugar, lineas_micro, estado, calendario_id',
            )
            .eq('organizacion_id', widget.organizacionId)
            .order('empieza_en'),
        _db
            .from('cultos_familiares_comisiones')
            .select(
              'id, evento_id, codigo, asignados_miembro_ids, detalle, estado, logistica_transporte, logistica_materiales, logistica_iluminacion, logistica_observaciones',
            )
            .eq('organizacion_id', widget.organizacionId)
            .eq('codigo', 'LOG'),
        _db
            .from('organizacion_miembros')
            .select('id, usuario_id')
            .eq('organizacion_id', widget.organizacionId)
            .eq('estado', 'activo'),
        _db
            .from('organizacion_logistica_solicitudes')
            .select('id, actividad_nombre, solicitante_miembro_id, cargo_solicitante_nombre, servicios, articulo_traslado, lugar_origen, lugar_destino, fecha_servicio, entregar_a, detalle, estado, respuesta_logistica, creada_en')
            .eq('organizacion_id', widget.organizacionId)
            .order('creada_en', ascending: false),
      ]);
      final membership = inicio[0] as Map<String, dynamic>?;
      final cargo = inicio[1] as Map<String, dynamic>?;
      if (membership == null) {
        throw Exception('No tienes una membresía activa en esta organización.');
      }
      if (cargo == null ||
          _normalizar(cargo['nombre']?.toString()) !=
              'encargado de logistica') {
        throw Exception('No se encontró el cargo de Logística.');
      }
      final miembroId = membership['id'].toString();
      if (cargo['asignado_miembro_id']?.toString() != miembroId) {
        throw Exception(
          'El módulo está disponible para la persona titular de Logística.',
        );
      }
      final miembros = List<Map<String, dynamic>>.from(inicio[4] as List);
      final solicitudes = List<Map<String, dynamic>>.from(inicio[5] as List);
      final usuarios = miembros
          .map((row) => row['usuario_id'].toString())
          .toSet()
          .toList();
      final nombrePorUsuario = <String, String>{};
      if (usuarios.isNotEmpty) {
        try {
          final perfiles = await _db
              .from('perfiles_miembros')
              .select('usuario_id, nombre_completo')
              .inFilter('usuario_id', usuarios);
          for (final perfil in perfiles) {
            final nombre = perfil['nombre_completo']?.toString().trim();
            if (nombre?.isNotEmpty == true) {
              nombrePorUsuario[perfil['usuario_id'].toString()] = nombre!;
            }
          }
        } catch (_) {
          // Los perfiles no visibles conservan un identificador entendible.
        }
      }
      final nombres = <String, String>{};
      for (final miembro in miembros) {
        final id = miembro['id'].toString();
        final uidMiembro = miembro['usuario_id'].toString();
        nombres[id] =
            nombrePorUsuario[uidMiembro] ??
            'Miembro ${id.substring(0, id.length > 8 ? 8 : id.length)}';
      }
      if (!mounted) return;
      setState(() {
        _miembroId = miembroId;
        _eventos = List<Map<String, dynamic>>.from(inicio[2] as List);
        _comisiones = List<Map<String, dynamic>>.from(inicio[3] as List);
        _miembros = miembros;
        _solicitudes = solicitudes;
        _nombres = nombres;
        _cargando = false;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString().replaceFirst('Exception: ', '');
        _cargando = false;
      });
    }
  }

  String _fecha(Object? value) {
    final date = DateTime.tryParse(value?.toString() ?? '')?.toLocal();
    if (date == null) return 'Fecha pendiente';
    return '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year} · ${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}';
  }

  Map<String, dynamic>? _comisionDe(Map<String, dynamic> evento) {
    for (final comision in _comisiones) {
      if (comision['evento_id'].toString() == evento['id'].toString()) {
        return comision;
      }
    }
    return null;
  }

  List<String> _asignados(Map<String, dynamic> comision) =>
      (comision['asignados_miembro_ids'] as List? ?? const [])
          .map((id) => id.toString())
          .toList();

  String _serviciosTexto(Object? value) {
    final servicios = (value as List? ?? const []).map((item) => item.toString());
    return servicios.map((servicio) => switch (servicio) {
      'transporte' => 'Transporte',
      'materiales' => 'Sillas, mesas y materiales',
      'iluminacion' => 'Iluminación y montaje',
      _ => servicio,
    }).join(', ');
  }

  List<Map<String, dynamic>> get _solicitudesVisibles =>
      _solicitudes.where((solicitud) {
        final estado = solicitud['estado']?.toString() ?? 'pendiente';
        return switch (_filtroSolicitudes) {
          'pendiente' => estado == 'pendiente',
          'aceptada' => estado == 'aceptada',
          'completada' => estado == 'completada',
          'cerrada' => estado == 'no_disponible' || estado == 'cancelada',
          _ => true,
        };
      }).toList();

  int _cantidadSolicitudes(String filtro) => _solicitudes.where((solicitud) {
        final estado = solicitud['estado']?.toString() ?? 'pendiente';
        return switch (filtro) {
          'pendiente' => estado == 'pendiente',
          'aceptada' => estado == 'aceptada',
          'completada' => estado == 'completada',
          'cerrada' => estado == 'no_disponible' || estado == 'cancelada',
          _ => false,
        };
      }).length;

  String _nombreFiltroSolicitud(String filtro) => switch (filtro) {
        'pendiente' => 'Recibidas',
        'aceptada' => 'En atención',
        'completada' => 'Completadas',
        'cerrada' => 'No disponibles',
        _ => filtro,
      };

  Future<void> _responderSolicitud(Map<String, dynamic> solicitud) async {
    if (_guardando) return;
    final respuesta = TextEditingController(
      text: solicitud['respuesta_logistica']?.toString() ?? '',
    );
    var estado = 'aceptada';
    final resultado = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, refrescar) => AlertDialog(
          title: const Text('Responder solicitud de Logística'),
          content: SizedBox(
            width: 520,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Solicita: ${solicitud['cargo_solicitante_nombre']}'),
                  Text('Servicios: ${_serviciosTexto(solicitud['servicios'])}'),
                  if (solicitud['detalle']?.toString().trim().isNotEmpty == true)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(solicitud['detalle'].toString()),
                    ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    initialValue: estado,
                    decoration: const InputDecoration(labelText: 'Respuesta'),
                    items: const [
                      DropdownMenuItem(value: 'aceptada', child: Text('Aceptada')),
                      DropdownMenuItem(value: 'no_disponible', child: Text('No disponible')),
                      DropdownMenuItem(value: 'completada', child: Text('Completada')),
                    ],
                    onChanged: (value) {
                      if (value != null) refrescar(() => estado = value);
                    },
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: respuesta,
                    minLines: 2,
                    maxLines: 5,
                    maxLength: 2000,
                    decoration: const InputDecoration(
                      labelText: 'Respuesta o plan logístico',
                      hintText: 'Indica responsables, horarios, vehículos o materiales disponibles.',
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
            FilledButton.icon(
              onPressed: () => Navigator.pop(dialogContext, true),
              icon: const Icon(Icons.save_outlined),
              label: const Text('Guardar respuesta'),
            ),
          ],
        ),
      ),
    );
    if (resultado != true || !mounted) {
      respuesta.dispose();
      return;
    }
    setState(() => _guardando = true);
    try {
      await _db.rpc(
        'coral_logistica_responder_solicitud',
        params: {
          'p_solicitud_id': solicitud['id'],
          'p_estado': estado,
          'p_respuesta': respuesta.text.trim(),
        },
      );
      await _cargar();
      _mensaje('Respuesta enviada a la cartera solicitante.');
    } catch (error) {
      _mensaje('No se pudo guardar la respuesta: $error');
    } finally {
      respuesta.dispose();
      if (mounted) setState(() => _guardando = false);
    }
  }

  Future<void> _editarPlan(
    Map<String, dynamic> evento,
    Map<String, dynamic> comision,
  ) async {
    if (_guardando) return;
    final transporte = TextEditingController(
      text: comision['logistica_transporte']?.toString() ?? '',
    );
    final materiales = TextEditingController(
      text: comision['logistica_materiales']?.toString() ?? '',
    );
    final iluminacion = TextEditingController(
      text: comision['logistica_iluminacion']?.toString() ?? '',
    );
    final observaciones = TextEditingController(
      text: comision['logistica_observaciones']?.toString() ?? '',
    );
    final asignados = _asignados(comision).toSet();
    final guardar = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, refrescar) => AlertDialog(
          insetPadding: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 20,
          ),
          title: Text('Plan logístico · ${evento['titulo']}'),
          content: SizedBox(
            width: 560,
            height: 560,
            child: SingleChildScrollView(
              child: Column(
                children: [
                  TextField(
                    controller: transporte,
                    minLines: 2,
                    maxLines: 4,
                    maxLength: 2000,
                    decoration: const InputDecoration(
                      labelText: 'Transporte de personas y materiales',
                      hintText:
                          'Vehículos, responsables, horarios o punto de encuentro.',
                      alignLabelWithHint: true,
                    ),
                  ),
                  TextField(
                    controller: materiales,
                    minLines: 2,
                    maxLines: 4,
                    maxLength: 2000,
                    decoration: const InputDecoration(
                      labelText: 'Sillas, mesas y materiales',
                      hintText: 'Qué se llevará, quién lo trae y qué falta.',
                      alignLabelWithHint: true,
                    ),
                  ),
                  TextField(
                    controller: iluminacion,
                    minLines: 2,
                    maxLines: 4,
                    maxLength: 2000,
                    decoration: const InputDecoration(
                      labelText: 'Iluminación y montaje',
                      hintText:
                          'Luces, extensiones, tarima o instalación necesaria.',
                      alignLabelWithHint: true,
                    ),
                  ),
                  TextField(
                    controller: observaciones,
                    minLines: 2,
                    maxLines: 4,
                    maxLength: 2000,
                    decoration: const InputDecoration(
                      labelText: 'Otras observaciones',
                      alignLabelWithHint: true,
                    ),
                  ),
                  const Divider(),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      'Colaboradores para esta actividad',
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                  ),
                  ..._miembros.map((miembro) {
                    final id = miembro['id'].toString();
                    return CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      value: asignados.contains(id),
                      title: Text(_nombres[id] ?? 'Miembro activo'),
                      onChanged: (value) => refrescar(() {
                        if (value == true) {
                          asignados.add(id);
                        } else {
                          asignados.remove(id);
                        }
                      }),
                    );
                  }),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancelar'),
            ),
            FilledButton.icon(
              onPressed: () => Navigator.pop(dialogContext, true),
              icon: const Icon(Icons.save_outlined),
              label: const Text('Guardar plan'),
            ),
          ],
        ),
      ),
    );
    if (guardar != true || !mounted) {
      transporte.dispose();
      materiales.dispose();
      iluminacion.dispose();
      observaciones.dispose();
      return;
    }
    setState(() => _guardando = true);
    try {
      await _db
          .from('cultos_familiares_comisiones')
          .update({
            'logistica_transporte': transporte.text.trim(),
            'logistica_materiales': materiales.text.trim(),
            'logistica_iluminacion': iluminacion.text.trim(),
            'logistica_observaciones': observaciones.text.trim(),
            'asignados_miembro_ids': asignados.toList(),
            'estado': 'respondida',
            'actualizada_por': _db.auth.currentUser?.id,
            'actualizada_en': DateTime.now().toUtc().toIso8601String(),
          })
          .eq('id', comision['id'].toString());
      await _cargar();
      _mensaje('Plan logístico guardado y colaboradores notificados.');
    } catch (e) {
      _mensaje('No se pudo guardar el plan: $e');
    } finally {
      transporte.dispose();
      materiales.dispose();
      iluminacion.dispose();
      observaciones.dispose();
      if (mounted) setState(() => _guardando = false);
    }
  }

  Future<void> _abrirChat(Map<String, dynamic> evento) async {
    final miembroId = _miembroId;
    if (miembroId == null) return;
    final mensaje = TextEditingController();
    List<Map<String, dynamic>> filas = [];
    bool cargando = true;
    bool enviando = false;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, refrescar) {
          Future<void> cargarMensajes() async {
            try {
              final rows = await _db
                  .from('cultos_familiares_logistica_chat')
                  .select('id, autor_miembro_id, mensaje, creada_en')
                  .eq('evento_id', evento['id'].toString())
                  .order('creada_en');
              filas = List<Map<String, dynamic>>.from(rows);
            } catch (e) {
              _mensaje('No se pudo cargar el chat: $e');
            } finally {
              cargando = false;
              if (dialogContext.mounted) {
                refrescar(() {});
              }
            }
          }

          if (cargando && filas.isEmpty) cargarMensajes();
          return AlertDialog(
            title: Text(
              'Logística y ${_nombres[evento['anfitrion_miembro_id']?.toString()] ?? 'anfitrión'}',
            ),
            content: SizedBox(
              width: 500,
              height: 430,
              child: Column(
                children: [
                  Expanded(
                    child: cargando
                        ? const Center(child: CircularProgressIndicator())
                        : filas.isEmpty
                        ? const Center(child: Text('Aún no hay mensajes.'))
                        : ListView(
                            children: filas
                                .map(
                                  (fila) => ListTile(
                                    title: Text(
                                      _nombres[fila['autor_miembro_id']
                                              ?.toString()] ??
                                          'Miembro',
                                    ),
                                    subtitle: Text(
                                      fila['mensaje']?.toString() ?? '',
                                    ),
                                  ),
                                )
                                .toList(),
                          ),
                  ),
                  TextField(
                    controller: mensaje,
                    minLines: 1,
                    maxLines: 3,
                    maxLength: 3000,
                    decoration: const InputDecoration(
                      labelText: 'Mensaje al anfitrión',
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: const Text('Cerrar'),
              ),
              FilledButton.icon(
                onPressed: enviando
                    ? null
                    : () async {
                        if (mensaje.text.trim().isEmpty) return;
                        refrescar(() => enviando = true);
                        try {
                          await _db
                              .from('cultos_familiares_logistica_chat')
                              .insert({
                                'organizacion_id': widget.organizacionId,
                                'evento_id': evento['id'],
                                'autor_miembro_id': miembroId,
                                'mensaje': mensaje.text.trim(),
                              });
                          mensaje.clear();
                          cargando = true;
                          await cargarMensajes();
                        } catch (e) {
                          _mensaje('No se pudo enviar el mensaje: $e');
                        } finally {
                          if (dialogContext.mounted) {
                            refrescar(() => enviando = false);
                          }
                        }
                      },
                icon: const Icon(Icons.send_outlined),
                label: const Text('Enviar'),
              ),
            ],
          );
        },
      ),
    );
    mensaje.dispose();
  }

  void _mensaje(String value) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(value)));
  }

  @override
  Widget build(BuildContext context) {
    if (_cargando) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (_error != null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Logística')),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(_error!, textAlign: TextAlign.center),
          ),
        ),
      );
    }
    return Scaffold(
      appBar: AppBar(
        title: const Text('Logística'),
        actions: [
          IconButton(
            tooltip: 'Actualizar',
            onPressed: _cargar,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _cargar,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            const Card(
              child: ListTile(
                leading: Icon(Icons.local_shipping_outlined),
                title: Text('Coordinación logística'),
                subtitle: Text(
                  'Recibe y atiende pedidos de transporte, materiales e iluminación enviados por las carteras.',
                ),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'Solicitudes recibidas de las carteras',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final filtro in const [
                    'pendiente',
                    'aceptada',
                    'completada',
                    'cerrada',
                  ]) ...[
                    if (filtro != 'pendiente') const SizedBox(width: 8),
                    ChoiceChip(
                      label: Text(
                        '${_nombreFiltroSolicitud(filtro)} (${_cantidadSolicitudes(filtro)})',
                      ),
                      selected: _filtroSolicitudes == filtro,
                      onSelected: (_) => setState(() => _filtroSolicitudes = filtro),
                    ),
                  ],
                ],
              ),
            ),
            if (_solicitudesVisibles.isEmpty)
              const Card(
                child: Padding(
                  padding: EdgeInsets.all(16),
                  child: Text('No hay solicitudes en este estado.'),
                ),
              ),
            ..._solicitudesVisibles.map((solicitud) {
              final estado = switch (solicitud['estado']?.toString()) {
                'aceptada' => 'Aceptada',
                'no_disponible' => 'No disponible',
                'completada' => 'Completada',
                'cancelada' => 'Cancelada',
                _ => 'Pendiente',
              };
              return Card(
                child: ExpansionTile(
                  leading: Icon(
                    solicitud['estado'] == 'aceptada'
                        ? Icons.check_circle_outline
                        : solicitud['estado'] == 'no_disponible'
                            ? Icons.event_busy_outlined
                            : Icons.local_shipping_outlined,
                  ),
                  title: Text(
                    solicitud['actividad_nombre']?.toString().trim().isNotEmpty == true
                        ? solicitud['actividad_nombre'].toString()
                        : 'Solicitud logística',
                  ),
                  subtitle: Text(
                    '${solicitud['cargo_solicitante_nombre']} · $estado · ${_serviciosTexto(solicitud['servicios'])}',
                  ),
                  childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  children: [
                    if (solicitud['articulo_traslado']?.toString().trim().isNotEmpty == true)
                      _dato('Qué hay que trasladar', solicitud['articulo_traslado'].toString()),
                    if (solicitud['lugar_origen']?.toString().trim().isNotEmpty == true)
                      _dato('Lugar de inicio', solicitud['lugar_origen'].toString()),
                    if (solicitud['lugar_destino']?.toString().trim().isNotEmpty == true)
                      _dato('Lugar de destino', solicitud['lugar_destino'].toString()),
                    if (solicitud['fecha_servicio'] != null)
                      _dato('Fecha y hora del traslado', _fecha(solicitud['fecha_servicio'])),
                    if (solicitud['entregar_a']?.toString().trim().isNotEmpty == true)
                      _dato('Entregar a', solicitud['entregar_a'].toString()),
                    if (solicitud['detalle']?.toString().trim().isNotEmpty == true)
                      _dato('Nota', solicitud['detalle'].toString()),
                    if (solicitud['respuesta_logistica']?.toString().trim().isNotEmpty == true)
                      _dato('Respuesta de Logística', solicitud['respuesta_logistica'].toString()),
                    if (solicitud['estado'] != 'cancelada')
                      Align(
                        alignment: Alignment.centerLeft,
                        child: FilledButton.tonalIcon(
                          onPressed: _guardando
                              ? null
                              : () => _responderSolicitud(solicitud),
                          icon: const Icon(Icons.reply_outlined),
                          label: Text(
                            solicitud['estado'] == 'pendiente'
                                ? 'Atender solicitud'
                                : 'Actualizar respuesta',
                          ),
                        ),
                      ),
                  ],
                ),
              );
            }),
            const SizedBox(height: 12),
            Text(
              'Logística de cultos familiares',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            if (_eventos.isEmpty)
              const Card(
                child: Padding(
                  padding: EdgeInsets.all(16),
                  child: Text('Aún no hay cultos familiares programados.'),
                ),
              ),
            ..._eventos.map((evento) {
              final comision = _comisionDe(evento);
              if (comision == null) {
                return Card(
                  child: ListTile(
                    title: Text(
                      evento['titulo']?.toString() ?? 'Culto familiar',
                    ),
                    subtitle: const Text(
                      'La solicitud de Logística aún no se generó.',
                    ),
                  ),
                );
              }
              final asignados = _asignados(comision);
              final fecha = _fecha(evento['empieza_en']);
              final transporte =
                  comision['logistica_transporte']?.toString() ?? '';
              final materiales =
                  comision['logistica_materiales']?.toString() ?? '';
              final iluminacion =
                  comision['logistica_iluminacion']?.toString() ?? '';
              final observaciones =
                  comision['logistica_observaciones']?.toString() ?? '';
              return Card(
                child: ExpansionTile(
                  leading: const Icon(Icons.event_note_outlined),
                  title: Text(evento['titulo']?.toString() ?? 'Culto familiar'),
                  subtitle: Text(
                    '$fecha · ${comision['estado'] == 'respondida' ? 'Plan confirmado' : 'Pendiente de coordinación'}',
                  ),
                  childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  children: [
                    _dato(
                      'Lugar',
                      evento['lugar']?.toString().trim().isNotEmpty == true
                          ? evento['lugar'].toString()
                          : 'Pendiente de confirmar',
                    ),
                    _dato(
                      'Líneas de micro',
                      evento['lineas_micro']?.toString().trim().isNotEmpty ==
                              true
                          ? evento['lineas_micro'].toString()
                          : 'No registradas',
                    ),
                    _dato(
                      'Transporte',
                      transporte.isEmpty
                          ? 'Pendiente de coordinar'
                          : transporte,
                    ),
                    _dato(
                      'Sillas, mesas y materiales',
                      materiales.isEmpty
                          ? 'Pendiente de coordinar'
                          : materiales,
                    ),
                    _dato(
                      'Iluminación y montaje',
                      iluminacion.isEmpty
                          ? 'Pendiente de coordinar'
                          : iluminacion,
                    ),
                    if (observaciones.isNotEmpty)
                      _dato('Observaciones', observaciones),
                    _dato(
                      'Colaboradores',
                      asignados.isEmpty
                          ? 'Aún sin asignar'
                          : asignados
                                .map((id) => _nombres[id] ?? 'Miembro')
                                .join(', '),
                    ),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        FilledButton.tonalIcon(
                          onPressed: _guardando
                              ? null
                              : () => _editarPlan(evento, comision),
                          icon: const Icon(Icons.edit_outlined),
                          label: const Text('Preparar coordinación'),
                        ),
                        OutlinedButton.icon(
                          onPressed: () => _abrirChat(evento),
                          icon: const Icon(Icons.chat_outlined),
                          label: const Text('Consultar al anfitrión'),
                        ),
                      ],
                    ),
                  ],
                ),
              );
            }),
          ],
        ),
      ),
    );
  }

  Widget _dato(String label, String value) => ListTile(
    dense: true,
    contentPadding: EdgeInsets.zero,
    title: Text(label, style: const TextStyle(fontWeight: FontWeight.w600)),
    subtitle: Text(value),
  );
}
