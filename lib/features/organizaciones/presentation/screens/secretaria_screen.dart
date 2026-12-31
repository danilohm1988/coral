import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;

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
  bool _esPrimerLider = false;
  String? _error;
  List<Map<String, dynamic>> _actas = [];
  List<Map<String, dynamic>> _acuerdos = [];
  List<Map<String, dynamic>> _adjuntos = [];
  List<Map<String, dynamic>> _historial = [];
  List<Map<String, dynamic>> _directiva = [];
  List<Map<String, dynamic>> _informesCargos = [];
  List<Map<String, dynamic>> _informesMensuales = [];
  List<Map<String, dynamic>> _asistencias = [];
  List<Map<String, dynamic>> _firmas = [];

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

  String _nombreMes(int mes) => const [
    '', 'enero', 'febrero', 'marzo', 'abril', 'mayo', 'junio',
    'julio', 'agosto', 'septiembre', 'octubre', 'noviembre', 'diciembre',
  ][mes];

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

  List<Map<String, dynamic>> _informesPendientes(
    List<Map<String, dynamic>> informes,
  ) {
    final recibidos = informes.map((fila) => fila['cargo_id'].toString()).toSet();
    return _directiva.where((cargo) =>
      cargo['miembro_id'] != null &&
      !recibidos.contains(cargo['cargo_id'].toString())
    ).toList();
  }

  List<Map<String, dynamic>> _informesParaActa(Map<String, dynamic> acta) {
    final fecha = DateTime.tryParse(acta['fecha_reunion']?.toString() ?? '');
    final informesVinculados = _informesCargos
        .where((fila) => fila['acta_id'].toString() == acta['id'].toString())
        .toList();
    if (fecha == null) return informesVinculados;
    final idsExistentes = informesVinculados
        .map((fila) => fila['cargo_id'].toString())
        .toSet();
    final delMes = _informesMensuales.where((fila) {
      final periodo = DateTime.tryParse(fila['periodo_mes']?.toString() ?? '');
      return periodo != null &&
          periodo.year == fecha.year &&
          periodo.month == fecha.month &&
          !idsExistentes.contains(fila['cargo_id'].toString());
    });
    return [...informesVinculados, ...delMes];
  }

  Future<void> _cargar() async {
    setState(() {
      _cargando = true;
      _error = null;
    });
    try {
      final consultasIniciales = await Future.wait<dynamic>(<Future<dynamic>>[
        _db.rpc(
          'coral_puede_ver_secretaria',
          params: {'p_organizacion_id': widget.organizacionId},
        ),
        _db.rpc(
          'coral_puede_gestionar_secretaria',
          params: {'p_organizacion_id': widget.organizacionId},
        ),
        _db.rpc(
          'coral_es_lider_org',
          params: {'p_organizacion_id': widget.organizacionId},
        ),
        _db.rpc(
          'coral_es_primer_lider_org',
          params: {'p_organizacion_id': widget.organizacionId},
        ),
        _db.rpc(
          'coral_secretaria_lista_directiva',
          params: {'p_organizacion_id': widget.organizacionId},
        ),
      ]);
      final puedeVer = consultasIniciales[0] as bool;
      final puedeEditar = consultasIniciales[1] as bool;
      final puedeAprobar = consultasIniciales[2] as bool;
      final esPrimerLider = consultasIniciales[3] as bool;
      final directiva = List<Map<String, dynamic>>.from(
        consultasIniciales[4] as List,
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
      var informesMensuales = <Map<String, dynamic>>[];
      var asistencias = <Map<String, dynamic>>[];
      var firmas = <Map<String, dynamic>>[];
      if (ids.isNotEmpty) {
        final consultasActas = await Future.wait<dynamic>(<Future<dynamic>>[
          _db
              .from('organizacion_acta_acuerdos')
              .select(
                'id, acta_id, descripcion, responsable, fecha_limite, estado, created_at',
              )
              .eq('organizacion_id', widget.organizacionId)
              .order('fecha_limite'),
          _db
              .from('organizacion_acta_adjuntos')
              .select(
                'id, acta_id, nombre_archivo, storage_path, mime_type, subido_por, created_at',
              )
              .eq('organizacion_id', widget.organizacionId)
              .order('created_at'),
          _db
              .from('organizacion_actas_historial')
              .select(
                'id, acta_id, accion, antes, despues, actor_id, ocurrido_en',
              )
              .eq('organizacion_id', widget.organizacionId)
              .order('ocurrido_en', ascending: false)
              .limit(80),
          _db
              .from('organizacion_acta_informes_cargos')
              .select('id, acta_id, cargo_id, cargo_nombre, responsable_nombre, contenido, enviado_en')
              .eq('organizacion_id', widget.organizacionId)
              .order('enviado_en'),
          _db
              .from('organizacion_acta_asistencias')
              .select('id, acta_id, cargo_id, miembro_id, cargo_nombre, miembro_nombre, estado, motivo')
              .eq('organizacion_id', widget.organizacionId),
          _db
              .from('organizacion_acta_firmas')
              .select('id, acta_id, rol_firmante, firmante_id, nombre_firmante, storage_path, firmada_en')
              .eq('organizacion_id', widget.organizacionId)
              .order('firmada_en'),
        ]);
        acuerdos = List<Map<String, dynamic>>.from(consultasActas[0] as List);
        adjuntos = List<Map<String, dynamic>>.from(consultasActas[1] as List);
        historial = List<Map<String, dynamic>>.from(consultasActas[2] as List);
        informesCargos = List<Map<String, dynamic>>.from(
          consultasActas[3] as List,
        );
        asistencias = List<Map<String, dynamic>>.from(
          consultasActas[4] as List,
        );
        firmas = List<Map<String, dynamic>>.from(consultasActas[5] as List);
      }
      final informesMensualesRows = await _db
          .from('organizacion_informes_mensuales_cargos')
          .select(
            'id, periodo_mes, cargo_id, miembro_id, cargo_nombre, responsable_nombre, contenido, enviado_en',
          )
          .eq('organizacion_id', widget.organizacionId)
          .order('periodo_mes', ascending: false)
          .order('enviado_en', ascending: false);
      informesMensuales = List<Map<String, dynamic>>.from(informesMensualesRows);
      if (!mounted) return;
      setState(() {
        _actas = actas;
        _acuerdos = acuerdos;
        _adjuntos = adjuntos;
        _historial = historial;
        _informesCargos = informesCargos;
        _informesMensuales = informesMensuales;
        _asistencias = asistencias;
        _firmas = firmas;
        _directiva = directiva;
        _puedeEditar = puedeEditar;
        _puedeAprobar = puedeAprobar;
        _esPrimerLider = esPrimerLider;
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

  Future<PlatformFile?> _seleccionarPdfActaExterna() async {
    try {
      final resultado = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['pdf'],
        withData: true,
      );
      if (resultado == null || resultado.files.isEmpty) return null;
      final archivo = resultado.files.first;
      if (archivo.extension?.toLowerCase() != 'pdf' || archivo.bytes == null) {
        _mensaje('Selecciona un archivo PDF que se pueda leer.');
        return null;
      }
      if (archivo.bytes!.lengthInBytes > 15 * 1024 * 1024) {
        _mensaje('El acta en PDF no puede superar 15 MB.');
        return null;
      }
      return archivo;
    } catch (e) {
      _mensaje('No se pudo seleccionar el PDF del acta: $e');
      return null;
    }
  }

  Future<void> _guardarPdfActaExterna({
    required String actaId,
    required PlatformFile archivo,
    required String uid,
  }) async {
    final bytes = archivo.bytes;
    if (bytes == null) throw Exception('No se pudo leer el PDF seleccionado.');
    final path =
        '${widget.organizacionId}/$actaId/${DateTime.now().microsecondsSinceEpoch}_${Random.secure().nextInt(1000000000)}.pdf';
    try {
      await _db.storage.from('coral_actas').uploadBinary(
            path,
            bytes,
            fileOptions: const FileOptions(contentType: 'application/pdf'),
          );
      await _db.from('organizacion_acta_adjuntos').insert({
        'acta_id': actaId,
        'organizacion_id': widget.organizacionId,
        'nombre_archivo': archivo.name,
        'storage_path': path,
        'mime_type': 'application/pdf',
        'subido_por': uid,
      });
    } catch (_) {
      try {
        await _db.storage.from('coral_actas').remove([path]);
      } catch (_) {}
      rethrow;
    }
  }

  Future<void> _editarActa([Map<String, dynamic>? acta]) async {
    if (!_puedeEditar) return;
    var actaRedactadaFuera = false;
    PlatformFile? pdfExterno;
    if (acta == null) {
      final modo = await showDialog<String>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('¿Cómo prepararás el acta?'),
          content: const Text(
            'Elige si la vas a redactar aquí o si ya tienes el documento preparado fuera de Coral.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, 'coral'),
              child: const Text('Redactar en Coral'),
            ),
            FilledButton.icon(
              onPressed: () => Navigator.pop(dialogContext, 'pdf'),
              icon: const Icon(Icons.picture_as_pdf_outlined),
              label: const Text('Subir acta en PDF'),
            ),
          ],
        ),
      );
      if (!mounted || modo == null) return;
      actaRedactadaFuera = modo == 'pdf';
      if (actaRedactadaFuera) {
        pdfExterno = await _seleccionarPdfActaExterna();
        if (!mounted || pdfExterno == null) return;
      }
    }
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
    final asistenciasGuardadas = _asistencias
        .where((fila) => fila['acta_id']?.toString() == acta?['id']?.toString())
        .toList();
    final estadosAsistencia = <String, String>{};
    final motivosAsistencia = <String, String>{};
    for (final cargo in directivaOcupada) {
      final id = cargo['cargo_id'].toString();
      final guardada = asistenciasGuardadas.where(
        (fila) => fila['cargo_id']?.toString() == id,
      );
      if (guardada.isNotEmpty) {
        estadosAsistencia[id] = guardada.first['estado']?.toString() ?? 'sin_registro';
        motivosAsistencia[id] = guardada.first['motivo']?.toString() ?? '';
      } else {
        estadosAsistencia[id] = asistentesGuardados.contains(etiqueta(cargo))
            ? 'presente'
            : 'sin_registro';
        motivosAsistencia[id] = '';
      }
    }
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
          insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
          constraints: const BoxConstraints(maxWidth: 560),
          title: Text(
            acta == null
                ? (actaRedactadaFuera ? 'Nueva acta · PDF externo' : 'Nueva acta')
                : 'Editar borrador',
          ),
          content: SizedBox(
            width: double.maxFinite,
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
                    ...directivaOcupada.map((cargo) {
                      final id = cargo['cargo_id'].toString();
                      final estado = estadosAsistencia[id] ?? 'sin_registro';
                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(cargo['cargo_nombre'].toString(),
                                style: const TextStyle(fontWeight: FontWeight.w600)),
                            Text(cargo['persona_nombre'].toString()),
                            const SizedBox(height: 4),
                            DropdownButtonFormField<String>(
                              key: ValueKey('asistencia_${id}_$estado'),
                              isExpanded: true,
                              initialValue: estado,
                              decoration: const InputDecoration(labelText: 'Asistencia'),
                              items: const [
                                DropdownMenuItem(value: 'sin_registro', child: Text('Sin registrar')),
                                DropdownMenuItem(value: 'presente', child: Text('Presente')),
                                DropdownMenuItem(value: 'ausente', child: Text('Ausente')),
                                DropdownMenuItem(value: 'justificada', child: Text('Ausencia justificada')),
                              ],
                              onChanged: (value) => refresh(() {
                                estadosAsistencia[id] = value ?? 'sin_registro';
                              }),
                            ),
                            if (estado == 'justificada')
                              TextFormField(
                                key: ValueKey('motivo_$id'),
                                initialValue: motivosAsistencia[id],
                                maxLength: 1000,
                                minLines: 1,
                                maxLines: 3,
                                decoration: const InputDecoration(
                                  labelText: 'Motivo de la ausencia',
                                ),
                                onChanged: (value) => motivosAsistencia[id] = value,
                              ),
                          ],
                        ),
                      );
                    }),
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
                  if (actaRedactadaFuera) ...[
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.picture_as_pdf_outlined),
                      title: const Text('Acta externa seleccionada'),
                      subtitle: Text(pdfExterno?.name ?? ''),
                    ),
                    const Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        'El PDF se guardará junto con los datos de esta reunión. Puedes dejar vacíos los temas tratados aquí.',
                      ),
                    ),
                  ] else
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
    final motivoInvalido = directivaOcupada.any((cargo) {
      final id = cargo['cargo_id'].toString();
      return estadosAsistencia[id] == 'justificada' &&
          (motivosAsistencia[id]?.trim().length ?? 0) < 3;
    });
    if (motivoInvalido) {
      _mensaje('Escribe el motivo de cada ausencia justificada.');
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
                    estadosAsistencia[cargo['cargo_id'].toString()] == 'presente',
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
      late final String actaId;
      if (acta == null) {
        final creada = await _db
            .from('organizacion_actas')
            .insert({
              ...data,
              'organizacion_id': widget.organizacionId,
              'creado_por': uid,
            })
            .select('id')
            .single();
        actaId = creada['id'].toString();
      } else {
        final actualizada = await _db
            .from('organizacion_actas')
            .update(data)
            .eq('id', acta['id'].toString())
            .select('id')
            .single();
        actaId = actualizada['id'].toString();
      }
      final filasAsistencia = directivaOcupada.map((cargo) {
        final cargoId = cargo['cargo_id'].toString();
        final estado = estadosAsistencia[cargoId] ?? 'sin_registro';
        return {
          'organizacion_id': widget.organizacionId,
          'acta_id': actaId,
          'cargo_id': cargoId,
          'miembro_id': cargo['miembro_id'].toString(),
          'cargo_nombre': cargo['cargo_nombre'].toString(),
          'miembro_nombre': cargo['persona_nombre'].toString(),
          'estado': estado,
          'motivo': estado == 'justificada'
              ? motivosAsistencia[cargoId]?.trim()
              : null,
          'actualizado_por': uid,
          'actualizado_en': DateTime.now().toUtc().toIso8601String(),
        };
      }).toList();
      if (filasAsistencia.isNotEmpty) {
        await _db.from('organizacion_acta_asistencias').upsert(
              filasAsistencia,
              onConflict: 'acta_id,cargo_id',
            );
      }
      String? errorPdf;
      if (pdfExterno != null) {
        try {
          await _guardarPdfActaExterna(
            actaId: actaId,
            archivo: pdfExterno,
            uid: uid,
          );
        } catch (e) {
          errorPdf = e.toString();
        }
      }
      await _cargar();
      _mensaje(
        errorPdf == null
            ? (pdfExterno == null
                  ? 'Acta guardada como borrador.'
                  : 'Acta guardada con el PDF externo.')
            : 'El borrador quedó guardado, pero no se pudo subir el PDF. Puedes adjuntarlo desde Anexos. $errorPdf',
      );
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
    final informes = _informesParaActa(acta);
    final pendientes = _informesPendientes(informes);
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Aprobar acta'),
        content: Text(
          '${pendientes.isEmpty ? 'Todos los cargos ocupados ya enviaron su informe.' : 'Faltan ${pendientes.length} informes: ${pendientes.map((cargo) => cargo['cargo_nombre']).join(', ')}.'}\n\nEl acta quedará archivada y ya no se podrá editar. Revisa asistentes, temas y acuerdos antes de aprobar.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Volver'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(pendientes.isEmpty ? 'Aprobar y archivar' : 'Aprobar igualmente'),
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

  Future<Uint8List?> _capturarFirma(String rol) async {
    final trazos = <List<Offset>>[];
    final tamano = await showDialog<Size>(
      context: context,
      builder: (dialogContext) {
        final media = MediaQuery.of(dialogContext);
        final ancho = (media.size.width - 56).clamp(240.0, 460.0).toDouble();
        final alto = (media.size.height - media.viewInsets.bottom - 220)
            .clamp(100.0, 180.0)
            .toDouble();
        return StatefulBuilder(
          builder: (context, refresh) => AlertDialog(
            insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
            title: Text('Firmar como ${rol == 'lider' ? 'Líder' : 'Secretaría'}'),
            content: SingleChildScrollView(
              child: SizedBox(
                width: ancho,
                child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Dibuja tu firma en el recuadro.'),
                  const SizedBox(height: 8),
                  SizedBox(
                    width: ancho,
                    height: alto,
                    child: GestureDetector(
                      onPanStart: (event) => refresh(() => trazos.add([event.localPosition])),
                      onPanUpdate: (event) => refresh(() => trazos.last.add(event.localPosition)),
                      onPanEnd: (_) => refresh(() {}),
                      child: CustomPaint(
                        painter: _FirmaPainter(trazos),
                        child: const SizedBox.expand(),
                      ),
                    ),
                  ),
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton.icon(
                      onPressed: () => refresh(trazos.clear),
                      icon: const Icon(Icons.backspace_outlined),
                      label: const Text('Borrar'),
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
                onPressed: trazos.isEmpty
                    ? null
                    : () => Navigator.pop(dialogContext, Size(ancho, alto)),
                child: const Text('Continuar'),
              ),
            ],
          ),
        );
      },
    );
    if (tamano == null || trazos.isEmpty) return null;

    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    canvas.drawColor(Colors.white, BlendMode.src);
    final paint = Paint()
      ..color = Colors.black
      ..strokeWidth = 2.5
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;
    for (final trazo in trazos) {
      if (trazo.isEmpty) continue;
      if (trazo.length == 1) {
        canvas.drawCircle(trazo.single, 1.25, paint..style = PaintingStyle.fill);
        paint.style = PaintingStyle.stroke;
        continue;
      }
      final path = Path()..moveTo(trazo.first.dx, trazo.first.dy);
      for (final punto in trazo.skip(1)) {
        path.lineTo(punto.dx, punto.dy);
      }
      canvas.drawPath(path, paint);
    }
    final imagen = await recorder.endRecording().toImage(
          tamano.width.ceil(),
          tamano.height.ceil(),
        );
    final datos = await imagen.toByteData(format: ui.ImageByteFormat.png);
    imagen.dispose();
    return datos?.buffer.asUint8List();
  }

  Future<void> _firmarActa(Map<String, dynamic> acta, String rol) async {
    final usuario = _db.auth.currentUser;
    if (usuario == null) {
      _mensaje('La sesión terminó. Inicia sesión nuevamente.');
      return;
    }
    final bytes = await _capturarFirma(rol);
    if (bytes == null || bytes.isEmpty) return;
    setState(() => _guardando = true);
    final path = '${widget.organizacionId}/${acta['id']}/$rol/${usuario.id}/firma.png';
    try {
      Map<String, dynamic>? perfil;
      try {
        perfil = await _db
            .from('perfiles_miembros')
            .select('nombre_completo')
            .eq('usuario_id', usuario.id)
            .maybeSingle();
      } catch (_) {
        perfil = null;
      }
      final nombre = perfil?['nombre_completo']?.toString().trim();
      final candidato = nombre?.isNotEmpty == true
          ? nombre!
          : usuario.email?.split('@').first ?? '';
      final nombreFirmante = candidato.trim().length >= 2
          ? candidato.trim()
          : (rol == 'lider' ? 'Líder' : 'Secretaría');
      await _db.storage.from('coral_firmas_actas').uploadBinary(
            path,
            bytes,
            fileOptions: const FileOptions(contentType: 'image/png'),
          );
      await _db.from('organizacion_acta_firmas').insert({
        'organizacion_id': widget.organizacionId,
        'acta_id': acta['id'],
        'rol_firmante': rol,
        'firmante_id': usuario.id,
        'nombre_firmante': nombreFirmante,
        'storage_path': path,
      });
      await _cargar();
      _mensaje('Firma de ${rol == 'lider' ? 'Líder' : 'Secretaría'} guardada.');
    } catch (e) {
      try {
        await _db.storage.from('coral_firmas_actas').remove([path]);
      } catch (_) {}
      _mensaje('No se pudo guardar la firma: $e');
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  Future<void> _exportarPdf(Map<String, dynamic> acta) async {
    try {
      final acuerdos = _acuerdos
          .where((a) => a['acta_id'].toString() == acta['id'].toString())
          .toList();
      final informes = _informesParaActa(acta);
      final pendientes = _informesPendientes(informes);
      final asistencias = _asistencias
          .where((fila) => fila['acta_id'].toString() == acta['id'].toString())
          .toList();
      final firmas = _firmas
          .where((fila) => fila['acta_id'].toString() == acta['id'].toString())
          .toList();

      Future<Uint8List?> cargarImagenFirma(String rol) async {
        final firma = firmas.where((fila) => fila['rol_firmante'] == rol);
        if (firma.isEmpty) return null;
        try {
          return await _db.storage
              .from('coral_firmas_actas')
              .download(firma.first['storage_path'].toString());
        } catch (_) {
          return null;
        }
      }

      final imagenSecretaria = await cargarImagenFirma('secretaria');
      final imagenLider = await cargarImagenFirma('lider');
      pw.Widget bloqueFirma(String rol, Uint8List? imagen) {
        final firma = firmas.where((fila) => fila['rol_firmante'] == rol);
        final registro = firma.isEmpty ? null : firma.first;
        return pw.Column(
          children: [
            if (imagen != null)
              pw.Image(pw.MemoryImage(imagen), height: 46, fit: pw.BoxFit.contain)
            else
              pw.SizedBox(height: 46),
            pw.Container(height: 1, color: PdfColors.black),
            pw.SizedBox(height: 5),
            pw.Text(rol == 'lider' ? 'Líder' : 'Secretaría'),
            if (registro != null)
              pw.Text(
                '${registro['nombre_firmante']} · ${_fecha(registro['firmada_en'])}',
                textAlign: pw.TextAlign.center,
                style: const pw.TextStyle(fontSize: 8),
              ),
          ],
        );
      }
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
            pw.SizedBox(height: 8),
            pw.Text(
              'Registro de asistencia de la directiva',
              style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold),
            ),
            if (asistencias.isEmpty) pw.Text('Sin registro detallado de asistencia.'),
            ...asistencias.map((fila) {
              final estado = switch (fila['estado']?.toString()) {
                'presente' => 'Presente',
                'ausente' => 'Ausente',
                'justificada' => 'Ausencia justificada',
                _ => 'Sin registrar',
              };
              final motivo = fila['motivo']?.toString().trim() ?? '';
              return pw.Text(
                '${fila['cargo_nombre']}: ${fila['miembro_nombre']} — $estado${motivo.isEmpty ? '' : ' — $motivo'}',
              );
            }),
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
            pw.SizedBox(height: 6),
            pw.Text(
              pendientes.isEmpty
                  ? 'Seguimiento: todos los cargos ocupados enviaron su informe.'
                  : 'Informes pendientes: ${pendientes.map((cargo) => cargo['cargo_nombre']).join(', ')}.',
            ),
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
                  child: bloqueFirma('secretaria', imagenSecretaria),
                ),
                pw.SizedBox(width: 36),
                pw.Expanded(
                  child: bloqueFirma('lider', imagenLider),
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
                  'Registra reuniones, acuerdos y documentos de respaldo.',
                ),
              ),
            ),
            Card(
              child: ExpansionTile(
                leading: const Icon(Icons.mark_email_unread_outlined),
                title: Text('Informes mensuales recibidos (${_informesMensuales.length})'),
                subtitle: const Text(
                  'Los cargos los envían directamente; no necesitan una reunión programada.',
                ),
                children: _informesMensuales.isEmpty
                    ? const [
                        ListTile(
                          title: Text('Todavía no se recibieron informes mensuales.'),
                        ),
                      ]
                    : _informesMensuales.map((informe) {
                        final periodo = DateTime.tryParse(
                          informe['periodo_mes']?.toString() ?? '',
                        );
                        final mes = periodo == null
                            ? 'Mes sin especificar'
                            : '${_nombreMes(periodo.month)} ${periodo.year}';
                        return ExpansionTile(
                          title: Text('${informe['cargo_nombre']} · $mes'),
                          subtitle: Text(
                            'Responsable: ${informe['responsable_nombre']} · Enviado ${_fecha(informe['enviado_en'])}',
                          ),
                          childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                          children: [
                            Align(
                              alignment: Alignment.centerLeft,
                              child: Text(informe['contenido'].toString()),
                            ),
                          ],
                        );
                      }).toList(),
              ),
            ),
            Card(
              child: ListTile(
                leading: const Icon(Icons.checklist_outlined),
                title: const Text('Tareas pendientes'),
                subtitle: const Text(
                  'Asigna responsables y da seguimiento a los acuerdos de las reuniones.',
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
              final informes = _informesParaActa(acta);
              final actaAsistencias = _asistencias
                  .where((fila) => fila['acta_id'].toString() == acta['id'].toString())
                  .toList();
              final firmasActa = _firmas
                  .where((fila) => fila['acta_id'].toString() == acta['id'].toString())
                  .toList();
              final recibidosIds = informes
                  .map((fila) => fila['cargo_id'].toString())
                  .toSet();
              final totalCargosOcupados = _directiva
                  .where((cargo) => cargo['miembro_id'] != null)
                  .length;
              final totalInformesRecibidos = _directiva
                  .where((cargo) => cargo['miembro_id'] != null &&
                      recibidosIds.contains(cargo['cargo_id'].toString()))
                  .length;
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
                    if (_directiva.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Seguimiento de informes: $totalInformesRecibidos/$totalCargosOcupados recibidos',
                              style: const TextStyle(fontWeight: FontWeight.w600),
                            ),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: _directiva.map((cargo) {
                                final ocupado = cargo['miembro_id'] != null;
                                final recibido = ocupado && recibidosIds.contains(cargo['cargo_id'].toString());
                                final estado = !ocupado
                                    ? 'Vacante'
                                    : recibido
                                        ? 'Recibido'
                                        : 'Pendiente';
                                return Chip(
                                  avatar: Icon(
                                    !ocupado
                                        ? Icons.person_off_outlined
                                        : recibido
                                            ? Icons.check_circle_outline
                                            : Icons.schedule_outlined,
                                    size: 18,
                                  ),
                                  label: Text('${cargo['cargo_nombre']} · ${cargo['persona_nombre']} · $estado'),
                                );
                              }).toList(),
                            ),
                          ],
                        ),
                      ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('Asistencia de directiva',
                              style: TextStyle(fontWeight: FontWeight.w600)),
                          if (actaAsistencias.isEmpty)
                            const Text('Sin registro de asistencia por cargo.'),
                          ...actaAsistencias.map((fila) {
                            final estado = switch (fila['estado']?.toString()) {
                              'presente' => 'Presente',
                              'ausente' => 'Ausente',
                              'justificada' => 'Ausencia justificada',
                              _ => 'Sin registrar',
                            };
                            final motivo = fila['motivo']?.toString().trim() ?? '';
                            return Text('• ${fila['cargo_nombre']}: ${fila['miembro_nombre']} — $estado${motivo.isEmpty ? '' : ' — $motivo'}');
                          }),
                        ],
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
                        title: Text('Todavía no hay informes enviados para el mes de esta reunión.'),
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
                    if (!borrador) ...[
                      const Padding(
                        padding: EdgeInsets.fromLTRB(16, 12, 16, 4),
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: Text('Firmas electrónicas',
                              style: TextStyle(fontWeight: FontWeight.w600)),
                        ),
                      ),
                      for (final rol in const ['secretaria', 'lider'])
                        Builder(builder: (context) {
                          final firma = firmasActa.where(
                            (fila) => fila['rol_firmante'] == rol,
                          );
                          if (firma.isNotEmpty) {
                            final guardada = firma.first;
                            return ListTile(
                              dense: true,
                              leading: const Icon(Icons.draw_outlined),
                              title: Text(rol == 'lider' ? 'Líder' : 'Secretaría'),
                              subtitle: Text(
                                '${guardada['nombre_firmante']} · ${_fecha(guardada['firmada_en'])}',
                              ),
                              trailing: const Icon(Icons.verified_outlined),
                            );
                          }
                          final puedeFirmar = rol == 'lider'
                              ? _esPrimerLider
                              : _puedeEditar;
                          return ListTile(
                            dense: true,
                            leading: const Icon(Icons.draw_outlined),
                            title: Text(rol == 'lider' ? 'Firma de Líder pendiente' : 'Firma de Secretaría pendiente'),
                            trailing: puedeFirmar
                                ? TextButton.icon(
                                    onPressed: _guardando
                                        ? null
                                        : () => _firmarActa(acta, rol),
                                    icon: const Icon(Icons.edit_outlined),
                                    label: const Text('Firmar'),
                                  )
                                : const Icon(Icons.hourglass_empty),
                          );
                        }),
                    ],
                    const Padding(
                      padding: EdgeInsets.fromLTRB(16, 8, 16, 4),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          'También puedes adjuntar aquí el acta completa en PDF si se redactó fuera de Coral, además de informes y otros documentos de respaldo.',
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

class _FirmaPainter extends CustomPainter {
  const _FirmaPainter(this.trazos);

  final List<List<Offset>> trazos;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = Colors.white);
    final paint = Paint()
      ..color = Colors.black
      ..strokeWidth = 2.5
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;
    for (final trazo in trazos) {
      if (trazo.isEmpty) continue;
      if (trazo.length == 1) {
        canvas.drawCircle(trazo.single, 1.25, paint..style = PaintingStyle.fill);
        paint.style = PaintingStyle.stroke;
        continue;
      }
      final path = Path()..moveTo(trazo.first.dx, trazo.first.dy);
      for (final punto in trazo.skip(1)) {
        path.lineTo(punto.dx, punto.dy);
      }
      canvas.drawPath(path, paint);
    }
    final border = Paint()
      ..color = Colors.black26
      ..style = PaintingStyle.stroke;
    canvas.drawRect(Offset.zero & size, border);
  }

  @override
  bool shouldRepaint(covariant _FirmaPainter oldDelegate) => true;
}
