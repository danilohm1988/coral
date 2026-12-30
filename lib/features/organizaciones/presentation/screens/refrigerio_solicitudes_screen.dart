import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class RefrigerioSolicitudesScreen extends StatefulWidget {
  const RefrigerioSolicitudesScreen({
    super.key,
    required this.organizacionId,
    this.cargoId,
  });

  final String organizacionId;
  final String? cargoId;

  @override
  State<RefrigerioSolicitudesScreen> createState() =>
      _RefrigerioSolicitudesScreenState();
}

class _RefrigerioSolicitudesScreenState
    extends State<RefrigerioSolicitudesScreen> {
  final _db = Supabase.instance.client;
  bool _cargando = true;
  bool _guardando = false;
  bool _esEquipoRefrigerio = false;
  bool _puedeSolicitar = false;
  String? _miembroId;
  String _nombreCargo = 'Área de trabajo';
  String? _error;
  List<Map<String, dynamic>> _actividadesCalendario = [];
  List<Map<String, dynamic>> _solicitudes = [];
  Map<String, String> _nombres = {};
  Map<String, String> _cargos = {};
  Map<String, Map<String, dynamic>> _menus = {};
  Map<String, Map<String, dynamic>> _gastos = {};
  String? _qrRecepcionUrl;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    try {
      final usuario = _db.auth.currentUser;
      if (usuario == null) throw Exception('Inicia sesión para continuar.');
      final resultados = await Future.wait<dynamic>(<Future<dynamic>>[
        _db
            .from('organizacion_miembros')
            .select('id, usuario_id')
            .eq('organizacion_id', widget.organizacionId)
            .eq('usuario_id', usuario.id)
            .eq('estado', 'activo')
            .maybeSingle(),
        _db.rpc(
          'coral_es_equipo_refrigerio',
          params: {'p_organizacion_id': widget.organizacionId},
        ),
        _db
            .from('organizacion_refrigerio_solicitudes')
            .select(
              'id, solicitante_miembro_id, solicitante_cargo_id, actividad, empieza_en, lugar, porciones, detalle, estado, respuesta, creada_en',
            )
            .eq('organizacion_id', widget.organizacionId)
            .order('empieza_en'),
        _db
            .from('organizacion_miembros')
            .select('id, usuario_id')
            .eq('organizacion_id', widget.organizacionId)
            .eq('estado', 'activo'),
        _db
            .from('organizacion_cargos_directiva')
            .select('id, nombre, asignado_miembro_id')
            .eq('organizacion_id', widget.organizacionId),
        _db
            .from('organizacion_calendario_actividades')
            .select('id, titulo, empieza_en, lugar, estado')
            .eq('organizacion_id', widget.organizacionId)
            .eq('estado', 'programada')
            .gte('empieza_en', DateTime.now().toUtc().toIso8601String())
            .order('empieza_en'),
      ]);
      final membresia = resultados[0];
      if (membresia == null) {
        throw Exception('No tienes una membresía activa en esta organización.');
      }
      final miembroId = membresia['id'].toString();
      final miembros = List<Map<String, dynamic>>.from(resultados[3] as List);
      final cargosRows = List<Map<String, dynamic>>.from(resultados[4] as List);
      final actividadesCalendario = List<Map<String, dynamic>>.from(
        resultados[5] as List,
      );
      final cargos = {
        for (final cargo in cargosRows)
          cargo['id'].toString(): cargo['nombre']?.toString() ?? 'Área',
      };
      var puedeSolicitar = false;
      var nombreCargo = 'Área de trabajo';
      if (widget.cargoId != null) {
        final cargo = cargosRows.where(
          (item) => item['id'].toString() == widget.cargoId,
        );
        if (cargo.isNotEmpty &&
            cargo.first['asignado_miembro_id']?.toString() == miembroId) {
          puedeSolicitar = true;
          nombreCargo = cargo.first['nombre']?.toString() ?? nombreCargo;
        }
      }
      final usuarioIds = miembros
          .map((item) => item['usuario_id'].toString())
          .toSet()
          .toList();
      final nombrePorUsuario = <String, String>{};
      if (usuarioIds.isNotEmpty) {
        try {
          final perfiles = await _db
              .from('perfiles_miembros')
              .select('usuario_id, nombre_completo')
              .inFilter('usuario_id', usuarioIds);
          for (final perfil in perfiles) {
            final nombre = perfil['nombre_completo']?.toString().trim();
            if (nombre?.isNotEmpty == true) {
              nombrePorUsuario[perfil['usuario_id'].toString()] = nombre!;
            }
          }
        } catch (_) {
          // Los nombres de perfiles pueden estar restringidos por RLS.
        }
      }
      final nombres = <String, String>{};
      for (final miembro in miembros) {
        final id = miembro['id'].toString();
        final uid = miembro['usuario_id'].toString();
        nombres[id] =
            nombrePorUsuario[uid] ??
            'Miembro ${id.substring(0, id.length > 8 ? 8 : id.length)}';
      }
      final solicitudes = List<Map<String, dynamic>>.from(
        resultados[2] as List,
      );
      final solicitudIds = solicitudes
          .map((item) => item['id'].toString())
          .toList();
      final gastosRows = solicitudIds.isEmpty
          ? <Map<String, dynamic>>[]
          : List<Map<String, dynamic>>.from(
              await _db
                  .from('tesoreria_solicitudes_gasto')
                  .select(
                    'id, refrigerio_solicitud_id, solicitado_por, monto, estado, forma_pago_reportada, comprobante_pago_reportado_path, referencia_pago_reportada, pago_reportado_en',
                  )
                  .eq('organizacion_id', widget.organizacionId)
                  .inFilter('refrigerio_solicitud_id', solicitudIds)
                  .order('created_at', ascending: false),
            );
      final gastos = <String, Map<String, dynamic>>{};
      for (final gasto in gastosRows) {
        gastos.putIfAbsent(
          gasto['refrigerio_solicitud_id'].toString(),
          () => gasto,
        );
      }
      String? qrRecepcionUrl;
      if (gastos.values.any((gasto) => gasto['estado'] == 'aprobado')) {
        try {
          final qrPath = await _db.rpc(
            'coral_refrigerio_qr_recepcion',
            params: {'p_organizacion_id': widget.organizacionId},
          );
          if (qrPath is String && qrPath.isNotEmpty) {
            qrRecepcionUrl = await _db.storage
                .from('tesoreria_comprobantes')
                .createSignedUrl(qrPath, 3600);
          }
        } catch (_) {
          // El gasto aprobado sigue visible aunque todavía no haya un QR configurado.
        }
      }
      final menusRows = solicitudIds.isEmpty
          ? <Map<String, dynamic>>[]
          : List<Map<String, dynamic>>.from(
              await _db
                  .from('cultos_familiares_refrigerio_menus')
                  .select(
                    'id, refrigerio_solicitud_id, nombre, porciones, notas',
                  )
                  .eq('organizacion_id', widget.organizacionId)
                  .inFilter('refrigerio_solicitud_id', solicitudIds),
            );
      final menuIds = menusRows.map((menu) => menu['id'].toString()).toList();
      final ingredientes = menuIds.isEmpty
          ? <Map<String, dynamic>>[]
          : List<Map<String, dynamic>>.from(
              await _db
                  .from('cultos_familiares_refrigerio_ingredientes')
                  .select(
                    'id, menu_id, nombre, cantidad, unidad, costo_unitario_estimado, orden',
                  )
                  .eq('organizacion_id', widget.organizacionId)
                  .inFilter('menu_id', menuIds)
                  .order('orden'),
            );
      final menus = <String, Map<String, dynamic>>{};
      for (final menu in menusRows) {
        final menuId = menu['id'].toString();
        menus[menu['refrigerio_solicitud_id'].toString()] = {
          ...menu,
          'ingredientes': ingredientes
              .where((item) => item['menu_id'].toString() == menuId)
              .toList(),
        };
      }
      if (!mounted) return;
      setState(() {
        _miembroId = miembroId;
        _esEquipoRefrigerio = resultados[1] == true;
        _puedeSolicitar = puedeSolicitar;
        _nombreCargo = nombreCargo;
        _actividadesCalendario = actividadesCalendario;
        _solicitudes = solicitudes;
        _nombres = nombres;
        _cargos = cargos;
        _menus = menus;
        _gastos = gastos;
        _qrRecepcionUrl = qrRecepcionUrl;
        _cargando = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString().replaceFirst('Exception: ', '');
        _cargando = false;
      });
    }
  }

  String _fecha(Object? valor) {
    final fecha = DateTime.tryParse(valor?.toString() ?? '')?.toLocal();
    if (fecha == null) return 'Fecha pendiente';
    return '${fecha.day.toString().padLeft(2, '0')}/${fecha.month.toString().padLeft(2, '0')}/${fecha.year} · ${fecha.hour.toString().padLeft(2, '0')}:${fecha.minute.toString().padLeft(2, '0')}';
  }

  String _mesActualTexto() {
    const meses = [
      'enero',
      'febrero',
      'marzo',
      'abril',
      'mayo',
      'junio',
      'julio',
      'agosto',
      'septiembre',
      'octubre',
      'noviembre',
      'diciembre',
    ];
    return meses[DateTime.now().month - 1];
  }

  String _estado(String? estado) => switch (estado) {
    'aceptada' => 'Aceptada por Refrigerio',
    'rechazada' => 'No se pudo aceptar',
    'completada' => 'Servicio completado',
    'cancelada' => 'Cancelada',
    _ => 'Pendiente de respuesta',
  };

  double _totalMenu(Map<String, dynamic> menu) {
    final items = menu['ingredientes'] as List? ?? const [];
    return items.fold<double>(0, (total, item) {
      final cantidad = (item['cantidad'] as num?)?.toDouble() ?? 0;
      final costo = (item['costo_unitario_estimado'] as num?)?.toDouble() ?? 0;
      return total + cantidad * costo;
    });
  }

  Future<void> _crearSolicitud() async {
    if (!_puedeSolicitar || _guardando) return;
    final actividad = TextEditingController();
    final lugar = TextEditingController();
    final porciones = TextEditingController();
    final detalle = TextEditingController();
    var fecha = DateTime.now().add(const Duration(days: 7));
    var hora = const TimeOfDay(hour: 18, minute: 0);
    String? actividadSeleccionada;
    String? actividadCalendarioId;
    final datos = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, refrescar) => AlertDialog(
          insetPadding: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 20,
          ),
          title: const Text('Solicitar servicio de Refrigerio'),
          content: SizedBox(
            width: 520,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('Solicitud desde: $_nombreCargo'),
                  DropdownButtonFormField<String>(
                    initialValue: actividadSeleccionada,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Actividad para la que solicitas Refrigerio',
                      helperText: 'Usa el nombre compartido en el Calendario general.',
                    ),
                    items: [
                      ..._actividadesCalendario.map(
                        (evento) => DropdownMenuItem<String>(
                          value: 'calendario:${evento['id']}',
                          child: Text(
                            '${evento['titulo']?.toString() ?? 'Actividad'} · ${_fecha(evento['empieza_en'])}',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                      DropdownMenuItem<String>(
                        value: 'cumpleanos',
                        child: Text(
                          'Cumpleañeros de ${_mesActualTexto()}',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const DropdownMenuItem<String>(
                        value: 'otra',
                        child: Text(
                          'Otra actividad (no está en el calendario)',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                    onChanged: (seleccion) => refrescar(() {
                      actividadSeleccionada = seleccion;
                      actividadCalendarioId = seleccion != null &&
                              seleccion.startsWith('calendario:')
                          ? seleccion.substring('calendario:'.length)
                          : null;
                      Map<String, dynamic>? eventoElegido;
                      for (final evento in _actividadesCalendario) {
                        if (seleccion == 'calendario:${evento['id']}') {
                          eventoElegido = evento;
                          break;
                        }
                      }
                      if (eventoElegido != null) {
                        actividad.text = eventoElegido['titulo']?.toString() ?? '';
                        final inicio = DateTime.tryParse(
                          eventoElegido['empieza_en']?.toString() ?? '',
                        )?.toLocal();
                        if (inicio != null) {
                          fecha = inicio;
                          hora = TimeOfDay.fromDateTime(inicio);
                        }
                        lugar.text = eventoElegido['lugar']?.toString() ?? '';
                      } else if (seleccion == 'cumpleanos') {
                        actividad.text = 'Cumpleañeros de ${_mesActualTexto()}';
                      } else {
                        actividad.clear();
                      }
                    }),
                  ),
                  if (actividadSeleccionada == 'otra')
                    TextField(
                      controller: actividad,
                      maxLength: 160,
                      textCapitalization: TextCapitalization.sentences,
                      decoration: const InputDecoration(
                        labelText: 'Nombre de la actividad',
                      ),
                    ),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Fecha y hora'),
                    subtitle: Text(
                      '${fecha.day.toString().padLeft(2, '0')}/${fecha.month.toString().padLeft(2, '0')}/${fecha.year} · ${hora.format(context)}',
                    ),
                    trailing: const Icon(Icons.edit_calendar_outlined),
                    onTap: () async {
                      final elegida = await showDatePicker(
                        context: context,
                        initialDate: fecha,
                        firstDate: DateTime.now().subtract(
                          const Duration(days: 1),
                        ),
                        lastDate: DateTime(2100),
                      );
                      if (elegida == null || !context.mounted) return;
                      final elegidaHora = await showTimePicker(
                        context: context,
                        initialTime: hora,
                      );
                      if (elegidaHora == null) return;
                      refrescar(() {
                        fecha = elegida;
                        hora = elegidaHora;
                      });
                    },
                  ),
                  TextField(
                    controller: lugar,
                    maxLength: 500,
                    decoration: const InputDecoration(labelText: 'Lugar'),
                  ),
                  TextField(
                    controller: porciones,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Porciones aproximadas',
                    ),
                  ),
                  TextField(
                    controller: detalle,
                    minLines: 2,
                    maxLines: 5,
                    maxLength: 2000,
                    decoration: const InputDecoration(
                      labelText: 'Necesidades o detalles del servicio',
                      hintText:
                          'Horario de servicio, restricciones conocidas u otra coordinación.',
                      alignLabelWithHint: true,
                    ),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Cancelar'),
            ),
            FilledButton.icon(
              onPressed: () {
                final cantidad = int.tryParse(porciones.text.trim());
                if (actividad.text.trim().length < 3 ||
                    cantidad == null ||
                    cantidad < 1) {
                  return;
                }
                Navigator.pop(dialogContext, {
                  'actividad': actividad.text.trim(),
                  'empieza_en': DateTime(
                    fecha.year,
                    fecha.month,
                    fecha.day,
                    hora.hour,
                    hora.minute,
                  ).toUtc().toIso8601String(),
                  'lugar': lugar.text.trim(),
                  'porciones': cantidad,
                  'detalle': detalle.text.trim(),
                });
              },
              icon: const Icon(Icons.send_outlined),
              label: const Text('Enviar solicitud'),
            ),
          ],
        ),
      ),
    );
    actividad.dispose();
    lugar.dispose();
    porciones.dispose();
    detalle.dispose();
    if (datos == null || !mounted) return;
    setState(() => _guardando = true);
    try {
      final calendarioId = actividadCalendarioId;
      if (calendarioId != null) {
        final actividadVigente = await _db
            .from('organizacion_calendario_actividades')
            .select('titulo')
            .eq('id', calendarioId)
            .eq('organizacion_id', widget.organizacionId)
            .eq('estado', 'programada')
            .gte('empieza_en', DateTime.now().toUtc().toIso8601String())
            .maybeSingle();
        if (actividadVigente == null) {
          throw Exception(
            'La actividad fue cancelada o ya comenzó. Actualiza la lista y elige otra actividad futura.',
          );
        }
        datos['actividad'] = actividadVigente['titulo']?.toString() ??
            datos['actividad'];
      }
      await _db.from('organizacion_refrigerio_solicitudes').insert({
        'organizacion_id': widget.organizacionId,
        'solicitante_miembro_id': _miembroId,
        'solicitante_cargo_id': widget.cargoId,
        ...datos,
      });
      await _cargar();
      _mensaje('Solicitud enviada al equipo de Refrigerio.');
    } catch (e) {
      _mensaje('No se pudo enviar la solicitud: $e');
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  Future<void> _responder(Map<String, dynamic> solicitud, String estado) async {
    if (!_esEquipoRefrigerio || _guardando) return;
    final respuesta = TextEditingController(
      text: solicitud['respuesta']?.toString() ?? '',
    );
    final guardar = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(switch (estado) {
          'aceptada' => 'Aceptar solicitud',
          'rechazada' => 'Responder que no se puede atender',
          _ => 'Marcar servicio completado',
        }),
        content: TextField(
          controller: respuesta,
          minLines: 2,
          maxLines: 5,
          maxLength: 2000,
          decoration: const InputDecoration(
            labelText: 'Respuesta o coordinación para el área',
            alignLabelWithHint: true,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Guardar respuesta'),
          ),
        ],
      ),
    );
    if (guardar != true || !mounted) {
      respuesta.dispose();
      return;
    }
    setState(() => _guardando = true);
    try {
      await _db
          .from('organizacion_refrigerio_solicitudes')
          .update({
            'estado': estado,
            'respuesta': respuesta.text.trim(),
            'respondida_por': _db.auth.currentUser?.id,
            'respondida_en': DateTime.now().toUtc().toIso8601String(),
            'actualizada_en': DateTime.now().toUtc().toIso8601String(),
          })
          .eq('id', solicitud['id'].toString());
      await _cargar();
      _mensaje('Se actualizó la solicitud.');
    } catch (e) {
      _mensaje('No se pudo responder: $e');
    } finally {
      respuesta.dispose();
      if (mounted) setState(() => _guardando = false);
    }
  }

  Future<void> _editarMenu(Map<String, dynamic> solicitud) async {
    if (!_esEquipoRefrigerio ||
        solicitud['estado'] != 'aceptada' ||
        _guardando) {
      return;
    }
    final existente = _menus[solicitud['id'].toString()];
    final nombre = TextEditingController(
      text: existente?['nombre']?.toString() ?? '',
    );
    final porciones = TextEditingController(
      text:
          existente?['porciones']?.toString() ??
          solicitud['porciones'].toString(),
    );
    final notas = TextEditingController(
      text: existente?['notas']?.toString() ?? '',
    );
    Map<String, TextEditingController> crearFila([
      Map<String, dynamic>? item,
    ]) => {
      'nombre': TextEditingController(text: item?['nombre']?.toString() ?? ''),
      'cantidad': TextEditingController(
        text: item?['cantidad']?.toString() ?? '',
      ),
      'unidad': TextEditingController(text: item?['unidad']?.toString() ?? ''),
      'costo': TextEditingController(
        text: item?['costo_unitario_estimado']?.toString() ?? '',
      ),
    };
    final itemsExistentes = existente?['ingredientes'] as List? ?? const [];
    final filas = itemsExistentes
        .map((item) => crearFila(Map<String, dynamic>.from(item as Map)))
        .toList();
    if (filas.isEmpty) filas.add(crearFila());
    String? error;
    final datos = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, refrescar) => AlertDialog(
          insetPadding: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 20,
          ),
          title: const Text('Preparar menú de Refrigerio'),
          content: SizedBox(
            width: 540,
            height: 540,
            child: SingleChildScrollView(
              child: Column(
                children: [
                  TextField(
                    controller: nombre,
                    maxLength: 160,
                    decoration: const InputDecoration(
                      labelText: 'Nombre del menú',
                    ),
                  ),
                  TextField(
                    controller: porciones,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'Porciones'),
                  ),
                  TextField(
                    controller: notas,
                    minLines: 2,
                    maxLines: 4,
                    maxLength: 2000,
                    decoration: const InputDecoration(
                      labelText: 'Notas y restricciones',
                      alignLabelWithHint: true,
                    ),
                  ),
                  ...filas.asMap().entries.map((entrada) {
                    final i = entrada.key;
                    final fila = entrada.value;
                    return Card(
                      child: Padding(
                        padding: const EdgeInsets.all(10),
                        child: Column(
                          children: [
                            TextField(
                              controller: fila['nombre'],
                              maxLength: 160,
                              decoration: const InputDecoration(
                                labelText: 'Ingrediente',
                              ),
                            ),
                            TextField(
                              controller: fila['cantidad'],
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                    decimal: true,
                                  ),
                              decoration: const InputDecoration(
                                labelText: 'Cantidad',
                              ),
                            ),
                            TextField(
                              controller: fila['unidad'],
                              maxLength: 40,
                              decoration: const InputDecoration(
                                labelText: 'Unidad (kg, litro, unidad...)',
                              ),
                            ),
                            TextField(
                              controller: fila['costo'],
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                    decimal: true,
                                  ),
                              decoration: const InputDecoration(
                                labelText: 'Costo unitario estimado (Bs)',
                                prefixText: 'Bs ',
                              ),
                            ),
                            Align(
                              alignment: Alignment.centerRight,
                              child: TextButton.icon(
                                onPressed: filas.length == 1
                                    ? null
                                    : () => refrescar(() {
                                        final quitada = filas.removeAt(i);
                                        for (final controller
                                            in quitada.values) {
                                          controller.dispose();
                                        }
                                      }),
                                icon: const Icon(Icons.remove_circle_outline),
                                label: const Text('Quitar ingrediente'),
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  }),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: () => refrescar(() => filas.add(crearFila())),
                      icon: const Icon(Icons.add),
                      label: const Text('Añadir ingrediente'),
                    ),
                  ),
                  if (error != null)
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        error!,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () {
                final raciones = int.tryParse(porciones.text.trim());
                if (nombre.text.trim().length < 3 ||
                    raciones == null ||
                    raciones < 1) {
                  refrescar(
                    () => error = 'Indica el nombre y porciones válidas.',
                  );
                  return;
                }
                final items = <Map<String, dynamic>>[];
                for (final fila in filas) {
                  final cantidad = double.tryParse(
                    fila['cantidad']!.text.trim().replaceAll(',', '.'),
                  );
                  final costo = double.tryParse(
                    fila['costo']!.text.trim().replaceAll(',', '.'),
                  );
                  if (fila['nombre']!.text.trim().length < 2 ||
                      fila['unidad']!.text.trim().isEmpty ||
                      cantidad == null ||
                      cantidad <= 0 ||
                      costo == null ||
                      costo <= 0) {
                    refrescar(
                      () => error =
                          'Completa cada ingrediente, cantidad, unidad y costo estimado.',
                    );
                    return;
                  }
                  items.add({
                    'nombre': fila['nombre']!.text.trim(),
                    'cantidad': cantidad,
                    'unidad': fila['unidad']!.text.trim(),
                    'costo_unitario_estimado': costo,
                  });
                }
                Navigator.pop(dialogContext, {
                  'nombre': nombre.text.trim(),
                  'porciones': raciones,
                  'notas': notas.text.trim(),
                  'ingredientes': items,
                });
              },
              child: const Text('Guardar menú'),
            ),
          ],
        ),
      ),
    );
    nombre.dispose();
    porciones.dispose();
    notas.dispose();
    for (final fila in filas) {
      for (final controller in fila.values) {
        controller.dispose();
      }
    }
    if (datos == null || !mounted) return;
    setState(() => _guardando = true);
    try {
      await _db.rpc(
        'coral_refrigerio_guardar_menu_solicitud',
        params: {
          'p_solicitud_id': solicitud['id'],
          'p_nombre': datos['nombre'],
          'p_porciones': datos['porciones'],
          'p_notas': datos['notas'],
          'p_ingredientes': datos['ingredientes'],
        },
      );
      await _cargar();
      _mensaje('Menú e ingredientes guardados.');
    } catch (e) {
      _mensaje('No se pudo guardar el menú: $e');
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  Future<void> _enviarCompra(Map<String, dynamic> solicitud) async {
    if (!_esEquipoRefrigerio || _guardando) return;
    final menu = _menus[solicitud['id'].toString()];
    if (menu == null) {
      _mensaje('Guarda el menú antes de enviar la compra.');
      return;
    }
    final total = _totalMenu(menu);
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Enviar compra a Tesorería'),
        content: Text(
          'Se enviará la lista del menú ${menu['nombre']} por un estimado de Bs ${total.toStringAsFixed(2)}. Tesorería deberá aprobarla antes de registrar el gasto.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Enviar solicitud'),
          ),
        ],
      ),
    );
    if (confirmar != true || !mounted) return;
    setState(() => _guardando = true);
    try {
      await _db.rpc(
        'coral_refrigerio_solicitar_compra_menu_solicitud',
        params: {'p_solicitud_id': solicitud['id']},
      );
      await _cargar();
      _mensaje('Lista enviada a Tesorería para aprobación.');
    } catch (e) {
      _mensaje('No se pudo enviar la lista: $e');
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  Future<void> _reportarPago(Map<String, dynamic> solicitud) async {
    final gasto = _gastos[solicitud['id'].toString()];
    if (gasto == null || gasto['estado'] != 'aprobado' || _guardando) return;
    var formaPago = 'qr';
    XFile? comprobante;
    final referencia = TextEditingController();
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, refrescar) => AlertDialog(
          title: const Text('Reportar pago de Refrigerio'),
          content: SizedBox(
            width: 480,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Tesorería aprobó Bs ${((gasto['monto'] as num?)?.toDouble() ?? 0).toStringAsFixed(2)} para esta compra.',
                  ),
                  const SizedBox(height: 12),
                  if (formaPago == 'qr') ...[
                    if (_qrRecepcionUrl != null)
                      Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(
                            maxHeight: 220,
                            maxWidth: 260,
                          ),
                          child: Image.network(
                            _qrRecepcionUrl!,
                            fit: BoxFit.contain,
                          ),
                        ),
                      )
                    else
                      const Card(
                        child: Padding(
                          padding: EdgeInsets.all(12),
                          child: Text(
                            'Tesorería todavía no ha cargado el QR de recepción. Pídele que lo configure antes de pagar.',
                          ),
                        ),
                      ),
                    const SizedBox(height: 8),
                  ],
                  SegmentedButton<String>(
                    segments: const [
                      ButtonSegment(value: 'qr', label: Text('QR')),
                      ButtonSegment(value: 'efectivo', label: Text('Efectivo')),
                    ],
                    selected: {formaPago},
                    onSelectionChanged: (value) => refrescar(() {
                      formaPago = value.first;
                      comprobante = null;
                    }),
                  ),
                  const SizedBox(height: 8),
                  if (formaPago == 'qr')
                    OutlinedButton.icon(
                      onPressed: () async {
                        final archivo = await ImagePicker().pickImage(
                          source: ImageSource.gallery,
                          imageQuality: 85,
                        );
                        if (archivo != null && context.mounted) {
                          refrescar(() => comprobante = archivo);
                        }
                      },
                      icon: const Icon(Icons.upload_file_outlined),
                      label: Text(comprobante?.name ?? 'Subir comprobante QR'),
                    ),
                  TextField(
                    controller: referencia,
                    maxLength: 200,
                    decoration: const InputDecoration(
                      labelText: 'Referencia o nota (opcional)',
                    ),
                  ),
                  const Text(
                    'El pago queda pendiente de verificación y registro por Tesorería.',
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
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Reportar pago'),
            ),
          ],
        ),
      ),
    );
    if (confirmar != true || !mounted) {
      referencia.dispose();
      return;
    }
    if (formaPago == 'qr' && comprobante == null) {
      referencia.dispose();
      _mensaje('Adjunta el comprobante del pago QR.');
      return;
    }
    if (formaPago == 'qr' && _qrRecepcionUrl == null) {
      referencia.dispose();
      _mensaje('Tesorería debe cargar el QR de recepción antes del pago.');
      return;
    }
    setState(() => _guardando = true);
    String? path;
    try {
      final archivo = comprobante;
      if (formaPago == 'qr' && archivo != null) {
        final extension = archivo.name.split('.').last.toLowerCase();
        final contentType = switch (extension) {
          'jpg' || 'jpeg' => 'image/jpeg',
          'png' => 'image/png',
          'webp' => 'image/webp',
          _ => null,
        };
        if (contentType == null) {
          throw Exception('Usa una imagen JPG, PNG o WEBP.');
        }
        path =
            '${widget.organizacionId}/refrigerio_pagos/${gasto['id']}/${DateTime.now().microsecondsSinceEpoch}.$extension';
        await _db.storage
            .from('tesoreria_comprobantes')
            .uploadBinary(
              path,
              await archivo.readAsBytes(),
              fileOptions: FileOptions(contentType: contentType),
            );
      }
      await _db.rpc(
        'coral_refrigerio_reportar_pago',
        params: {
          'p_solicitud_gasto_id': gasto['id'],
          'p_forma_pago': formaPago,
          'p_comprobante_path': path,
          'p_referencia': referencia.text.trim().isEmpty
              ? null
              : referencia.text.trim(),
        },
      );
      await _cargar();
      _mensaje(
        'Pago informado. Tesorería debe verificarlo y registrarlo en caja.',
      );
    } catch (e) {
      if (path != null) {
        try {
          await _db.storage.from('tesoreria_comprobantes').remove([path]);
        } catch (_) {}
      }
      _mensaje('No se pudo reportar el pago: $e');
    } finally {
      referencia.dispose();
      if (mounted) setState(() => _guardando = false);
    }
  }

  Future<void> _verComprobanteReportado(Map<String, dynamic> gasto) async {
    final path = gasto['comprobante_pago_reportado_path']?.toString();
    if (path == null || path.isEmpty) return;
    try {
      final url = await _db.storage
          .from('tesoreria_comprobantes')
          .createSignedUrl(path, 3600);
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Comprobante de Refrigerio'),
          content: SizedBox(
            width: 460,
            child: Image.network(url, fit: BoxFit.contain),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Cerrar'),
            ),
          ],
        ),
      );
    } catch (e) {
      _mensaje('No se pudo abrir el comprobante: $e');
    }
  }

  void _mensaje(String texto) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(texto)));
  }

  @override
  Widget build(BuildContext context) {
    if (_cargando) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (_error != null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Solicitudes de Refrigerio')),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(_error!, textAlign: TextAlign.center),
          ),
        ),
      );
    }
    final visibles = _solicitudes
        .where(
          (solicitud) =>
              _esEquipoRefrigerio ||
              solicitud['solicitante_miembro_id'].toString() == _miembroId,
        )
        .toList();
    return Scaffold(
      appBar: AppBar(
        title: const Text('Solicitudes de Refrigerio'),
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
            if (_puedeSolicitar) ...[
              Card(
                child: ListTile(
                  leading: const Icon(Icons.restaurant_outlined),
                  title: const Text('Solicitar servicio para una actividad'),
                  subtitle: Text(
                    'La solicitud se enviará desde $_nombreCargo.',
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: _guardando ? null : () => _crearSolicitud(),
                ),
              ),
            ],
            Text(
              _esEquipoRefrigerio ? 'Solicitudes recibidas' : 'Mis solicitudes',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            if (visibles.isEmpty)
              const Card(
                child: Padding(
                  padding: EdgeInsets.all(16),
                  child: Text('Todavía no hay solicitudes de Refrigerio.'),
                ),
              ),
            ...visibles.map((solicitud) {
              final menu = _menus[solicitud['id'].toString()];
              final gasto = _gastos[solicitud['id'].toString()];
              final items = menu?['ingredientes'] as List? ?? const [];
              final total = menu == null ? 0.0 : _totalMenu(menu);
              final estado = solicitud['estado']?.toString();
              return Card(
                child: ExpansionTile(
                  leading: const Icon(Icons.restaurant_menu_outlined),
                  title: Text(
                    solicitud['actividad']?.toString() ?? 'Actividad',
                  ),
                  subtitle: Text(
                    '${_estado(estado)} · ${_fecha(solicitud['empieza_en'])}',
                  ),
                  childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  children: [
                    _dato(
                      'Solicitó',
                      _nombres[solicitud['solicitante_miembro_id']
                              .toString()] ??
                          'Miembro',
                    ),
                    _dato(
                      'Área',
                      _cargos[solicitud['solicitante_cargo_id'].toString()] ??
                          'Área de trabajo',
                    ),
                    _dato('Porciones', solicitud['porciones'].toString()),
                    if (solicitud['lugar']?.toString().trim().isNotEmpty ==
                        true)
                      _dato('Lugar', solicitud['lugar'].toString()),
                    if (solicitud['detalle']?.toString().trim().isNotEmpty ==
                        true)
                      _dato('Necesidades', solicitud['detalle'].toString()),
                    if (solicitud['respuesta']?.toString().trim().isNotEmpty ==
                        true)
                      _dato(
                        'Respuesta de Refrigerio',
                        solicitud['respuesta'].toString(),
                      ),
                    if (menu != null) ...[
                      const Divider(),
                      _dato(
                        'Menú',
                        '${menu['nombre']} · ${menu['porciones']} porciones',
                      ),
                      ...items.map(
                        (item) => _dato(
                          'Ingrediente',
                          '${item['cantidad']} ${item['unidad']} · ${item['nombre']}',
                        ),
                      ),
                      if (_esEquipoRefrigerio)
                        _dato(
                          'Costo estimado',
                          'Bs ${total.toStringAsFixed(2)}',
                        ),
                    ],
                    if (gasto != null &&
                        gasto['solicitado_por'] ==
                            _db.auth.currentUser?.id) ...[
                      const Divider(),
                      _dato(
                        'Solicitud a Tesorería',
                        'Bs ${((gasto['monto'] as num?)?.toDouble() ?? 0).toStringAsFixed(2)} · ${gasto['estado']}',
                      ),
                      if (gasto['estado'] == 'aprobado' &&
                          gasto['pago_reportado_en'] == null)
                        FilledButton.icon(
                          onPressed: _guardando
                              ? null
                              : () => _reportarPago(solicitud),
                          icon: const Icon(Icons.qr_code_2_outlined),
                          label: const Text('Pagar y enviar comprobante'),
                        ),
                      if (gasto['pago_reportado_en'] != null)
                        _dato(
                          'Pago informado',
                          '${gasto['forma_pago_reportada']} · ${_fecha(gasto['pago_reportado_en'])}${gasto['referencia_pago_reportada'] == null ? '' : ' · ${gasto['referencia_pago_reportada']}'}${gasto['estado'] == 'pagado' ? ' · Registrado en caja' : ' · Pendiente de verificación por Tesorería'}',
                        ),
                      if (gasto['comprobante_pago_reportado_path'] != null)
                        TextButton.icon(
                          onPressed: () => _verComprobanteReportado(gasto),
                          icon: const Icon(Icons.image_outlined),
                          label: const Text('Ver comprobante guardado'),
                        ),
                    ],
                    if (_esEquipoRefrigerio && estado == 'pendiente')
                      Wrap(
                        spacing: 8,
                        children: [
                          FilledButton.tonal(
                            onPressed: _guardando
                                ? null
                                : () => _responder(solicitud, 'aceptada'),
                            child: const Text('Aceptar'),
                          ),
                          OutlinedButton(
                            onPressed: _guardando
                                ? null
                                : () => _responder(solicitud, 'rechazada'),
                            child: const Text('No se puede atender'),
                          ),
                        ],
                      ),
                    if (_esEquipoRefrigerio && estado == 'aceptada') ...[
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          OutlinedButton.icon(
                            onPressed: _guardando
                                ? null
                                : () => _editarMenu(solicitud),
                            icon: const Icon(Icons.restaurant_menu_outlined),
                            label: Text(
                              menu == null ? 'Preparar menú' : 'Editar menú',
                            ),
                          ),
                          if (menu != null && items.isNotEmpty)
                            FilledButton.tonalIcon(
                              onPressed: _guardando
                                  ? null
                                  : () => _enviarCompra(solicitud),
                              icon: const Icon(Icons.shopping_cart_outlined),
                              label: const Text('Enviar lista a Tesorería'),
                            ),
                          TextButton(
                            onPressed: _guardando
                                ? null
                                : () => _responder(solicitud, 'completada'),
                            child: const Text('Marcar servicio completado'),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              );
            }),
          ],
        ),
      ),
    );
  }

  Widget _dato(String titulo, String texto) => ListTile(
    dense: true,
    contentPadding: EdgeInsets.zero,
    title: Text(titulo, style: const TextStyle(fontWeight: FontWeight.w600)),
    subtitle: Text(texto),
  );
}
