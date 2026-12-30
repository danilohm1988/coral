import 'dart:math';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class TesoreriaAnticipoScreen extends StatefulWidget {
  const TesoreriaAnticipoScreen({
    super.key,
    required this.organizacionId,
    required this.cargoId,
  });

  final String organizacionId;
  final String cargoId;

  @override
  State<TesoreriaAnticipoScreen> createState() =>
      _TesoreriaAnticipoScreenState();
}

class _TesoreriaAnticipoScreenState extends State<TesoreriaAnticipoScreen> {
  final _db = Supabase.instance.client;
  bool _cargando = true;
  bool _guardando = false;
  String? _error;
  String _cargoNombre = 'Cartera';
  bool _esDecoracionAmbientacion = false;
  bool _esEncargadoRefrigerio = false;
  List<Map<String, dynamic>> _actividadesCalendario = [];
  List<Map<String, dynamic>> _cumpleanosDelMes = [];
  List<Map<String, dynamic>> _solicitudes = [];
  Map<String, List<Map<String, dynamic>>> _gastos = {};
  Map<String, List<Map<String, dynamic>>> _devoluciones = {};

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    try {
      final cargo = await _db
          .from('organizacion_cargos_directiva')
          .select('id, nombre')
          .eq('id', widget.cargoId)
          .eq('organizacion_id', widget.organizacionId)
          .maybeSingle();
      if (cargo == null) throw Exception('No se encontró esta cartera.');
      final esDecoracionAmbientacion = _normalizar(cargo['nombre']?.toString()) ==
          'encargado de decoracion y ambientacion';
      final esEncargadoRefrigerio =
          _normalizar(cargo['nombre']?.toString()) == 'encargado de refrigerio';
      final actividadesCalendario = List<Map<String, dynamic>>.from(
        await _db
            .from('organizacion_calendario_actividades')
            .select('id, titulo, empieza_en, estado')
            .eq('organizacion_id', widget.organizacionId)
            .eq('estado', 'programada')
            .gte('empieza_en', DateTime.now().toUtc().toIso8601String())
            .order('empieza_en'),
      );
      var cumpleanosDelMes = <Map<String, dynamic>>[];
      if (esDecoracionAmbientacion) {
        final respuesta = await _db.rpc(
          'coral_decoracion_cumpleanos_mes',
          params: {
            'p_organizacion_id': widget.organizacionId,
            'p_mes': DateTime.now().month,
          },
        );
        cumpleanosDelMes = List<Map<String, dynamic>>.from(respuesta as List);
      }
      final solicitudes = List<Map<String, dynamic>>.from(
        await _db
            .from('tesoreria_solicitudes_gasto')
            .select(
              'id, actividad_nombre, categoria, descripcion, beneficiario, monto, estado, aprobada_en, nota_aprobacion, movimiento_id, pagada_en, forma_entrega, comprobante_entrega_path, referencia_entrega, created_at',
            )
            .eq('organizacion_id', widget.organizacionId)
            .eq('cargo_solicitante_id', widget.cargoId)
            .eq('es_anticipo', true)
            .order('created_at', ascending: false),
      );
      final ids = solicitudes.map((row) => row['id'].toString()).toList();
      var gastos = <String, List<Map<String, dynamic>>>{};
      var devoluciones = <String, List<Map<String, dynamic>>>{};
      if (ids.isNotEmpty) {
        final consultas = await Future.wait<dynamic>(<Future<dynamic>>[
          _db
              .from('tesoreria_anticipo_gastos')
              .select(
                'id, solicitud_gasto_id, fecha, descripcion, monto, forma_pago, comprobante_path, creado_en',
              )
              .inFilter('solicitud_gasto_id', ids)
              .order('fecha'),
          _db
              .from('tesoreria_anticipo_devoluciones')
              .select(
                'id, solicitud_gasto_id, monto, forma_pago, comprobante_path, estado, reportado_en, confirmado_en',
              )
              .inFilter('solicitud_gasto_id', ids)
              .order('reportado_en'),
        ]);
        for (final row in List<Map<String, dynamic>>.from(consultas[0] as List)) {
          gastos.putIfAbsent(row['solicitud_gasto_id'].toString(), () => []).add(row);
        }
        for (final row in List<Map<String, dynamic>>.from(consultas[1] as List)) {
          devoluciones.putIfAbsent(row['solicitud_gasto_id'].toString(), () => []).add(row);
        }
      }
      if (!mounted) return;
      setState(() {
        _cargoNombre = cargo['nombre']?.toString() ?? 'Cartera';
        _esDecoracionAmbientacion = esDecoracionAmbientacion;
        _esEncargadoRefrigerio = esEncargadoRefrigerio;
        _actividadesCalendario = actividadesCalendario;
        _cumpleanosDelMes = cumpleanosDelMes;
        _solicitudes = solicitudes;
        _gastos = gastos;
        _devoluciones = devoluciones;
        _cargando = false;
        _error = null;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.toString().replaceFirst('Exception: ', '');
        _cargando = false;
      });
    }
  }

  double _monto(Object? value) => (value as num?)?.toDouble() ?? 0;

  String _dinero(num value) => 'Bs ${value.toStringAsFixed(2)}';

  String _fecha(Object? value) {
    final fecha = DateTime.tryParse(value?.toString() ?? '')?.toLocal();
    if (fecha == null) return 'Sin fecha';
    return '${fecha.day.toString().padLeft(2, '0')}/${fecha.month.toString().padLeft(2, '0')}/${fecha.year}';
  }

  String _normalizar(String? value) => (value ?? '')
      .toLowerCase()
      .replaceAll('á', 'a')
      .replaceAll('é', 'e')
      .replaceAll('í', 'i')
      .replaceAll('ó', 'o')
      .replaceAll('ú', 'u')
      .trim();

  String _mesActualTexto() {
    const meses = [
      'enero', 'febrero', 'marzo', 'abril', 'mayo', 'junio',
      'julio', 'agosto', 'septiembre', 'octubre', 'noviembre', 'diciembre',
    ];
    return meses[DateTime.now().month - 1];
  }

  bool _esActividadCumpleanos(String? seleccion) {
    if (seleccion == 'cumpleanos') return true;
    if (seleccion == null || !seleccion.startsWith('calendario:')) return false;
    final id = seleccion.substring('calendario:'.length);
    for (final actividad in _actividadesCalendario) {
      if (actividad['id'].toString() == id) {
        return _normalizar(actividad['titulo']?.toString())
            .contains('cumplean');
      }
    }
    return false;
  }

  String _estado(Map<String, dynamic> solicitud) {
    final estado = solicitud['estado']?.toString();
    if (estado == 'pagado') {
      final id = solicitud['id'].toString();
      final gastado = (_gastos[id] ?? const []).fold<double>(
        0,
        (suma, fila) => suma + _monto(fila['monto']),
      );
      final devuelto = (_devoluciones[id] ?? const [])
          .where((fila) => fila['estado'] == 'confirmada')
          .fold<double>(0, (suma, fila) => suma + _monto(fila['monto']));
      if (gastado + devuelto >= _monto(solicitud['monto'])) return 'Rendido';
      if ((_devoluciones[id] ?? const []).any((fila) => fila['estado'] == 'pendiente')) {
        return 'Devolución por confirmar';
      }
      return 'Fondos entregados · rendición abierta';
    }
    return switch (estado) {
      'aprobado' => 'Aprobado · esperando entrega',
      'rechazado' => 'Rechazado',
      _ => 'Pendiente de aprobación',
    };
  }

  Future<void> _crearSolicitud() async {
    if (_guardando) return;
    final actividadLibre = TextEditingController();
    final descripcion = TextEditingController();
    final responsable = TextEditingController();
    final monto = TextEditingController();
    final cumpleanerosSeleccionados = <String>{};
    String? actividadSeleccionada;
    final enviar = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, refrescar) => AlertDialog(
          title: const Text('Solicitar fondos a Tesorería'),
          content: SizedBox(
            width: 480,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  DropdownButtonFormField<String>(
                    initialValue: actividadSeleccionada,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Actividad solicitada',
                      helperText: 'Elige el nombre compartido por la organización.',
                    ),
                    items: [
                      ..._actividadesCalendario.map(
                        (actividad) => DropdownMenuItem<String>(
                          value: 'calendario:${actividad['id']}',
                          child: Text(
                            '${actividad['titulo']?.toString() ?? 'Actividad'} · ${_fecha(actividad['empieza_en'])}',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                      if (_esDecoracionAmbientacion || _esEncargadoRefrigerio)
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
                    onChanged: (value) => refrescar(() {
                      actividadSeleccionada = value;
                      cumpleanerosSeleccionados.clear();
                    }),
                  ),
                  if (_actividadesCalendario.isEmpty &&
                      !_esDecoracionAmbientacion &&
                      !_esEncargadoRefrigerio)
                    const Padding(
                      padding: EdgeInsets.only(top: 8),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          'No hay actividades programadas. Primero deben agendarla en el Calendario general.',
                        ),
                      ),
                    ),
                  if (actividadSeleccionada == 'otra')
                    TextField(
                      controller: actividadLibre,
                      maxLength: 160,
                      textCapitalization: TextCapitalization.sentences,
                      decoration: const InputDecoration(
                        labelText: 'Nombre de la actividad',
                        helperText: 'Este nombre quedará guardado en la solicitud a Tesorería.',
                      ),
                    ),
                  if (_esActividadCumpleanos(actividadSeleccionada) &&
                      _esDecoracionAmbientacion) ...[
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Padding(
                        padding: const EdgeInsets.only(top: 8, bottom: 4),
                        child: Text(
                          'Cumpleañeros de ${_mesActualTexto()}',
                          style: Theme.of(dialogContext).textTheme.titleSmall,
                        ),
                      ),
                    ),
                    if (_cumpleanosDelMes.isEmpty)
                      const Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          'No hay cumpleaños registrados para este mes.',
                        ),
                      )
                    else
                      ..._cumpleanosDelMes.map((persona) {
                        final miembroId = persona['miembro_id'].toString();
                        final dia = (persona['dia'] as num?)?.toInt();
                        return CheckboxListTile(
                          contentPadding: EdgeInsets.zero,
                          dense: true,
                          controlAffinity: ListTileControlAffinity.leading,
                          value: cumpleanerosSeleccionados.contains(miembroId),
                          title: Text(
                            persona['nombre']?.toString() ?? 'Miembro',
                          ),
                          subtitle: Text(
                            dia == null
                                ? 'Fecha no disponible'
                                : 'Día ${dia.toString().padLeft(2, '0')} de ${_mesActualTexto()}',
                          ),
                          onChanged: (seleccionado) => refrescar(() {
                            if (seleccionado == true) {
                              cumpleanerosSeleccionados.add(miembroId);
                            } else {
                              cumpleanerosSeleccionados.remove(miembroId);
                            }
                          }),
                        );
                      }),
                  ],
                  TextField(
                    controller: descripcion,
                    maxLength: 1000,
                    minLines: 2,
                    maxLines: 4,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: const InputDecoration(
                      labelText: '¿Para qué se necesita el dinero?',
                    ),
                  ),
                  TextField(
                    controller: responsable,
                    maxLength: 160,
                    textCapitalization: TextCapitalization.words,
                    decoration: const InputDecoration(
                      labelText: 'Responsable de recibirlo',
                    ),
                  ),
                  TextField(
                    controller: monto,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: const InputDecoration(
                      labelText: 'Monto aproximado',
                      prefixText: 'Bs ',
                    ),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Tesorería revisará y aprobará el anticipo antes de entregarlo.',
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
              child: const Text('Enviar solicitud'),
            ),
          ],
        ),
      ),
    );
    if (enviar != true) {
      actividadLibre.dispose();
      descripcion.dispose();
      responsable.dispose();
      monto.dispose();
      return;
    }
    final importe = double.tryParse(monto.text.trim().replaceAll(',', '.'));
    final esSolicitudCumpleanos =
        _esActividadCumpleanos(actividadSeleccionada);
    final seleccion = actividadSeleccionada;
    final calendarioActividadId = seleccion != null &&
            seleccion.startsWith('calendario:')
        ? seleccion.substring('calendario:'.length)
        : null;
    var actividadNombre = '';
    if (seleccion == 'cumpleanos') {
      actividadNombre = 'Cumpleañeros de ${_mesActualTexto()}';
    } else if (calendarioActividadId != null) {
      for (final actividadCalendario in _actividadesCalendario) {
        if (actividadCalendario['id'].toString() == calendarioActividadId) {
          actividadNombre = actividadCalendario['titulo']?.toString() ?? '';
          break;
        }
      }
    } else if (seleccion == 'otra') {
      actividadNombre = actividadLibre.text.trim();
    }
    final nombresCumpleaneros = _cumpleanosDelMes
        .where((persona) =>
            cumpleanerosSeleccionados.contains(persona['miembro_id'].toString()))
        .map((persona) => persona['nombre']?.toString().trim() ?? '')
        .where((nombre) => nombre.isNotEmpty)
        .toList();
    final descripcionFinal = nombresCumpleaneros.isEmpty
        ? descripcion.text.trim()
        : '${descripcion.text.trim()}\nCumpleañeros seleccionados: ${nombresCumpleaneros.join(', ')}';
    if (esSolicitudCumpleanos &&
        _esDecoracionAmbientacion &&
        _cumpleanosDelMes.isNotEmpty &&
        nombresCumpleaneros.isEmpty) {
      _mensaje('Selecciona al menos un cumpleañero del mes.');
      actividadLibre.dispose();
      descripcion.dispose();
      responsable.dispose();
      monto.dispose();
      return;
    }
    if (actividadNombre.length < 3 ||
        descripcion.text.trim().length < 3 ||
        responsable.text.trim().length < 2 ||
        importe == null ||
        importe <= 0) {
      _mensaje('Completa todos los datos y escribe un monto válido.');
      actividadLibre.dispose();
      descripcion.dispose();
      responsable.dispose();
      monto.dispose();
      return;
    }
    if (descripcionFinal.length > 1000) {
      _mensaje('Reduce el motivo o selecciona menos nombres de cumpleañeros.');
      actividadLibre.dispose();
      descripcion.dispose();
      responsable.dispose();
      monto.dispose();
      return;
    }
    setState(() => _guardando = true);
    try {
      await _db.rpc(
        'coral_tesoreria_solicitar_anticipo_actividad',
        params: {
          'p_cargo_id': widget.cargoId,
          'p_calendario_actividad_id': calendarioActividadId,
          'p_actividad_nombre': actividadNombre,
          'p_descripcion': descripcionFinal,
          'p_beneficiario': responsable.text.trim(),
          'p_monto': importe,
        },
      );
      await _cargar();
      _mensaje('Solicitud enviada a Tesorería.');
    } catch (error) {
      _mensaje('No se pudo enviar la solicitud: $error');
    } finally {
      actividadLibre.dispose();
      descripcion.dispose();
      responsable.dispose();
      monto.dispose();
      if (mounted) setState(() => _guardando = false);
    }
  }

  Future<String?> _subirComprobante(
    XFile? archivo,
    String solicitudId,
    String carpeta,
  ) async {
    if (archivo == null) return null;
    final extension = archivo.name.split('.').last.toLowerCase();
    final contentType = switch (extension) {
      'jpg' || 'jpeg' => 'image/jpeg',
      'png' => 'image/png',
      'webp' => 'image/webp',
      _ => null,
    };
    if (contentType == null) throw Exception('Usa una imagen JPG, PNG o WEBP.');
    final path = '${widget.organizacionId}/anticipos/$solicitudId/$carpeta/${DateTime.now().microsecondsSinceEpoch}_${Random.secure().nextInt(1000000000)}.$extension';
    await _db.storage.from('tesoreria_comprobantes').uploadBinary(
          path,
          await archivo.readAsBytes(),
          fileOptions: FileOptions(contentType: contentType),
        );
    return path;
  }

  Future<void> _registrarGasto(Map<String, dynamic> solicitud) async {
    final descripcion = TextEditingController();
    final monto = TextEditingController();
    var formaPago = 'efectivo';
    XFile? comprobante;
    final guardar = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, refrescar) => AlertDialog(
          title: const Text('Añadir gasto rendido'),
          content: SizedBox(
            width: 460,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: descripcion,
                    maxLength: 500,
                    minLines: 2,
                    maxLines: 4,
                    decoration: const InputDecoration(labelText: '¿Qué se pagó?'),
                  ),
                  TextField(
                    controller: monto,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(labelText: 'Monto', prefixText: 'Bs '),
                  ),
                  const SizedBox(height: 12),
                  SegmentedButton<String>(
                    segments: const [
                      ButtonSegment(value: 'efectivo', label: Text('Efectivo')),
                      ButtonSegment(value: 'qr', label: Text('QR')),
                    ],
                    selected: {formaPago},
                    onSelectionChanged: (value) => refrescar(() => formaPago = value.first),
                  ),
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    onPressed: () async {
                      final archivo = await ImagePicker().pickImage(source: ImageSource.gallery, imageQuality: 85);
                      if (archivo != null) refrescar(() => comprobante = archivo);
                    },
                    icon: const Icon(Icons.attach_file),
                    label: Text(comprobante?.name ?? (formaPago == 'qr' ? 'Adjuntar comprobante QR' : 'Adjuntar recibo (opcional)')),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancelar')),
            FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('Guardar gasto')),
          ],
        ),
      ),
    );
    if (guardar != true) {
      descripcion.dispose();
      monto.dispose();
      return;
    }
    final importe = double.tryParse(monto.text.trim().replaceAll(',', '.'));
    if (descripcion.text.trim().length < 3 || importe == null || importe <= 0) {
      _mensaje('Completa el detalle del gasto y un monto válido.');
      descripcion.dispose();
      monto.dispose();
      return;
    }
    if (formaPago == 'qr' && comprobante == null) {
      _mensaje('Adjunta el comprobante QR.');
      descripcion.dispose();
      monto.dispose();
      return;
    }
    setState(() => _guardando = true);
    String? path;
    try {
      path = await _subirComprobante(comprobante, solicitud['id'].toString(), 'gastos');
      await _db.rpc(
        'coral_tesoreria_anticipo_registrar_gasto',
        params: {
          'p_solicitud_id': solicitud['id'],
          'p_descripcion': descripcion.text.trim(),
          'p_monto': importe,
          'p_forma_pago': formaPago,
          'p_comprobante_path': path,
          'p_fecha': DateTime.now().toIso8601String().substring(0, 10),
        },
      );
      await _cargar();
      _mensaje('Gasto agregado a la rendición.');
    } catch (error) {
      if (path != null) {
        try {
          await _db.storage.from('tesoreria_comprobantes').remove([path]);
        } catch (_) {}
      }
      _mensaje('No se pudo guardar el gasto: $error');
    } finally {
      descripcion.dispose();
      monto.dispose();
      if (mounted) setState(() => _guardando = false);
    }
  }

  Future<void> _reportarDevolucion(Map<String, dynamic> solicitud) async {
    final monto = TextEditingController();
    var formaPago = 'efectivo';
    XFile? comprobante;
    final guardar = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, refrescar) => AlertDialog(
          title: const Text('Reportar devolución a Tesorería'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: monto,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(labelText: 'Monto devuelto', prefixText: 'Bs '),
              ),
              const SizedBox(height: 12),
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(value: 'efectivo', label: Text('Efectivo')),
                  ButtonSegment(value: 'qr', label: Text('QR')),
                ],
                selected: {formaPago},
                onSelectionChanged: (value) => refrescar(() => formaPago = value.first),
              ),
              if (formaPago == 'qr')
                OutlinedButton.icon(
                  onPressed: () async {
                    final archivo = await ImagePicker().pickImage(source: ImageSource.gallery, imageQuality: 85);
                    if (archivo != null) refrescar(() => comprobante = archivo);
                  },
                  icon: const Icon(Icons.attach_file),
                  label: Text(comprobante?.name ?? 'Adjuntar comprobante de devolución'),
                ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancelar')),
            FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('Enviar a Tesorería')),
          ],
        ),
      ),
    );
    if (guardar != true) {
      monto.dispose();
      return;
    }
    final importe = double.tryParse(monto.text.trim().replaceAll(',', '.'));
    if (importe == null || importe <= 0) {
      _mensaje('Escribe un monto válido.');
      monto.dispose();
      return;
    }
    if (formaPago == 'qr' && comprobante == null) {
      _mensaje('Adjunta el comprobante QR.');
      monto.dispose();
      return;
    }
    setState(() => _guardando = true);
    String? path;
    try {
      path = await _subirComprobante(comprobante, solicitud['id'].toString(), 'devoluciones');
      await _db.rpc(
        'coral_tesoreria_anticipo_reportar_devolucion',
        params: {
          'p_solicitud_id': solicitud['id'],
          'p_monto': importe,
          'p_forma_pago': formaPago,
          'p_comprobante_path': path,
        },
      );
      await _cargar();
      _mensaje('Devolución reportada; Tesorería debe confirmar la recepción.');
    } catch (error) {
      if (path != null) {
        try {
          await _db.storage.from('tesoreria_comprobantes').remove([path]);
        } catch (_) {}
      }
      _mensaje('No se pudo reportar la devolución: $error');
    } finally {
      monto.dispose();
      if (mounted) setState(() => _guardando = false);
    }
  }

  Future<void> _verComprobante(String? path, String titulo) async {
    if (path == null || path.isEmpty) return;
    try {
      final url = await _db.storage
          .from('tesoreria_comprobantes')
          .createSignedUrl(path, 3600);
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text(titulo),
          content: SizedBox(width: 480, child: Image.network(url, fit: BoxFit.contain)),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Cerrar')),
          ],
        ),
      );
    } catch (error) {
      _mensaje('No se pudo abrir el comprobante: $error');
    }
  }

  void _mensaje(String mensaje) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(mensaje)));
  }

  @override
  Widget build(BuildContext context) {
    if (_cargando) return const Scaffold(body: Center(child: CircularProgressIndicator()));
    if (_error != null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Solicitar fondos a Tesorería')),
        body: Center(child: Padding(padding: const EdgeInsets.all(24), child: Text(_error!, textAlign: TextAlign.center))),
      );
    }
    return Scaffold(
      appBar: AppBar(title: const Text('Solicitar fondos a Tesorería')),
      body: RefreshIndicator(
        onRefresh: _cargar,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(16),
          children: [
            Card(
              child: ListTile(
                leading: const Icon(Icons.account_balance_wallet_outlined),
                title: Text(_cargoNombre),
                subtitle: const Text(
                  'Elige la actividad compartida. Después podrás ver si Tesorería entregó efectivo o QR, registrar gastos y devolver sobrantes.',
                ),
              ),
            ),
            const SizedBox(height: 8),
            FilledButton.icon(
              onPressed: _guardando ? null : _crearSolicitud,
              icon: const Icon(Icons.request_quote_outlined),
              label: const Text('Solicitar fondos a Tesorería'),
            ),
            const SizedBox(height: 16),
            Text('Solicitudes a Tesorería', style: Theme.of(context).textTheme.titleLarge),
            if (_solicitudes.isEmpty)
              const Card(child: Padding(padding: EdgeInsets.all(16), child: Text('Todavía no hay solicitudes de anticipo.'))),
            ..._solicitudes.map((solicitud) {
              final id = solicitud['id'].toString();
              final gastos = _gastos[id] ?? const <Map<String, dynamic>>[];
              final devoluciones = _devoluciones[id] ?? const <Map<String, dynamic>>[];
              final gastado = gastos.fold<double>(0, (total, item) => total + _monto(item['monto']));
              final devuelto = devoluciones.where((item) => item['estado'] == 'confirmada').fold<double>(0, (total, item) => total + _monto(item['monto']));
              final pendienteDevolucion = devoluciones.where((item) => item['estado'] == 'pendiente').fold<double>(0, (total, item) => total + _monto(item['monto']));
              final entregado = solicitud['estado'] == 'pagado';
              final saldo = (_monto(solicitud['monto']) - gastado - devuelto - pendienteDevolucion).clamp(0, double.infinity).toDouble();
              return Card(
                child: ExpansionTile(
                  leading: Icon(entregado ? Icons.account_balance_wallet : Icons.hourglass_top),
                  title: Text('${solicitud['actividad_nombre']} · ${_dinero(_monto(solicitud['monto']))}'),
                  subtitle: Text('${_estado(solicitud)}\n${solicitud['descripcion']}'),
                  childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  children: [
                    if (solicitud['nota_aprobacion']?.toString().trim().isNotEmpty == true)
                      _linea('Nota de Tesorería', solicitud['nota_aprobacion'].toString()),
                    if (entregado) ...[
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Padding(
                          padding: const EdgeInsets.only(top: 8, bottom: 4),
                          child: Text(
                            'Entrega registrada por Tesorería',
                            style: Theme.of(context).textTheme.titleSmall,
                          ),
                        ),
                      ),
                      _linea('Fondos entregados', _dinero(_monto(solicitud['monto']))),
                      _linea(
                        'Forma de entrega',
                        solicitud['forma_entrega'] == 'qr' ? 'QR' : 'Efectivo',
                      ),
                      _linea('Entregado el', _fecha(solicitud['pagada_en'])),
                      if (solicitud['referencia_entrega']?.toString().isNotEmpty == true)
                        _linea('Referencia', solicitud['referencia_entrega'].toString()),
                      if (solicitud['comprobante_entrega_path']?.toString().isNotEmpty == true)
                        Align(
                          alignment: Alignment.centerLeft,
                          child: TextButton.icon(
                            onPressed: () => _verComprobante(
                              solicitud['comprobante_entrega_path']?.toString(),
                              'Comprobante de entrega del anticipo',
                            ),
                            icon: const Icon(Icons.image_outlined),
                            label: const Text('Ver comprobante de entrega'),
                          ),
                        ),
                      _linea('Gastos registrados', _dinero(gastado)),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Padding(
                          padding: const EdgeInsets.only(top: 8, bottom: 4),
                          child: Text(
                            'Rendición y devolución de sobrantes',
                            style: Theme.of(context).textTheme.titleSmall,
                          ),
                        ),
                      ),
                      _linea('Devolución confirmada', _dinero(devuelto)),
                      _linea('Devolución por confirmar', _dinero(pendienteDevolucion)),
                      _linea('Saldo por rendir o devolver', _dinero(saldo)),
                      ...gastos.map((gasto) => ListTile(
                            contentPadding: EdgeInsets.zero,
                            leading: const Icon(Icons.receipt_long_outlined),
                            title: Text('${gasto['descripcion']} · ${_dinero(_monto(gasto['monto']))}'),
                            subtitle: Text('${_fecha(gasto['fecha'])} · ${gasto['forma_pago'] == 'qr' ? 'QR' : 'Efectivo'}'),
                            trailing: gasto['comprobante_path']?.toString().isNotEmpty == true
                                ? IconButton(
                                    tooltip: 'Ver comprobante del gasto',
                                    onPressed: () => _verComprobante(gasto['comprobante_path']?.toString(), 'Comprobante del gasto'),
                                    icon: const Icon(Icons.image_outlined),
                                  )
                                : null,
                          )),
                      ...devoluciones.map((devolucion) => ListTile(
                            contentPadding: EdgeInsets.zero,
                            leading: Icon(devolucion['estado'] == 'confirmada' ? Icons.check_circle_outline : Icons.pending_outlined),
                            title: Text('Devolución ${_dinero(_monto(devolucion['monto']))}'),
                            subtitle: Text('${devolucion['forma_pago'] == 'qr' ? 'QR' : 'Efectivo'} · ${devolucion['estado'] == 'confirmada' ? 'Confirmada por Tesorería' : 'Esperando confirmación de Tesorería'}'),
                            trailing: devolucion['comprobante_path']?.toString().isNotEmpty == true
                                ? IconButton(
                                    tooltip: 'Ver comprobante de devolución',
                                    onPressed: () => _verComprobante(devolucion['comprobante_path']?.toString(), 'Comprobante de devolución'),
                                    icon: const Icon(Icons.image_outlined),
                                  )
                                : null,
                          )),
                      if (saldo > 0.009) ...[
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            OutlinedButton.icon(
                              onPressed: _guardando ? null : () => _registrarGasto(solicitud),
                              icon: const Icon(Icons.add_card_outlined),
                              label: const Text('Añadir gasto'),
                            ),
                            OutlinedButton.icon(
                              onPressed: _guardando ? null : () => _reportarDevolucion(solicitud),
                              icon: const Icon(Icons.keyboard_return_outlined),
                              label: const Text('Devolver sobrante'),
                            ),
                          ],
                        ),
                      ],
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

  Widget _linea(String label, String value) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Align(alignment: Alignment.centerLeft, child: Text('$label: $value')),
      );
}
