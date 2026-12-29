import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class CalendarioOrganizacionScreen extends StatefulWidget {
  const CalendarioOrganizacionScreen({
    super.key,
    required this.organizacionId,
    this.eventoId,
    this.cargoId,
  });

  final String organizacionId;
  final String? eventoId;
  final String? cargoId;

  @override
  State<CalendarioOrganizacionScreen> createState() =>
      _CalendarioOrganizacionScreenState();
}

class _FormularioEventoDialog extends StatefulWidget {
  const _FormularioEventoDialog({
    required this.existente,
    required this.diaInicial,
    required this.areas,
  });

  final Map<String, dynamic>? existente;
  final DateTime diaInicial;
  final List<String> areas;

  @override
  State<_FormularioEventoDialog> createState() =>
      _FormularioEventoDialogState();
}

class _FormularioEventoDialogState extends State<_FormularioEventoDialog> {
  late final TextEditingController _titulo;
  late final TextEditingController _descripcion;
  late final TextEditingController _lugar;
  late DateTime _inicio;
  late DateTime _fin;
  late String _area;
  late List<String> _areasDisponibles;

  DateTime _fecha(Object? value) =>
      (DateTime.tryParse(value?.toString() ?? '') ?? DateTime.now()).toLocal();

  @override
  void initState() {
    super.initState();
    final existente = widget.existente;
    _titulo = TextEditingController(text: existente?['titulo']?.toString() ?? '');
    _descripcion = TextEditingController(
      text: existente?['descripcion']?.toString() ?? '',
    );
    _lugar = TextEditingController(text: existente?['lugar']?.toString() ?? '');
    _inicio = existente == null
        ? DateTime(widget.diaInicial.year, widget.diaInicial.month,
            widget.diaInicial.day, 18)
        : _fecha(existente['empieza_en']);
    _fin = existente == null
        ? _inicio.add(const Duration(hours: 1))
        : _fecha(existente['termina_en']);
    _area = existente?['area_responsable']?.toString() ??
        (widget.areas.isEmpty ? 'Directiva general' : widget.areas.first);
    _areasDisponibles = [...widget.areas];
    if (!_areasDisponibles.contains(_area)) _areasDisponibles.add(_area);
  }

  @override
  void dispose() {
    _titulo.dispose();
    _descripcion.dispose();
    _lugar.dispose();
    super.dispose();
  }

  String _textoFecha(DateTime fecha) =>
      '${fecha.day.toString().padLeft(2, '0')}/${fecha.month.toString().padLeft(2, '0')}/${fecha.year} · ${fecha.hour.toString().padLeft(2, '0')}:${fecha.minute.toString().padLeft(2, '0')}';

