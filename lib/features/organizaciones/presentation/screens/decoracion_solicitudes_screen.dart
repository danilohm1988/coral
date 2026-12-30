import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class DecoracionSolicitudesScreen extends StatefulWidget {
  const DecoracionSolicitudesScreen({
    super.key,
    required this.organizacionId,
    this.cargoId,
  });

  final String organizacionId;
  final String? cargoId;

  @override
  State<DecoracionSolicitudesScreen> createState() =>
      _DecoracionSolicitudesScreenState();
}

class _DecoracionSolicitudesScreenState
    extends State<DecoracionSolicitudesScreen> {
  final _db = Supabase.instance.client;
  bool _cargando = true;
  bool _guardando = false;
  bool _puedeSolicitar = false;
  bool _esEquipoDecoracion = false;
  String _cargoSolicitanteNombre = 'Área de trabajo';
  String? _error;
  List<Map<String, dynamic>> _solicitudes = [];
  List<Map<String, dynamic>> _actividades = [];

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  String _normalizar(String value) => value
      .toLowerCase()
      .replaceAll('á', 'a')
      .replaceAll('é', 'e')
      .replaceAll('í', 'i')
      .replaceAll('ó', 'o')
      .replaceAll('ú', 'u')
      .trim();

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

  String _fechaHora(Object? value) {
    final fecha = DateTime.tryParse(value?.toString() ?? '')?.toLocal();
    if (fecha == null) return 'Fecha pendiente';
    return '${fecha.day.toString().padLeft(2, '0')}/${fecha.month.toString().padLeft(2, '0')}/${fecha.year} · ${fecha.hour.toString().padLeft(2, '0')}:${fecha.minute.toString().padLeft(2, '0')}';
  }

  String _estado(Object? value) => switch (value?.toString()) {
        'aceptada' => 'Aceptada por Decoración',
        'rechazada' => 'No se pudo atender',
        'completada' => 'Apoyo completado',
        _ => 'Pendiente de respuesta',
      };

  Future<void> _cargar() async {
    try {
      final usuarioId = _db.auth.currentUser?.id;
      if (usuarioId == null) throw Exception('Inicia sesión para continuar.');
      final membresia = await _db
          .from('organizacion_miembros')
          .select('id')
          .eq('organizacion_id', widget.organizacionId)
          .eq('usuario_id', usuarioId)
          .eq('estado', 'activo')
          .maybeSingle();
      if (membresia == null) {
        throw Exception('Necesitas una membresía activa en esta organización.');
      }

      var puedeSolicitar = false;
      var cargoNombre = 'Área de trabajo';
      if (widget.cargoId != null) {
        final cargo = await _db
            .from('organizacion_cargos_directiva')
            .select('id, nombre, asignado_miembro_id')
            .eq('organizacion_id', widget.organizacionId)
            .eq('id', widget.cargoId!)
            .maybeSingle();
        if (cargo != null) {
          cargoNombre = cargo['nombre']?.toString() ?? cargoNombre;
          final miembroId = membresia['id'].toString();
          final esCargoDecoracion = _normalizar(cargoNombre) ==
              'encargado de decoracion y ambientacion';
          puedeSolicitar = !esCargoDecoracion &&
              cargo['asignado_miembro_id']?.toString() == miembroId;
          if (!puedeSolicitar) {
            final apoyo = await _db
                .from('organizacion_cargo_apoyos')
                .select('id')
                .eq('organizacion_id', widget.organizacionId)
                .eq('cargo_id', widget.cargoId!)
                .eq('organizacion_miembro_id', miembroId)
                .maybeSingle();
            puedeSolicitar = !esCargoDecoracion && apoyo != null;
          }
        }
      }
      final equipo = await _db.rpc(
        'coral_decoracion_es_equipo',
        params: {'p_organizacion_id': widget.organizacionId},
      );
      final actividades = List<Map<String, dynamic>>.from(
        await _db
            .from('organizacion_calendario_actividades')
            .select('id, titulo, empieza_en, lugar, estado')
            .eq('organizacion_id', widget.organizacionId)
            .eq('estado', 'programada')
            .gte('empieza_en', DateTime.now().toUtc().toIso8601String())
            .order('empieza_en'),
      );
      final solicitudes = List<Map<String, dynamic>>.from(
        await _db
            .from('organizacion_decoracion_solicitudes')
            .select(
              'id, actividad_nombre, solicitante_nombre, cargo_solicitante_nombre, empieza_en, lugar, apoyo_solicitado, detalle, estado, respuesta, creada_en',
            )
            .eq('organizacion_id', widget.organizacionId)
            .order('empieza_en'),
      );
      if (!mounted) return;
      setState(() {
        _cargoSolicitanteNombre = cargoNombre;
        _puedeSolicitar = puedeSolicitar;
        _esEquipoDecoracion = equipo == true;
        _actividades = actividades;
        _solicitudes = solicitudes;
        _cargando = false;
        _error = null;
      });
      if (!puedeSolicitar && equipo != true) {
        setState(() => _error = 'Esta pantalla es para la cartera solicitante y el equipo de Decoración.');
      }
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.toString().replaceFirst('Exception: ', '');
        _cargando = false;
      });
    }
  }

  Future<void> _crearSolicitud() async {
    if (!_puedeSolicitar || _guardando || widget.cargoId == null) return;
    final actividad = TextEditingController();
    final lugar = TextEditingController();
    final apoyo = TextEditingController();
    final detalle = TextEditingController();
    var fecha = DateTime.now().add(const Duration(days: 7));
    var hora = const TimeOfDay(hour: 18, minute: 0);
    String? seleccion;
    String? actividadCalendarioId;

    final datos = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, refrescar) => AlertDialog(
          title: const Text('Solicitar apoyo de Decoración'),
          content: SizedBox(
            width: 520,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('Solicitud desde: $_cargoSolicitanteNombre'),
                  DropdownButtonFormField<String>(
                    initialValue: seleccion,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Actividad',
                      helperText: 'Elige una actividad programada o registra el nombre.',
                    ),
                    items: [
                      ..._actividades.map(
                        (evento) => DropdownMenuItem<String>(
                          value: 'calendario:${evento['id']}',
                          child: Text(
                            '${evento['titulo']?.toString() ?? 'Actividad'} · ${_fechaHora(evento['empieza_en'])}',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                      DropdownMenuItem<String>(
                        value: 'cumpleanos',
                        child: Text('Cumpleañeros de ${_mesActualTexto()}'),
                      ),
                      const DropdownMenuItem<String>(
                        value: 'otra',
                        child: Text('Otra actividad (no está en el calendario)'),
                      ),
                    ],
                    onChanged: (value) => refrescar(() {
                      seleccion = value;
                      actividadCalendarioId = value != null &&
                              value.startsWith('calendario:')
                          ? value.substring('calendario:'.length)
                          : null;
                      Map<String, dynamic>? eventoElegido;
                      for (final evento in _actividades) {
                        if (value == 'calendario:${evento['id']}') {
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
                      } else if (value == 'cumpleanos') {
                        actividad.text = 'Cumpleañeros de ${_mesActualTexto()}';
                      } else {
                        actividad.clear();
                      }
                    }),
                  ),
                  if (seleccion == 'otra')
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
                      final fechaElegida = await showDatePicker(
                        context: context,
                        initialDate: fecha,
                        firstDate: DateTime.now(),
                        lastDate: DateTime(2100),
                      );
                      if (fechaElegida == null || !context.mounted) return;
                      final horaElegida = await showTimePicker(
                        context: context,
                        initialTime: hora,
                      );
                      if (horaElegida == null) return;
                      refrescar(() {
                        fecha = fechaElegida;
                        hora = horaElegida;
                      });
                    },
                  ),
                  TextField(
                    controller: lugar,
                    maxLength: 500,
                    decoration: const InputDecoration(labelText: 'Lugar'),
                  ),
                  TextField(
                    controller: apoyo,
                    maxLength: 500,
                    minLines: 2,
                    maxLines: 4,
                    decoration: const InputDecoration(
                      labelText: '¿Qué apoyo necesitas?',
                      hintText: 'Decoración del espacio, montaje, materiales...',
                      alignLabelWithHint: true,
                    ),
                  ),
                  TextField(
                    controller: detalle,
                    maxLength: 2000,
                    minLines: 2,
                    maxLines: 5,
                    decoration: const InputDecoration(
                      labelText: 'Detalles adicionales (opcional)',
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
                final actividadNombre = actividad.text.trim();
                final empieza = DateTime(
                  fecha.year,
                  fecha.month,
                  fecha.day,
                  hora.hour,
                  hora.minute,
                );
                if (seleccion == null ||
                    actividadNombre.length < 3 ||
                    empieza.isBefore(DateTime.now()) ||
                    lugar.text.trim().length < 2 ||
                    apoyo.text.trim().length < 3) {
                  return;
                }
                Navigator.pop(dialogContext, {
                  'actividad_nombre': actividadNombre,
                  'empieza_en': empieza.toUtc().toIso8601String(),
                  'lugar': lugar.text.trim(),
                  'apoyo_solicitado': apoyo.text.trim(),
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
    apoyo.dispose();
    detalle.dispose();
    if (datos == null || !mounted) return;

    setState(() => _guardando = true);
    try {
      await _db.rpc(
        'coral_decoracion_crear_solicitud',
        params: {
          'p_cargo_id': widget.cargoId,
          'p_actividad_id': actividadCalendarioId,
          'p_actividad_nombre': datos['actividad_nombre'],
          'p_empieza_en': datos['empieza_en'],
          'p_lugar': datos['lugar'],
          'p_apoyo_solicitado': datos['apoyo_solicitado'],
          'p_detalle': datos['detalle'],
        },
      );
      await _cargar();
      _mensaje('Solicitud enviada a Decoración y ambientación.');
    } catch (error) {
      _mensaje('No se pudo enviar la solicitud: $error');
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  Future<void> _responder(Map<String, dynamic> solicitud, String estado) async {
    if (!_esEquipoDecoracion || _guardando) return;
    final respuesta = TextEditingController();
    final guardar = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(switch (estado) {
          'aceptada' => 'Aceptar solicitud',
          'rechazada' => 'Rechazar solicitud',
          _ => 'Marcar apoyo completado',
        }),
        content: TextField(
          controller: respuesta,
          minLines: 2,
          maxLines: 5,
          maxLength: 2000,
          decoration: const InputDecoration(
            labelText: 'Respuesta o coordinación (opcional)',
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
      await _db.rpc(
        'coral_decoracion_responder_solicitud',
        params: {
          'p_solicitud_id': solicitud['id'],
          'p_estado': estado,
          'p_respuesta': respuesta.text.trim(),
        },
      );
      await _cargar();
      _mensaje('Se actualizó la solicitud.');
    } catch (error) {
      _mensaje('No se pudo responder: $error');
    } finally {
      respuesta.dispose();
      if (mounted) setState(() => _guardando = false);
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
        appBar: AppBar(title: const Text('Solicitudes de Decoración')),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(_error!, textAlign: TextAlign.center),
          ),
        ),
      );
    }
    final visibles = _solicitudes.where((solicitud) {
      if (_esEquipoDecoracion) return true;
      return solicitud['solicitante_cargo_id']?.toString() == widget.cargoId;
    }).toList();
    return Scaffold(
      appBar: AppBar(title: const Text('Solicitudes de Decoración')),
      body: RefreshIndicator(
        onRefresh: _cargar,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(16),
          children: [
            if (_puedeSolicitar)
              FilledButton.icon(
                onPressed: _guardando ? null : _crearSolicitud,
                icon: const Icon(Icons.design_services_outlined),
                label: const Text('Solicitar apoyo de Decoración'),
              ),
            const SizedBox(height: 12),
            Text(
              _esEquipoDecoracion ? 'Solicitudes recibidas' : 'Solicitudes enviadas',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            if (visibles.isEmpty)
              const Card(
                child: Padding(
                  padding: EdgeInsets.all(16),
                  child: Text('Todavía no hay solicitudes de Decoración.'),
                ),
              ),
            ...visibles.map((solicitud) {
              final estado = solicitud['estado']?.toString();
              return Card(
                child: ExpansionTile(
                  leading: Icon(
                    estado == 'completada'
                        ? Icons.task_alt_outlined
                        : estado == 'rechazada'
                            ? Icons.event_busy_outlined
                            : Icons.design_services_outlined,
                  ),
                  title: Text(solicitud['actividad_nombre']?.toString() ?? 'Actividad'),
                  subtitle: Text('${_estado(estado)} · ${_fechaHora(solicitud['empieza_en'])}'),
                  childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  children: [
                    _dato('Solicitó', solicitud['solicitante_nombre']?.toString() ?? 'Miembro'),
                    _dato('Área', solicitud['cargo_solicitante_nombre']?.toString() ?? 'Cartera'),
                    _dato('Lugar', solicitud['lugar']?.toString() ?? ''),
                    _dato('Apoyo solicitado', solicitud['apoyo_solicitado']?.toString() ?? ''),
                    if (solicitud['detalle']?.toString().trim().isNotEmpty == true)
                      _dato('Detalles', solicitud['detalle'].toString()),
                    if (solicitud['respuesta']?.toString().trim().isNotEmpty == true)
                      _dato('Respuesta', solicitud['respuesta'].toString()),
                    if (_esEquipoDecoracion && estado == 'pendiente')
                      Wrap(
                        spacing: 8,
                        children: [
                          OutlinedButton.icon(
                            onPressed: _guardando ? null : () => _responder(solicitud, 'aceptada'),
                            icon: const Icon(Icons.check),
                            label: const Text('Aceptar'),
                          ),
                          OutlinedButton.icon(
                            onPressed: _guardando ? null : () => _responder(solicitud, 'rechazada'),
                            icon: const Icon(Icons.close),
                            label: const Text('Rechazar'),
                          ),
                        ],
                      ),
                    if (_esEquipoDecoracion && estado == 'aceptada')
                      Align(
                        alignment: Alignment.centerLeft,
                        child: OutlinedButton.icon(
                          onPressed: _guardando ? null : () => _responder(solicitud, 'completada'),
                          icon: const Icon(Icons.task_alt_outlined),
                          label: const Text('Marcar completada'),
                        ),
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

  Widget _dato(String etiqueta, String valor) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Align(
          alignment: Alignment.centerLeft,
          child: Text('$etiqueta: $valor'),
        ),
      );
}
