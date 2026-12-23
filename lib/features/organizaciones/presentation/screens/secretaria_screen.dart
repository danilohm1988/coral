import 'dart:math';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:file_picker/file_picker.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../core/utils/pdf_web_download_stub.dart'
    if (dart.library.js_interop) '../../../../core/utils/pdf_web_download_web.dart'
    as pdf_export;

class SecretariaScreen extends StatefulWidget {
  final String organizacionId;
  const SecretariaScreen({super.key, required this.organizacionId});

  @override
  State<SecretariaScreen> createState() => _SecretariaScreenState();
}

class _SecretariaScreenState extends State<SecretariaScreen> {
  final _db = Supabase.instance.client;
  bool _cargando = true;
  bool _guardando = false;
  bool _puedeEditar = false;
  bool _puedeAprobar = false;
  String? _error;
  List<Map<String, dynamic>> _actas = [];
  List<Map<String, dynamic>> _acuerdos = [];
  List<Map<String, dynamic>> _adjuntos = [];
  List<Map<String, dynamic>> _historial = [];
  List<Map<String, dynamic>> _directiva = [];
  List<Map<String, dynamic>> _informesCargos = [];

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  String _fecha(Object? value) {
    final date = DateTime.tryParse(value?.toString() ?? '');
    if (date == null) return 'Sin fecha';
    return '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year}';
  }

  TimeOfDay? _hora(Object? value) {
    final partes = value?.toString().split(':') ?? const <String>[];
    if (partes.length < 2) return null;
    final h = int.tryParse(partes[0]);
    final m = int.tryParse(partes[1]);
    if (h == null || m == null || h < 0 || h > 23 || m < 0 || m > 59) {
      return null;
    }
    return TimeOfDay(hour: h, minute: m);
  }

  String _horaTexto(TimeOfDay? value) => value == null
      ? 'Seleccionar hora'
      : '${value.hour.toString().padLeft(2, '0')}:${value.minute.toString().padLeft(2, '0')}';

  String _horaSql(TimeOfDay value) =>
      '${value.hour.toString().padLeft(2, '0')}:${value.minute.toString().padLeft(2, '0')}:00';