  Future<void> _elegirFechaHora({
    required DateTime fecha,
    required ValueChanged<DateTime> alCambiar,
  }) async {
    final nuevaFecha = await showDatePicker(
      context: context,
      initialDate: fecha,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (nuevaFecha == null || !mounted) return;
    final nuevaHora = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(fecha),
    );
    if (nuevaHora == null || !mounted) return;
    setState(() => alCambiar(DateTime(
      nuevaFecha.year,
      nuevaFecha.month,
      nuevaFecha.day,
      nuevaHora.hour,
      nuevaHora.minute,
    )));
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
        constraints: const BoxConstraints(maxWidth: 560),
        title: Text(widget.existente == null
            ? 'Agendar actividad'
            : 'Editar actividad'),
        content: SizedBox(
          width: double.maxFinite,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  controller: _titulo,
                  autofocus: true,
                  maxLength: 160,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(
                    labelText: 'Nombre de la actividad',
                  ),
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  initialValue: _area,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Área responsable',
                  ),
                  items: _areasDisponibles
                      .map((nombre) => DropdownMenuItem(
                            value: nombre,
                            child: Text(nombre, overflow: TextOverflow.ellipsis),
                          ))
                      .toList(),
                  onChanged: (value) {
                    if (value != null) setState(() => _area = value);
                  },
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _lugar,
                  maxLength: 300,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(
                    labelText: 'Lugar (opcional)',
                    prefixIcon: Icon(Icons.location_on_outlined),
                  ),
                ),
                TextField(
                  controller: _descripcion,
                  minLines: 2,
                  maxLines: 5,
                  maxLength: 5000,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(
                    labelText: 'Detalles de la actividad',
                    alignLabelWithHint: true,
                  ),
                ),
                const SizedBox(height: 12),
                OutlinedButton(
                  onPressed: () => _elegirFechaHora(
                    fecha: _inicio,
                    alCambiar: (valor) => _inicio = valor,
                  ),
                  child: _filaFecha('Empieza', _inicio),
                ),
                const SizedBox(height: 8),
                OutlinedButton(
                  onPressed: () => _elegirFechaHora(
                    fecha: _fin,
                    alCambiar: (valor) => _fin = valor,
                  ),
                  child: _filaFecha('Termina', _fin),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancelar'),
          ),
          FilledButton.icon(
            onPressed: () => Navigator.pop(context, {
              'titulo': _titulo.text.trim(),
              'descripcion': _descripcion.text.trim(),
              'lugar': _lugar.text.trim(),
              'area_responsable': _area,
              'inicio': _inicio,
              'fin': _fin,
            }),
            icon: const Icon(Icons.save_outlined),
            label: const Text('Guardar'),
          ),
        ],
      );

  Widget _filaFecha(String etiqueta, DateTime fecha) => Row(
        children: [
          const Icon(Icons.schedule_outlined),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              '$etiqueta: ${_textoFecha(fecha)}',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.left,
            ),
          ),
        ],
      );
}

class _DialogoResultadoActividad extends StatefulWidget {
  const _DialogoResultadoActividad();

  @override
  State<_DialogoResultadoActividad> createState() =>
      _DialogoResultadoActividadState();
}

class _DialogoResultadoActividadState extends State<_DialogoResultadoActividad> {
  final _resultado = TextEditingController();

  @override
  void dispose() {
    _resultado.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('Registrar qué se hizo'),
        content: TextField(
          controller: _resultado,
          autofocus: true,
          minLines: 3,
          maxLines: 8,
          maxLength: 5000,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(
            labelText: 'Resumen de la actividad',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Volver'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, _resultado.text.trim()),
            child: const Text('Guardar resultado'),
          ),
        ],
      );
}

class _CalendarioOrganizacionScreenState
    extends State<CalendarioOrganizacionScreen> {
  final _db = Supabase.instance.client;
  List<Map<String, dynamic>> _eventos = [];
  List<String> _areas = ['Directiva general'];
  DateTime _mes = DateTime(DateTime.now().year, DateTime.now().month);
  DateTime _diaSeleccionado = DateTime(
    DateTime.now().year,
    DateTime.now().month,
    DateTime.now().day,
  );
  bool _cargando = true;
  bool _cargandoEventos = false;
  bool _puedeAgendar = false;
  bool _esEditorGeneral = false;
  bool _guardando = false;
  bool _esPropietario = false;
  String? _eventoInicialId;
  String? _miembroId;
  List<Map<String, dynamic>> _misCargos = [];
  String _nombreUsuario = 'Miembro de la directiva';
  String? _error;

  String? get _usuarioId => _db.auth.currentUser?.id;

  @override
  void initState() {
    super.initState();
    _eventoInicialId = widget.eventoId;
    _cargarInicial();
  }

  Future<void> _cargarInicial() async {
    try {
      final uid = _usuarioId;
      if (uid == null) throw Exception('Inicia sesión para ver el calendario.');
      final membresia = await _db
          .from('organizacion_miembros')
          .select('id, rol')
          .eq('organizacion_id', widget.organizacionId)
          .eq('usuario_id', uid)
          .eq('estado', 'activo')
          .maybeSingle();
      if (membresia == null) {
        throw Exception('Solo los miembros activos pueden ver este calendario.');
      }

      final eventoInicialId = _eventoInicialId;
      if (eventoInicialId != null) {
        try {
          final eventoInicial = await _db
              .from('organizacion_calendario_actividades')
              .select('empieza_en')
              .eq('organizacion_id', widget.organizacionId)
              .eq('id', eventoInicialId)
              .maybeSingle();
          if (eventoInicial != null) {
            final fecha = _dia(eventoInicial['empieza_en']);
            _mes = DateTime(fecha.year, fecha.month);
            _diaSeleccionado = DateTime(fecha.year, fecha.month, fecha.day);
          }
        } catch (_) {}
      }

      final puedeAgendar = await _db.rpc(
        'coral_calendario_puede_agendar',
        params: {'p_organizacion_id': widget.organizacionId},
      ) as bool;
      final editorGeneral = await _db.rpc(
        'coral_puede_gestionar_tareas',
        params: {'p_organizacion_id': widget.organizacionId},
      ) as bool;

      final miembroId = membresia['id'].toString();
      final esPropietario =
          membresia['rol']?.toString().toLowerCase() == 'propietario';
      final cargos = List<Map<String, dynamic>>.from(
        await _db
            .from('organizacion_cargos_directiva')
            .select('id, nombre')
            .eq('organizacion_id', widget.organizacionId)
            .eq('asignado_miembro_id', miembroId),
      );
      final apoyos = await _db
          .from('organizacion_cargo_apoyos')
          .select('cargo_id')
          .eq('organizacion_id', widget.organizacionId)
          .eq('organizacion_miembro_id', miembroId);
      final apoyoIds = apoyos.map((fila) => fila['cargo_id'].toString()).toSet();
      if (apoyoIds.isNotEmpty) {
        cargos.addAll(
          List<Map<String, dynamic>>.from(
            await _db
                .from('organizacion_cargos_directiva')
                .select('id, nombre')
                .eq('organizacion_id', widget.organizacionId)
                .inFilter('id', apoyoIds.toList()),
          ),
        );
      }

      var nombreUsuario = _db.auth.currentUser?.email?.split('@').first ?? '';
      try {
        final perfil = await _db
            .from('perfiles_miembros')
            .select('nombre_completo')
            .eq('usuario_id', uid)
            .maybeSingle();
        final nombrePerfil = perfil?['nombre_completo']?.toString().trim();
        if (nombrePerfil?.isNotEmpty == true) nombreUsuario = nombrePerfil!;
      } catch (_) {}

      if (!mounted) return;
      if (nombreUsuario.trim().length < 2) {
        nombreUsuario = 'Miembro de la directiva';
      }
      setState(() {
        _puedeAgendar = puedeAgendar;
        _esEditorGeneral = editorGeneral;
        _esPropietario = esPropietario;
        _miembroId = miembroId;
        _misCargos = cargos;
        _areas = {
          'Directiva general',
          ...cargos
              .map((cargo) => cargo['nombre']?.toString().trim() ?? '')
              .where((nombre) => nombre.isNotEmpty),
        }.toList();
        _nombreUsuario = nombreUsuario.isEmpty
            ? 'Miembro de la directiva'
            : nombreUsuario;
        _cargando = false;
      });
      await _cargarEventos();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.toString().replaceFirst('Exception: ', '');
        _cargando = false;
      });
    }
  }

  Future<void> _cargarEventos({bool mostrarCarga = false}) async {
    if (mostrarCarga && mounted) setState(() => _cargandoEventos = true);
    try {
      final inicioMes = DateTime(_mes.year, _mes.month);
      final finMes = DateTime(_mes.year, _mes.month + 1);
      final filas = await _db
          .from('organizacion_calendario_actividades')
          .select(
            'id, titulo, descripcion, lugar, area_responsable, empieza_en, termina_en, estado, resultado, creado_por, creado_por_nombre',
          )
          .eq('organizacion_id', widget.organizacionId)
          .lt('empieza_en', finMes.toUtc().toIso8601String())
          .or('termina_en.is.null,termina_en.gte.${inicioMes.toUtc().toIso8601String()}')
          .order('empieza_en');
      if (!mounted) return;
      setState(() {
        _eventos = List<Map<String, dynamic>>.from(filas);
        _cargandoEventos = false;
      });
      final eventoInicialId = _eventoInicialId;
      if (eventoInicialId != null) {
        Map<String, dynamic>? eventoInicial;
        for (final evento in _eventos) {
          if (evento['id'].toString() == eventoInicialId) {
            eventoInicial = evento;
            break;
          }
        }
        _eventoInicialId = null;
        if (eventoInicial != null) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) _detalleEvento(eventoInicial!);
          });
        }
      }
    } catch (error) {
      if (!mounted) return;
      setState(() => _cargandoEventos = false);
      _mensaje('No se pudo cargar el calendario: $error');
    }
  }

  Future<void> _cambiarMes(int cambio) async {
    setState(() {
      _mes = DateTime(_mes.year, _mes.month + cambio);
      _diaSeleccionado = DateTime(_mes.year, _mes.month, 1);
    });
    await _cargarEventos(mostrarCarga: true);
  }

  DateTime _dia(Object? value) =>
      (DateTime.tryParse(value?.toString() ?? '') ?? DateTime.now()).toLocal();

  List<Map<String, dynamic>> _eventosDelDia(DateTime fecha) {
    final dia = DateTime(fecha.year, fecha.month, fecha.day);
    final resultado = _eventos.where((evento) {
      final inicio = _dia(evento['empieza_en']);
      final fin = evento['termina_en'] == null
          ? inicio
          : _dia(evento['termina_en']);
      final diaInicio = DateTime(inicio.year, inicio.month, inicio.day);
      final diaFin = DateTime(fin.year, fin.month, fin.day);
      return !dia.isBefore(diaInicio) && !dia.isAfter(diaFin);
    }).toList();
    resultado.sort((a, b) => _dia(a['empieza_en']).compareTo(_dia(b['empieza_en'])));
    return resultado;
  }

  String _nombreMes(DateTime fecha) {
    const meses = [
      'enero', 'febrero', 'marzo', 'abril', 'mayo', 'junio',
      'julio', 'agosto', 'septiembre', 'octubre', 'noviembre', 'diciembre',
    ];
    final nombre = meses[fecha.month - 1];
    return '${nombre[0].toUpperCase()}${nombre.substring(1)} ${fecha.year}';
  }

  String _fechaHora(Object? value) {
    final fecha = _dia(value);
    return '${fecha.day.toString().padLeft(2, '0')}/${fecha.month.toString().padLeft(2, '0')}/${fecha.year} · ${fecha.hour.toString().padLeft(2, '0')}:${fecha.minute.toString().padLeft(2, '0')}';
  }

  String _estado(String? estado) => switch (estado) {
        'realizada' => 'Realizada',
        'cancelada' => 'Cancelada',
        _ => 'Programada',
      };

  bool _puedeEditar(Map<String, dynamic> evento) =>
      _esEditorGeneral || evento['creado_por']?.toString() == _usuarioId;

  Future<void> _formularioEvento([Map<String, dynamic>? existente]) async {
    final datos = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => _FormularioEventoDialog(
        existente: existente,
        diaInicial: _diaSeleccionado,
        areas: _areas,
      ),
    );
    if (!mounted || datos == null) return;
    final inicio = datos['inicio'] as DateTime;
    final fin = datos['fin'] as DateTime;
    if ((datos['titulo'] as String).length < 3) {
      _mensaje('Escribe un nombre de al menos 3 caracteres.');
      return;
    }
    if (!fin.isAfter(inicio)) {
      _mensaje('La hora de término debe ser posterior a la de inicio.');
      return;
    }
    final uid = _usuarioId;
    if (uid == null) return;
    final datosParaGuardar = <String, dynamic>{
      'titulo': datos['titulo'],
      'descripcion': datos['descripcion'],
      'lugar': datos['lugar'],
      'area_responsable': datos['area_responsable'],
      'empieza_en': inicio.toUtc().toIso8601String(),
      'termina_en': fin.toUtc().toIso8601String(),
    };
    setState(() => _guardando = true);
    try {
      if (existente == null) {
        await _db.from('organizacion_calendario_actividades').insert({
          ...datosParaGuardar,
          'organizacion_id': widget.organizacionId,
          'creado_por': uid,
          'creado_por_nombre': _nombreUsuario,
        });
      } else {
        await _db
            .from('organizacion_calendario_actividades')
            .update({
              ...datosParaGuardar,
              'updated_at': DateTime.now().toUtc().toIso8601String(),
            })
            .eq('id', existente['id'].toString());
      }
      await _cargarEventos();
      _mensaje(existente == null ? 'Actividad agregada al calendario.' : 'Actividad actualizada.');
    } catch (error) {
      _mensaje('No se pudo guardar la actividad: $error');
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  Future<void> _solicitarApoyoLogistica(
    Map<String, dynamic> evento,
  ) async {
    if (!_puedeAgendar || evento['estado'] == 'cancelada' || _guardando) return;
    final opcionesCargo = <Map<String, dynamic>>[
      if (_esPropietario)
        {'id': '__primer_lider__', 'nombre': 'Primer líder'},
      ..._misCargos,
    ];
    if (opcionesCargo.isEmpty) {
      _mensaje('Tu cuenta no tiene una cartera asignada para enviar la solicitud.');
      return;
    }
    var cargoId = opcionesCargo.first['id'].toString();
    final cargoInicial = widget.cargoId;
    if (cargoInicial != null &&
        opcionesCargo.any((cargo) => cargo['id'].toString() == cargoInicial)) {
      cargoId = cargoInicial;
    }
    final servicios = <String>{};
    final detalle = TextEditingController();
    final enviar = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, refrescar) => AlertDialog(
          insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
          title: Text('Solicitar apoyo de Logística · ${evento['titulo']}'),
          content: SizedBox(
            width: 520,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  DropdownButtonFormField<String>(
                    initialValue: cargoId,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Cartera que solicita el servicio',
                    ),
                    items: opcionesCargo
                        .map(
                          (cargo) => DropdownMenuItem<String>(
                            value: cargo['id'].toString(),
                            child: Text(cargo['nombre'].toString()),
                          ),
                        )
                        .toList(),
                    onChanged: (value) {
                      if (value != null) refrescar(() => cargoId = value);
                    },
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '¿Qué necesita la actividad?',
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    value: servicios.contains('transporte'),
                    title: const Text('Transporte de personas o materiales'),
                    onChanged: (value) => refrescar(() {
                      if (value == true) {
                        servicios.add('transporte');
                      } else {
                        servicios.remove('transporte');
                      }
                    }),
                  ),
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    value: servicios.contains('materiales'),
                    title: const Text('Sillas, mesas y materiales'),
                    onChanged: (value) => refrescar(() {
                      if (value == true) {
                        servicios.add('materiales');
                      } else {
                        servicios.remove('materiales');
                      }
                    }),
                  ),
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    value: servicios.contains('iluminacion'),
                    title: const Text('Iluminación y montaje'),
                    onChanged: (value) => refrescar(() {
                      if (value == true) {
                        servicios.add('iluminacion');
                      } else {
                        servicios.remove('iluminacion');
                      }
                    }),
                  ),
                  TextField(
                    controller: detalle,
                    minLines: 2,
                    maxLines: 4,
                    maxLength: 2000,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: const InputDecoration(
                      labelText: 'Detalles para Logística',
                      hintText: 'Cantidad de personas, horarios o necesidades específicas.',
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
              icon: const Icon(Icons.send_outlined),
              label: const Text('Enviar a Logística'),
            ),
          ],
        ),
      ),
    );
    if (enviar != true || !mounted) {
      detalle.dispose();
      return;
    }
    if (servicios.isEmpty) {
      detalle.dispose();
      _mensaje('Selecciona al menos un servicio que necesites.');
      return;
    }
    setState(() => _guardando = true);
    try {
      await _db.rpc(
        'coral_logistica_crear_solicitud',
        params: {
          'p_actividad_id': evento['id'],
          'p_cargo_id': cargoId == '__primer_lider__' ? null : cargoId,
          'p_servicios': servicios.toList(),
          'p_detalle': detalle.text.trim(),
        },
      );
      _mensaje('La solicitud fue enviada al encargado de Logística.');
    } catch (error) {
      _mensaje('No se pudo enviar la solicitud: $error');
    } finally {
      detalle.dispose();
      if (mounted) setState(() => _guardando = false);
    }
  }

  Future<void> _detalleEvento(Map<String, dynamic> evento) async {
    List<Map<String, dynamic>> solicitudesLogistica = [];
    final miembroId = _miembroId;
    if (miembroId != null) {
      try {
        final filas = await _db
            .from('organizacion_logistica_solicitudes')
            .select(
              'id, cargo_solicitante_nombre, servicios, detalle, estado, respuesta_logistica',
            )
            .eq('actividad_id', evento['id'].toString())
            .eq('solicitante_miembro_id', miembroId)
            .order('creada_en', ascending: false);
        solicitudesLogistica = List<Map<String, dynamic>>.from(filas);
      } catch (_) {
        // El calendario sigue abriendo aunque todavía no esté aplicada la migración.
      }
    }
    if (!mounted) return;
    final accion = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
        title: Text(evento['titulo'].toString()),
        content: SingleChildScrollView(
          child: SizedBox(
            width: 460,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _datoDetalle('Estado', _estado(evento['estado']?.toString())),
                _datoDetalle('Área responsable', evento['area_responsable'].toString()),
                _datoDetalle('Empieza', _fechaHora(evento['empieza_en'])),
                if (evento['termina_en'] != null)
                  _datoDetalle('Termina', _fechaHora(evento['termina_en'])),
                if ((evento['lugar']?.toString() ?? '').trim().isNotEmpty)
                  _datoDetalle('Lugar', evento['lugar'].toString()),
                if ((evento['descripcion']?.toString() ?? '').trim().isNotEmpty)
                  _datoDetalle('Detalles', evento['descripcion'].toString()),
                _datoDetalle('Agendada por', evento['creado_por_nombre'].toString()),
                if (evento['estado'] == 'realizada')
                  _datoDetalle('Qué se hizo', evento['resultado'].toString()),
                if (solicitudesLogistica.isNotEmpty) ...[
                  const Divider(),
                  Text(
                    'Mis solicitudes a Logística',
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                  ...solicitudesLogistica.map((solicitud) => Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Text(
                          '${solicitud['cargo_solicitante_nombre']} · ${solicitud['estado']}\n'
                          'Servicios: ${(solicitud['servicios'] as List? ?? const []).join(', ')}'
                          '${solicitud['respuesta_logistica']?.toString().trim().isNotEmpty == true ? '\nRespuesta: ${solicitud['respuesta_logistica']}' : ''}',
                        ),
                      )),
                ],
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cerrar'),
          ),
          if (_puedeAgendar && evento['estado'] != 'cancelada')
            TextButton.icon(
              onPressed: () => Navigator.pop(dialogContext, 'solicitar_logistica'),
              icon: const Icon(Icons.local_shipping_outlined),
              label: const Text('Solicitar apoyo a Logística'),
            ),
          if (_puedeEditar(evento) && evento['estado'] != 'cancelada') ...[
            if (evento['estado'] != 'realizada')
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, 'realizada'),
                child: const Text('Marcar realizada'),
              ),
            TextButton.icon(
              onPressed: () => Navigator.pop(dialogContext, 'editar'),
              icon: const Icon(Icons.edit_outlined),
              label: const Text('Editar'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, 'cancelar'),
              child: const Text('Cancelar actividad'),
            ),
          ],
        ],
      ),
    );
    if (!mounted || accion == null) return;
    if (accion == 'editar') {
      await _formularioEvento(evento);
    } else if (accion == 'realizada') {
      await _marcarRealizada(evento);
    } else if (accion == 'cancelar') {
      await _cambiarEstado(evento, 'cancelada');
    } else if (accion == 'solicitar_logistica') {
      await _solicitarApoyoLogistica(evento);
    }
  }

  Widget _datoDetalle(String etiqueta, String valor) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(etiqueta, style: const TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 2),
            Text(valor),
          ],
        ),
      );

  Future<void> _marcarRealizada(Map<String, dynamic> evento) async {
    final valor = await showDialog<String>(
      context: context,
      builder: (_) => const _DialogoResultadoActividad(),
    );
    if (!mounted || valor == null) return;
    if (valor.trim().length < 3) {
      _mensaje('Escribe un resumen breve de lo que se hizo.');
      return;
    }
    await _actualizarEvento(evento, {'estado': 'realizada', 'resultado': valor.trim()});
  }

  Future<void> _cambiarEstado(
    Map<String, dynamic> evento,
    String estado,
  ) async {
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Cancelar actividad'),
        content: const Text('La actividad quedará visible en el calendario como cancelada.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Volver'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Confirmar'),
          ),
        ],
      ),
    );
    if (confirmar == true) await _actualizarEvento(evento, {'estado': estado});
  }

  Future<void> _actualizarEvento(
    Map<String, dynamic> evento,
    Map<String, dynamic> cambios,
  ) async {
    if (!mounted) return;
    setState(() => _guardando = true);
    try {
      await _db
          .from('organizacion_calendario_actividades')
          .update({
            ...cambios,
            'updated_at': DateTime.now().toUtc().toIso8601String(),
          })
          .eq('id', evento['id'].toString());
      await _cargarEventos();
      _mensaje(cambios['estado'] == 'cancelada'
          ? 'Actividad cancelada.'
          : 'Resultado guardado en el calendario.');
    } catch (error) {
      _mensaje('No se pudo actualizar la actividad: $error');
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  void _mensaje(String texto) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(texto)));
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_cargando) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (_error != null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Calendario general')),
        body: Center(child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(_error!, textAlign: TextAlign.center),
        )),
      );
    }

    final eventosDia = _eventosDelDia(_diaSeleccionado);
    final diasMes = DateTime(_mes.year, _mes.month + 1, 0).day;
    final desplazamiento = DateTime(_mes.year, _mes.month, 1).weekday - 1;
    final celdas = ((desplazamiento + diasMes + 6) ~/ 7) * 7;

    return Scaffold(
      appBar: AppBar(title: const Text('Calendario general')),
      floatingActionButton: _puedeAgendar
          ? FloatingActionButton.extended(
              onPressed: _guardando ? null : () => _formularioEvento(),
              icon: const Icon(Icons.add),
              label: const Text('Agendar'),
            )
          : null,
      body: RefreshIndicator(
        onRefresh: () => _cargarEventos(mostrarCarga: true),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 100),
          children: [
            Row(
              children: [
                IconButton(
                  tooltip: 'Mes anterior',
                  onPressed: () => _cambiarMes(-1),
                  icon: const Icon(Icons.chevron_left),
                ),
                Expanded(
                  child: Text(
                    _nombreMes(_mes),
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
                IconButton(
                  tooltip: 'Mes siguiente',
                  onPressed: () => _cambiarMes(1),
                  icon: const Icon(Icons.chevron_right),
                ),
              ],
            ),
            Row(
              children: const [
                'L', 'M', 'X', 'J', 'V', 'S', 'D',
              ].map((dia) => Expanded(
                    child: Center(
                      child: Padding(
                        padding: EdgeInsets.symmetric(vertical: 8),
                        child: Text(dia, style: TextStyle(fontWeight: FontWeight.bold)),
                      ),
                    ),
                  )).toList(),
            ),
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: celdas,
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 7,
                mainAxisSpacing: 4,
                crossAxisSpacing: 4,
                childAspectRatio: 1.2,
              ),
              itemBuilder: (context, index) {
                final fecha = DateTime(_mes.year, _mes.month, index - desplazamiento + 1);
                final enMes = fecha.month == _mes.month;
                final seleccionado = fecha.year == _diaSeleccionado.year &&
                    fecha.month == _diaSeleccionado.month &&
                    fecha.day == _diaSeleccionado.day;
                final tieneEventos = _eventosDelDia(fecha).isNotEmpty;
                return InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () {
                    if (!enMes) {
                      setState(() {
                        _mes = DateTime(fecha.year, fecha.month);
                        _diaSeleccionado = fecha;
                      });
                      _cargarEventos(mostrarCarga: true);
                    } else {
                      setState(() => _diaSeleccionado = fecha);
                    }
                  },
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: seleccionado
                          ? Theme.of(context).colorScheme.primaryContainer
                          : null,
                      borderRadius: BorderRadius.circular(12),
                      border: seleccionado
                          ? Border.all(color: Theme.of(context).colorScheme.primary)
                          : null,
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          fecha.day.toString(),
                          style: TextStyle(
                            color: enMes ? null : Theme.of(context).disabledColor,
                            fontWeight: seleccionado ? FontWeight.bold : null,
                          ),
                        ),
                        const SizedBox(height: 3),
                        if (tieneEventos)
                          Container(
                            width: 6,
                            height: 6,
                            decoration: BoxDecoration(
                              color: Theme.of(context).colorScheme.primary,
                              shape: BoxShape.circle,
                            ),
                          )
                        else
                          const SizedBox(height: 6),
                      ],
                    ),
                  ),
                );
              },
            ),
            const SizedBox(height: 16),
            Text(
              '${_diaSeleccionado.day.toString().padLeft(2, '0')}/${_diaSeleccionado.month.toString().padLeft(2, '0')}/${_diaSeleccionado.year}',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            if (_cargandoEventos)
              const LinearProgressIndicator()
            else if (eventosDia.isEmpty)
              const Card(
                child: Padding(
                  padding: EdgeInsets.all(16),
                  child: Text('No hay actividades agendadas para este día.'),
                ),
              )
            else
              ...eventosDia.map((evento) => Card(
                    child: ListTile(
                      leading: Icon(
                        evento['estado'] == 'realizada'
                            ? Icons.check_circle_outline
                            : evento['estado'] == 'cancelada'
                                ? Icons.event_busy_outlined
                                : Icons.event_outlined,
                      ),
                      title: Text(evento['titulo'].toString()),
                      subtitle: Text(
                        '${_fechaHora(evento['empieza_en'])}${evento['termina_en'] == null ? '' : ' – ${_fechaHora(evento['termina_en'])}'}\n${evento['area_responsable']} · ${_estado(evento['estado']?.toString())}',
                      ),
                      isThreeLine: true,
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => _detalleEvento(evento),
                    ),
                  )),
            if (!_puedeAgendar)
              const Padding(
                padding: EdgeInsets.only(top: 16),
                child: Text('Vista de solo lectura para miembros de la organización.'),
              ),
          ],
        ),
      ),
    );
  }
}