  Future<void> _cargar() async {
    setState(() {
      _cargando = true;
      _error = null;
    });
    try {
      final puedeVer =
          await _db.rpc(
                'coral_puede_ver_secretaria',
                params: {'p_organizacion_id': widget.organizacionId},
              )
              as bool;
      final puedeEditar =
          await _db.rpc(
                'coral_puede_gestionar_secretaria',
                params: {'p_organizacion_id': widget.organizacionId},
              )
              as bool;
      final puedeAprobar =
          await _db.rpc(
                'coral_es_lider_org',
                params: {'p_organizacion_id': widget.organizacionId},
              )
              as bool;
      final directiva = List<Map<String, dynamic>>.from(
        await _db.rpc(
              'coral_secretaria_lista_directiva',
              params: {'p_organizacion_id': widget.organizacionId},
            )
            as List,
      );
      if (!puedeVer) {
        throw Exception('Solo Secretaría y el liderazgo pueden ver las actas.');
      }
      final rows = await _db
          .from('organizacion_actas')
          .select(
            'id, titulo, fecha_reunion, lugar, asistentes, desarrollo, orden_dia, hora_inicio, hora_fin, fecha_consenso, estado, creado_por, actualizado_por, aprobado_por, aprobado_en, created_at, updated_at',
          )
          .eq('organizacion_id', widget.organizacionId)
          .order('fecha_reunion', ascending: false)
          .order('created_at', ascending: false);
      final actas = List<Map<String, dynamic>>.from(rows);
      final ids = actas.map((a) => a['id'].toString()).toList();
      var acuerdos = <Map<String, dynamic>>[];
      var adjuntos = <Map<String, dynamic>>[];
      var historial = <Map<String, dynamic>>[];
      var informesCargos = <Map<String, dynamic>>[];
      if (ids.isNotEmpty) {
        acuerdos = List<Map<String, dynamic>>.from(
          await _db
              .from('organizacion_acta_acuerdos')
              .select(
                'id, acta_id, descripcion, responsable, fecha_limite, estado, created_at',
              )
              .eq('organizacion_id', widget.organizacionId)
              .order('fecha_limite'),
        );
        adjuntos = List<Map<String, dynamic>>.from(
          await _db
              .from('organizacion_acta_adjuntos')
              .select(
                'id, acta_id, nombre_archivo, storage_path, mime_type, subido_por, created_at',
              )
              .eq('organizacion_id', widget.organizacionId)
              .order('created_at'),
        );
        historial = List<Map<String, dynamic>>.from(
          await _db
              .from('organizacion_actas_historial')
              .select(
                'id, acta_id, accion, antes, despues, actor_id, ocurrido_en',
              )
              .eq('organizacion_id', widget.organizacionId)
              .order('ocurrido_en', ascending: false)
              .limit(80),
        );
        informesCargos = List<Map<String, dynamic>>.from(
          await _db
              .from('organizacion_acta_informes_cargos')
              .select('id, acta_id, cargo_id, cargo_nombre, responsable_nombre, contenido, enviado_en')
              .eq('organizacion_id', widget.organizacionId)
              .order('enviado_en'),
        );
      }
      if (!mounted) return;
      setState(() {
        _actas = actas;
        _acuerdos = acuerdos;
        _adjuntos = adjuntos;
        _historial = historial;
        _informesCargos = informesCargos;
        _directiva = directiva;
        _puedeEditar = puedeEditar;
        _puedeAprobar = puedeAprobar;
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

  Future<void> _editarActa([Map<String, dynamic>? acta]) async {
    if (!_puedeEditar) return;
    final titulo = TextEditingController(
      text: acta?['titulo']?.toString() ?? '',
    );
    final lugar = TextEditingController(text: acta?['lugar']?.toString() ?? '');
    final asistentesGuardados = (acta?['asistentes']?.toString() ?? '')
        .split('\n')
        .map((linea) => linea.trim())
        .where((linea) => linea.isNotEmpty)
        .toSet();
    String etiqueta(Map<String, dynamic> cargo) =>
        '${cargo['cargo_nombre']} — ${cargo['persona_nombre']}';
    final directivaOcupada = _directiva
        .where((cargo) => cargo['miembro_id'] != null)
        .toList();
    final asistentesDirectiva = directivaOcupada
        .where((cargo) => asistentesGuardados.contains(etiqueta(cargo)))
        .map((cargo) => cargo['cargo_id'].toString())
        .toSet();
    final asistentesOtros = TextEditingController(
      text: asistentesGuardados
          .where(
            (linea) =>
                !directivaOcupada.any((cargo) => etiqueta(cargo) == linea),
          )
          .join('\n'),
    );
    final desarrollo = TextEditingController(
      text: acta?['desarrollo']?.toString() ?? '',
    );
    String ordenInicial() {
      final existente = acta?['orden_dia']?.toString().trim() ?? '';
      if (existente.isNotEmpty) return existente;
      final cargos = _directiva.map((cargo) {
        final nombre = cargo['cargo_nombre']?.toString() ?? 'Cargo';
        final persona = cargo['persona_nombre']?.toString() ?? 'Vacante';
        return '- Informe mensual de $nombre (${persona.trim().isEmpty ? 'Vacante' : persona})';
      }).toList();
      return [
        '1. Apertura y oración',
        '2. Lectura y aprobación del acta anterior',
        '3. Informes mensuales de la mesa directiva y encargados',
        ...cargos,
        '${cargos.length + 4}. Acuerdos, tareas y fecha de próxima reunión',
        '${cargos.length + 5}. Cierre',
      ].join('\n');
    }
    final ordenDia = TextEditingController(text: ordenInicial());
    var fecha =
        DateTime.tryParse(acta?['fecha_reunion']?.toString() ?? '') ??
        DateTime.now();
    var fechaConsenso = DateTime.tryParse(acta?['fecha_consenso']?.toString() ?? '');
    var horaInicio = _hora(acta?['hora_inicio']);
    var horaFin = _hora(acta?['hora_fin']);
    final guardar = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, refresh) => AlertDialog(
          title: Text(acta == null ? 'Nueva acta' : 'Editar borrador'),
          content: SizedBox(
            width: 560,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: titulo,
                    maxLength: 180,
                    decoration: const InputDecoration(
                      labelText: 'Nombre de la reunión',
                    ),
                  ),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Fecha'),
                    subtitle: Text(_fecha(fecha.toIso8601String())),
                    trailing: const Icon(Icons.calendar_month_outlined),
                    onTap: () async {
                      final elegida = await showDatePicker(
                        context: context,
                        initialDate: fecha,
                        firstDate: DateTime(2000),
                        lastDate: DateTime.now().add(const Duration(days: 365)),
                      );
                      if (elegida != null) refresh(() => fecha = elegida);
                    },
                  ),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Hora de inicio'),
                    subtitle: Text(_horaTexto(horaInicio)),
                    trailing: const Icon(Icons.access_time_outlined),
                    onTap: () async {
                      final elegida = await showTimePicker(
                        context: context,
                        initialTime: horaInicio ?? const TimeOfDay(hour: 19, minute: 0),
                      );
                      if (elegida != null) refresh(() => horaInicio = elegida);
                    },
                  ),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Hora de finalización'),
                    subtitle: Text(_horaTexto(horaFin)),
                    trailing: const Icon(Icons.access_time_filled_outlined),
                    onTap: () async {
                      final elegida = await showTimePicker(
                        context: context,
                        initialTime: horaFin ?? const TimeOfDay(hour: 21, minute: 0),
                      );
                      if (elegida != null) refresh(() => horaFin = elegida);
                    },
                  ),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Fecha de consenso con la directiva (opcional)'),
                    subtitle: Text(fechaConsenso == null
                        ? 'Sin fecha programada'
                        : _fecha(fechaConsenso!.toIso8601String())),
                    trailing: const Icon(Icons.groups_2_outlined),
                    onTap: () async {
                      final elegida = await showDatePicker(
                        context: context,
                        initialDate: fechaConsenso ?? fecha,
                        firstDate: DateTime.now(),
                        lastDate: DateTime.now().add(const Duration(days: 3650)),
                      );
                      if (elegida != null) refresh(() => fechaConsenso = elegida);
                    },
                  ),
                  TextField(
                    controller: lugar,
                    maxLength: 180,
                    decoration: const InputDecoration(
                      labelText: 'Lugar (opcional)',
                    ),
                  ),
                  if (directivaOcupada.isNotEmpty) ...[
                    const Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        'Asistencia de la directiva',
                        style: TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ),
                    const Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        'Marca el cargo y nombre de cada persona presente.',
                      ),
                    ),
                    ...directivaOcupada.map(
                      (cargo) => CheckboxListTile(
                        contentPadding: EdgeInsets.zero,
                        value: asistentesDirectiva.contains(
                          cargo['cargo_id'].toString(),
                        ),
                        title: Text(cargo['cargo_nombre'].toString()),
                        subtitle: Text(cargo['persona_nombre'].toString()),
                        onChanged: (marcado) => refresh(() {
                          final id = cargo['cargo_id'].toString();
                          if (marcado == true) {
                            asistentesDirectiva.add(id);
                          } else {
                            asistentesDirectiva.remove(id);
                          }
                        }),
                      ),
                    ),
                  ],
                  TextField(
                    controller: asistentesOtros,
                    minLines: 2,
                    maxLines: 6,
                    maxLength: 12000,
                    decoration: const InputDecoration(
                      labelText: 'Otros asistentes',
                      hintText:
                          'Personas invitadas o asistentes externos, uno por línea.',
                    ),
                  ),
                  TextField(
                    controller: ordenDia,
                    minLines: 5,
                    maxLines: 16,
                    maxLength: 20000,
                    decoration: const InputDecoration(
                      labelText: 'Orden del día',
                      helperText: 'Incluye automáticamente todos los cargos. Puedes ajustar los puntos para esta reunión.',
                      alignLabelWithHint: true,
                    ),
                  ),
                  TextField(
                    controller: desarrollo,
                    minLines: 5,
                    maxLines: 12,
                    maxLength: 30000,
                    decoration: const InputDecoration(
                      labelText: 'Temas tratados y desarrollo',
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
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Guardar borrador'),
            ),
          ],
        ),
      ),
    );
    if (guardar != true) {
      titulo.dispose();
      lugar.dispose();
      asistentesOtros.dispose();
      desarrollo.dispose();
      ordenDia.dispose();
      return;
    }
    if (titulo.text.trim().length < 3 ||
        ordenDia.text.trim().isEmpty ||
        horaInicio == null ||
        horaFin == null) {
      _mensaje('Completa el nombre, orden del día y las dos horas.');
      titulo.dispose();
      lugar.dispose();
      asistentesOtros.dispose();
      desarrollo.dispose();
      ordenDia.dispose();
      return;
    }
    final minutosInicio = horaInicio!.hour * 60 + horaInicio!.minute;
    final minutosFin = horaFin!.hour * 60 + horaFin!.minute;
    if (minutosFin <= minutosInicio) {
      _mensaje('La hora de finalización debe ser posterior a la hora de inicio.');
      titulo.dispose();
      lugar.dispose();
      asistentesOtros.dispose();
      desarrollo.dispose();
      ordenDia.dispose();
      return;
    }
    final uid = _db.auth.currentUser?.id;
    if (uid == null) {
      titulo.dispose();
      lugar.dispose();
      asistentesOtros.dispose();
      desarrollo.dispose();
      ordenDia.dispose();
      return;
    }
    setState(() => _guardando = true);
    try {
      final data = {
        'titulo': titulo.text.trim(),
        'fecha_reunion':
            '${fecha.year.toString().padLeft(4, '0')}-${fecha.month.toString().padLeft(2, '0')}-${fecha.day.toString().padLeft(2, '0')}',
        'lugar': lugar.text.trim().isEmpty ? null : lugar.text.trim(),
        'hora_inicio': _horaSql(horaInicio!),
        'hora_fin': _horaSql(horaFin!),
        'fecha_consenso': fechaConsenso == null
            ? null
            : '${fechaConsenso!.year.toString().padLeft(4, '0')}-${fechaConsenso!.month.toString().padLeft(2, '0')}-${fechaConsenso!.day.toString().padLeft(2, '0')}',
        'asistentes': [
          ...directivaOcupada
              .where(
                (cargo) =>
                    asistentesDirectiva.contains(cargo['cargo_id'].toString()),
              )
              .map(etiqueta),
          ...asistentesOtros.text
              .split('\n')
              .map((linea) => linea.trim())
              .where((linea) => linea.isNotEmpty),
        ].join('\n'),
        'desarrollo': desarrollo.text.trim(),
        'orden_dia': ordenDia.text.trim(),
        'actualizado_por': uid,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      };
      if (acta == null) {
        await _db.from('organizacion_actas').insert({
          ...data,
          'organizacion_id': widget.organizacionId,
          'creado_por': uid,
        });
      } else {
        await _db
            .from('organizacion_actas')
            .update(data)
            .eq('id', acta['id'].toString());
      }
      await _cargar();
      _mensaje('Acta guardada como borrador.');
    } catch (e) {
      _mensaje('No se pudo guardar el acta: $e');
    } finally {
      titulo.dispose();
      lugar.dispose();
      asistentesOtros.dispose();
      desarrollo.dispose();
      ordenDia.dispose();
      if (mounted) setState(() => _guardando = false);
    }
  }

  Future<void> _adjuntarArchivo(Map<String, dynamic> acta) async {
    FilePickerResult? seleccionado;
    try {
      seleccionado = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['pdf', 'jpg', 'jpeg', 'png', 'webp'],
        withData: true,
      );
    } catch (e) {
      _mensaje(
        'No se pudo abrir el selector de archivos. Cierra y vuelve a ejecutar '
        'la aplicación; si continúa, comparte el error completo de la consola. '
        'Detalle: $e',
      );
      return;
    }
    if (seleccionado == null || seleccionado.files.isEmpty) return;
    final archivo = seleccionado.files.first;
    final ext = archivo.extension?.toLowerCase() ?? '';
    final mime = switch (ext) {
      'pdf' => 'application/pdf',
      'jpg' || 'jpeg' => 'image/jpeg',
      'png' => 'image/png',
      'webp' => 'image/webp',
      _ => null,
    };
    final bytes = archivo.bytes;
    if (mime == null || bytes == null) {
      _mensaje('No se pudo leer el archivo. Usa PDF, JPG, PNG o WEBP.');
      return;
    }
    if (bytes.lengthInBytes > 15 * 1024 * 1024) {
      _mensaje('El anexo no puede superar 15 MB.');
      return;
    }
    final uid = _db.auth.currentUser?.id;
    if (uid == null) return;
    final path =
        '${widget.organizacionId}/${acta['id']}/${DateTime.now().microsecondsSinceEpoch}_${Random.secure().nextInt(1000000000)}.$ext';
    setState(() => _guardando = true);
    try {
      await _db.storage
          .from('coral_actas')
          .uploadBinary(
            path,
            bytes,
            fileOptions: FileOptions(contentType: mime),
          );
      await _db.from('organizacion_acta_adjuntos').insert({
        'acta_id': acta['id'],
        'organizacion_id': widget.organizacionId,
        'nombre_archivo': archivo.name,
        'storage_path': path,
        'mime_type': mime,
        'subido_por': uid,
      });
      await _cargar();
      _mensaje('Anexo añadido al acta.');
    } catch (e) {
      try {
        await _db.storage.from('coral_actas').remove([path]);
      } catch (_) {}
      _mensaje('No se pudo añadir el anexo: $e');
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  Future<void> _adjuntarInformeTesoreria(Map<String, dynamic> acta) async {
    final hoy = DateTime.now();
    final periodo = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2000),
      lastDate: hoy,
      initialDateRange: DateTimeRange(
        start: DateTime(hoy.year, hoy.month, 1),
        end: DateTime(hoy.year, hoy.month, hoy.day),
      ),
      helpText: 'Selecciona el período económico que se adjuntará',
      saveText: 'Adjuntar informe',
    );
    if (periodo == null) return;
    final uid = _db.auth.currentUser?.id;
    if (uid == null) return;
    setState(() => _guardando = true);
    String? path;
    try {
      final filas = await _db.rpc(
        'coral_secretaria_resumen_economico',
        params: {
          'p_organizacion_id': widget.organizacionId,
          'p_fecha_inicio':
              '${periodo.start.year.toString().padLeft(4, '0')}-${periodo.start.month.toString().padLeft(2, '0')}-${periodo.start.day.toString().padLeft(2, '0')}',
          'p_fecha_fin':
              '${periodo.end.year.toString().padLeft(4, '0')}-${periodo.end.month.toString().padLeft(2, '0')}-${periodo.end.day.toString().padLeft(2, '0')}',
        },
      );
      if ((filas as List).isEmpty) {
        throw Exception('Tesorería no devolvió el resumen del período.');
      }
      final resumen = Map<String, dynamic>.from(filas.first as Map);
      double valor(String columna) =>
          (resumen[columna] as num?)?.toDouble() ?? 0;
      final ingresoEfectivo = valor('ingresos_efectivo');
      final egresoEfectivo = valor('egresos_efectivo');
      final ingresoQr = valor('ingresos_qr');
      final egresoQr = valor('egresos_qr');
      final saldoAnteriorEfectivo = valor('saldo_anterior_efectivo');
      final saldoAnteriorQr = valor('saldo_anterior_qr');
      final saldoCierreEfectivo = valor('saldo_cierre_efectivo');
      final saldoCierreQr = valor('saldo_cierre_qr');
      String dinero(double n) => 'Bs ${n.toStringAsFixed(2)}';
      final fontRegular = await PdfGoogleFonts.notoSansRegular();
      final fontBold = await PdfGoogleFonts.notoSansBold();
      final doc = pw.Document(
        theme: pw.ThemeData.withFont(base: fontRegular, bold: fontBold),
      );
      doc.addPage(
        pw.MultiPage(
          pageFormat: PdfPageFormat.a4,
          build: (context) => [
            pw.Text(
              'Anexo económico para acta',
              style: pw.TextStyle(fontSize: 21, fontWeight: pw.FontWeight.bold),
            ),
            pw.SizedBox(height: 8),
            pw.Text(
              'Período: ${_fecha(periodo.start.toIso8601String())} al ${_fecha(periodo.end.toIso8601String())}',
            ),
            pw.Text(
              'Acta: ${acta['titulo']} · Reunión del ${_fecha(acta['fecha_reunion'])}',
            ),
            pw.SizedBox(height: 18),
            pw.TableHelper.fromTextArray(
              headers: const ['Concepto', 'Efectivo', 'QR', 'Total'],
              data: [
                [
                  'Saldo anterior',
                  dinero(saldoAnteriorEfectivo),
                  dinero(saldoAnteriorQr),
                  dinero(saldoAnteriorEfectivo + saldoAnteriorQr),
                ],
                [
                  'Ingresos del período',
                  dinero(ingresoEfectivo),
                  dinero(ingresoQr),
                  dinero(ingresoEfectivo + ingresoQr),
                ],
                [
                  'Egresos del período',
                  dinero(egresoEfectivo),
                  dinero(egresoQr),
                  dinero(egresoEfectivo + egresoQr),
                ],
                [
                  'Saldo al cierre / pasa al siguiente período',
                  dinero(saldoCierreEfectivo),
                  dinero(saldoCierreQr),
                  dinero(saldoCierreEfectivo + saldoCierreQr),
                ],
              ],
            ),
            pw.SizedBox(height: 16),
            pw.Text(
              'Este anexo presenta el resumen económico de Tesorería para incorporarlo al acta. El libro detallado y sus comprobantes permanecen en el módulo Tesorería.',
            ),
            pw.SizedBox(height: 42),
            pw.Row(
              children: [
                pw.Expanded(
                  child: pw.Column(
                    children: [
                      pw.Container(height: 1, color: PdfColors.black),
                      pw.SizedBox(height: 5),
                      pw.Text('Tesorera responsable'),
                    ],
                  ),
                ),
                pw.SizedBox(width: 36),
                pw.Expanded(
                  child: pw.Column(
                    children: [
                      pw.Container(height: 1, color: PdfColors.black),
                      pw.SizedBox(height: 5),
                      pw.Text('Secretaría'),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
      );
      final bytes = await doc.save();
      final inicio =
          '${periodo.start.year}${periodo.start.month.toString().padLeft(2, '0')}${periodo.start.day.toString().padLeft(2, '0')}';
      final fin =
          '${periodo.end.year}${periodo.end.month.toString().padLeft(2, '0')}${periodo.end.day.toString().padLeft(2, '0')}';
      final filename = 'informe_tesoreria_${inicio}_$fin.pdf';
      path =
          '${widget.organizacionId}/${acta['id']}/${DateTime.now().microsecondsSinceEpoch}_${Random.secure().nextInt(1000000000)}.pdf';
      await _db.storage
          .from('coral_actas')
          .uploadBinary(
            path,
            bytes,
            fileOptions: const FileOptions(contentType: 'application/pdf'),
          );
      await _db.from('organizacion_acta_adjuntos').insert({
        'acta_id': acta['id'],
        'organizacion_id': widget.organizacionId,
        'nombre_archivo': filename,
        'storage_path': path,
        'mime_type': 'application/pdf',
        'subido_por': uid,
      });
      await _cargar();
      _mensaje('Informe económico adjuntado al acta.');
    } catch (e) {
      if (path != null) {
        try {
          await _db.storage.from('coral_actas').remove([path]);
        } catch (_) {}
      }
      _mensaje('No se pudo adjuntar el informe económico: $e');
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  Future<void> _abrirAdjunto(Map<String, dynamic> adjunto) async {
    try {
      final url = await _db.storage
          .from('coral_actas')
          .createSignedUrl(adjunto['storage_path'].toString(), 3600);
      await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    } catch (e) {
      _mensaje('No se pudo abrir el anexo: $e');
    }
  }

  Future<void> _aprobar(Map<String, dynamic> acta) async {
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Aprobar acta'),
        content: const Text(
          'El acta quedará archivada y ya no se podrá editar. Revisa asistentes, temas y acuerdos antes de aprobar.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Volver'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Aprobar y archivar'),
          ),
        ],
      ),
    );
    if (confirmar != true) return;
    setState(() => _guardando = true);
    try {
      await _db.rpc(
        'coral_secretaria_aprobar_acta',
        params: {'p_acta_id': acta['id']},
      );
      await _cargar();
      _mensaje('Acta aprobada y archivada.');
    } catch (e) {
      _mensaje('No se pudo aprobar: $e');
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  Future<void> _exportarPdf(Map<String, dynamic> acta) async {
    try {
      final acuerdos = _acuerdos
          .where((a) => a['acta_id'].toString() == acta['id'].toString())
          .toList();
      final informes = _informesCargos
          .where((i) => i['acta_id'].toString() == acta['id'].toString())
          .toList();
      final fontRegular = await PdfGoogleFonts.notoSansRegular();
      final fontBold = await PdfGoogleFonts.notoSansBold();
      final doc = pw.Document(
        theme: pw.ThemeData.withFont(base: fontRegular, bold: fontBold),
      );
      doc.addPage(
        pw.MultiPage(
          pageFormat: PdfPageFormat.a4,
          build: (context) => [
            pw.Text(
              'Acta de reunión',
              style: pw.TextStyle(fontSize: 22, fontWeight: pw.FontWeight.bold),
            ),
            pw.SizedBox(height: 8),
            pw.Text(
              acta['titulo'].toString(),
              style: pw.TextStyle(fontSize: 17, fontWeight: pw.FontWeight.bold),
            ),
            pw.Text(
              'Fecha: ${_fecha(acta['fecha_reunion'])} · Lugar: ${acta['lugar'] ?? 'No especificado'}',
            ),
            pw.Text(
              'Horario: ${acta['hora_inicio']?.toString().substring(0, 5) ?? 'Sin hora'} – ${acta['hora_fin']?.toString().substring(0, 5) ?? 'Sin hora'}',
            ),
            if (acta['fecha_consenso'] != null)
              pw.Text('Fecha de consenso directivo: ${_fecha(acta['fecha_consenso'])}'),
            pw.Text(
              'Estado: ${acta['estado'] == 'aprobada' ? 'Aprobada' : 'Borrador'}',
            ),
            pw.SizedBox(height: 14),
            pw.Text(
              'Asistentes',
              style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold),
            ),
            pw.Text(
              (acta['asistentes']?.toString().trim().isNotEmpty ?? false)
                  ? acta['asistentes'].toString()
                  : 'Sin asistentes registrados',
            ),
            pw.SizedBox(height: 12),
            pw.Text(
              'Orden del día',
              style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold),
            ),
            pw.Text(acta['orden_dia']?.toString() ?? ''),
            pw.SizedBox(height: 12),
            pw.Text(
              'Temas tratados y desarrollo',
              style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold),
            ),
            pw.Text(acta['desarrollo'].toString()),
            pw.SizedBox(height: 12),
            pw.Text(
              'Informes mensuales de los cargos',
              style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold),
            ),
            if (informes.isEmpty) pw.Text('No se recibieron informes antes de preparar esta acta.'),
            ...informes.expand((informe) => [
              pw.SizedBox(height: 6),
              pw.Text(
                '${informe['cargo_nombre']} — ${informe['responsable_nombre']}',
                style: pw.TextStyle(fontWeight: pw.FontWeight.bold),
              ),
              pw.Text(informe['contenido'].toString()),
            ]),
            pw.SizedBox(height: 12),
            pw.Text(
              'Acuerdos y seguimiento',
              style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold),
            ),
            if (acuerdos.isEmpty) pw.Text('No hay acuerdos registrados.'),
            if (acuerdos.isNotEmpty)
              pw.TableHelper.fromTextArray(
                headers: const [
                  'Acuerdo',
                  'Responsable',
                  'Fecha límite',
                  'Estado',
                ],
                data: acuerdos
                    .map(
                      (a) => [
                        a['descripcion'].toString(),
                        a['responsable'].toString(),
                        _fecha(a['fecha_limite']),
                        a['estado'] == 'completado'
                            ? 'Completado'
                            : 'Pendiente',
                      ],
                    )
                    .toList(),
              ),
            pw.SizedBox(height: 36),
            pw.Row(
              children: [
                pw.Expanded(
                  child: pw.Column(
                    children: [
                      pw.Container(height: 1, color: PdfColors.black),
                      pw.SizedBox(height: 5),
                      pw.Text('Secretaría'),
                    ],
                  ),
                ),
                pw.SizedBox(width: 36),
                pw.Expanded(
                  child: pw.Column(
                    children: [
                      pw.Container(height: 1, color: PdfColors.black),
                      pw.SizedBox(height: 5),
                      pw.Text('Líder'),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
      );
      final bytes = await doc.save();
      final name =
          'acta_${acta['fecha_reunion']}_${acta['id'].toString().substring(0, 8)}.pdf';
      if (kIsWeb) {
        pdf_export.downloadPdf(bytes, name);
      } else {
        await Printing.sharePdf(bytes: bytes, filename: name);
      }
    } catch (e) {
      _mensaje('No se pudo exportar el acta: $e');
    }
  }

  void _mensaje(String texto) {
    if (mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(texto)));
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_cargando) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (_error != null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Secretaría')),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(_error!, textAlign: TextAlign.center),
          ),
        ),
      );
    }
    return Scaffold(
      appBar: AppBar(title: const Text('Secretaría')),
      floatingActionButton: _puedeEditar
          ? FloatingActionButton.extended(
              onPressed: _guardando ? null : () => _editarActa(),
              icon: const Icon(Icons.note_add_outlined),
              label: const Text('Nueva acta'),
            )
          : null,
      body: RefreshIndicator(
        onRefresh: _cargar,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 100),
          children: [
            Card(
              child: ListTile(
                leading: const Icon(Icons.archive_outlined),
                title: Text('${_actas.length} actas archivadas o en borrador'),
                subtitle: const Text(
                  'Registra reuniones, tareas pendientes y documentos de respaldo.',
                ),
              ),
            ),
            Card(
              child: ListTile(
                leading: const Icon(Icons.checklist_outlined),
                title: const Text('Tareas pendientes'),
                subtitle: const Text(
                  'Asigna responsables, fechas límite y da seguimiento a cada compromiso.',
                ),
                trailing: const Icon(Icons.arrow_forward_ios, size: 18),
                onTap: () => context.push(
                  '/organizacion/${widget.organizacionId}/secretaria/tareas',
                ),
              ),
            ),
            if (_actas.isEmpty)
              const Card(
                child: Padding(
                  padding: EdgeInsets.all(18),
                  child: Text(
                    'Todavía no hay actas. Secretaría 1 o 2 puede crear la primera.',
                  ),
                ),
              ),
            ..._actas.map((acta) {
              final acuerdos = _acuerdos
                  .where(
                    (a) => a['acta_id'].toString() == acta['id'].toString(),
                  )
                  .toList();
              final adjuntos = _adjuntos
                  .where(
                    (a) => a['acta_id'].toString() == acta['id'].toString(),
                  )
                  .toList();
              final historial = _historial
                  .where(
                    (h) => h['acta_id'].toString() == acta['id'].toString(),
                  )
                  .toList();
              final informes = _informesCargos
                  .where((i) => i['acta_id'].toString() == acta['id'].toString())
                  .toList();
              final borrador = acta['estado'] == 'borrador';
              return Card(
                child: ExpansionTile(
                  leading: Icon(
                    borrador
                        ? Icons.edit_note_outlined
                        : Icons.task_alt_outlined,
                  ),
                  title: Text(acta['titulo'].toString()),
                  subtitle: Text(
                    '${_fecha(acta['fecha_reunion'])} · ${acta['hora_inicio']?.toString().substring(0, 5) ?? '--:--'}–${acta['hora_fin']?.toString().substring(0, 5) ?? '--:--'} · ${borrador ? 'Borrador' : 'Aprobada'}${acta['lugar'] == null ? '' : ' · ${acta['lugar']}'}',
                  ),
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          'Asistentes\n${acta['asistentes']?.toString().trim().isNotEmpty == true ? acta['asistentes'] : 'Sin asistentes registrados'}\n\nOrden del día\n${acta['orden_dia'] ?? 'Sin orden del día'}\n\nTemas tratados\n${acta['desarrollo']}${acta['fecha_consenso'] == null ? '' : '\n\nFecha de consenso con la directiva\n${_fecha(acta['fecha_consenso'])}'}',
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    const Padding(
                      padding: EdgeInsets.fromLTRB(16, 8, 16, 4),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Text('Tareas relacionadas con esta reunión'),
                      ),
                    ),
                    if (acuerdos.isEmpty)
                      const ListTile(
                        dense: true,
                        title: Text('Sin tareas vinculadas'),
                      ),
                    ...acuerdos.map(
                      (a) => ListTile(
                        leading: Icon(
                          a['estado'] == 'completado'
                              ? Icons.check_circle
                              : Icons.radio_button_unchecked,
                        ),
                        title: Text(a['descripcion'].toString()),
                        subtitle: Text(
                          'Responsable: ${a['responsable']} · Límite: ${_fecha(a['fecha_limite'])}',
                        ),
                      ),
                    ),
                    const Padding(
                      padding: EdgeInsets.fromLTRB(16, 8, 16, 4),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Text('Informes recibidos de los cargos'),
                      ),
                    ),
                    if (informes.isEmpty)
                      const ListTile(
                        dense: true,
                        title: Text('Todavía no hay informes enviados para esta reunión.'),
                      ),
                    ...informes.map(
                      (informe) => ExpansionTile(
                        leading: const Icon(Icons.summarize_outlined),
                        title: Text(informe['cargo_nombre'].toString()),
                        subtitle: Text('Responsable: ${informe['responsable_nombre']} · ${_fecha(informe['enviado_en'])}'),
                        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                        children: [
                          Align(alignment: Alignment.centerLeft, child: Text(informe['contenido'].toString())),
                        ],
                      ),
                    ),
                    const Padding(
                      padding: EdgeInsets.fromLTRB(16, 8, 16, 4),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          'Anexos: guarda junto al acta informes de Tesorería, listas, fotos u otros documentos de respaldo.',
                        ),
                      ),
                    ),
                    if (adjuntos.isEmpty)
                      const ListTile(
                        dense: true,
                        leading: Icon(Icons.attach_file),
                        title: Text('Sin anexos'),
                      ),
                    ...adjuntos.map(
                      (a) => ListTile(
                        leading: Icon(
                          a['mime_type'] == 'application/pdf'
                              ? Icons.picture_as_pdf_outlined
                              : Icons.image_outlined,
                        ),
                        title: Text(a['nombre_archivo'].toString()),
                        subtitle: Text('Añadido ${_fecha(a['created_at'])}'),
                        onTap: () => _abrirAdjunto(a),
                      ),
                    ),
                    if (borrador && _puedeEditar)
                      TextButton.icon(
                        onPressed: _guardando
                            ? null
                            : () => _adjuntarArchivo(acta),
                        icon: const Icon(Icons.attach_file_outlined),
                        label: const Text('Adjuntar PDF o imagen'),
                      ),
                    if (borrador && _puedeEditar)
                      TextButton.icon(
                        onPressed: _guardando
                            ? null
                            : () => _adjuntarInformeTesoreria(acta),
                        icon: const Icon(Icons.account_balance_wallet_outlined),
                        label: const Text('Adjuntar informe de Tesorería'),
                      ),
                    if (historial.isNotEmpty)
                      ExpansionTile(
                        title: Text('Historial (${historial.length})'),
                        children: historial
                            .map(
                              (h) => ListTile(
                                dense: true,
                                title: Text(h['accion'].toString()),
                                subtitle: Text(_fecha(h['ocurrido_en'])),
                              ),
                            )
                            .toList(),
                      ),
                    const Divider(),
                    Wrap(
                      alignment: WrapAlignment.end,
                      children: [
                        TextButton.icon(
                          onPressed: _guardando
                              ? null
                              : () => _exportarPdf(acta),
                          icon: const Icon(Icons.picture_as_pdf_outlined),
                          label: const Text('Descargar PDF'),
                        ),
                        if (borrador && _puedeEditar)
                          TextButton.icon(
                            onPressed: _guardando
                                ? null
                                : () => _editarActa(acta),
                            icon: const Icon(Icons.edit_outlined),
                            label: const Text('Editar'),
                          ),
                        if (borrador && (_puedeEditar || _puedeAprobar))
                          FilledButton.tonalIcon(
                            onPressed: _guardando ? null : () => _aprobar(acta),
                            icon: const Icon(Icons.check_circle_outline),
                            label: const Text('Aprobar y archivar'),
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
}
