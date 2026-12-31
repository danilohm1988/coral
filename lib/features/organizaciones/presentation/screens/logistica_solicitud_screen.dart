import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class LogisticaSolicitudScreen extends StatefulWidget {
  const LogisticaSolicitudScreen({
    super.key,
    required this.organizacionId,
    required this.cargoId,
  });

  final String organizacionId;
  final String cargoId;

  @override
  State<LogisticaSolicitudScreen> createState() =>
      _LogisticaSolicitudScreenState();
}

class _LogisticaSolicitudScreenState extends State<LogisticaSolicitudScreen> {
  final _db = Supabase.instance.client;
  final _formKey = GlobalKey<FormState>();
  final _actividad = TextEditingController();
  final _articulo = TextEditingController();
  final _origen = TextEditingController();
  final _destino = TextEditingController();
  final _recibe = TextEditingController();
  final _nota = TextEditingController();
  final Set<String> _servicios = {};
  List<Map<String, dynamic>> _actividades = [];
  String? _actividadSeleccionada;
  bool _cargando = true;
  bool _enviando = false;
  String? _cargoNombre;
  String? _error;
  late DateTime _fechaServicio;

  @override
  void initState() {
    super.initState();
    _fechaServicio = DateTime.now().add(const Duration(days: 1));
    _cargar();
  }

  @override
  void dispose() {
    _actividad.dispose();
    _articulo.dispose();
    _origen.dispose();
    _destino.dispose();
    _recibe.dispose();
    _nota.dispose();
    super.dispose();
  }

  String _normalizar(String texto) => texto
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
      if (uid == null) throw Exception('Inicia sesión para continuar.');
      final resultados = await Future.wait<dynamic>(<Future<dynamic>>[
        _db
            .from('organizacion_miembros')
            .select('id')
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
      ]);
      final miembro = resultados[0] as Map<String, dynamic>?;
      final cargo = resultados[1] as Map<String, dynamic>?;
      if (miembro == null || cargo == null) {
        throw Exception('No se encontró la membresía o la cartera.');
      }
      final esTitular = cargo['asignado_miembro_id']?.toString() ==
          miembro['id'].toString();
      var esApoyo = false;
      if (!esTitular) {
        final apoyo = await _db
            .from('organizacion_cargo_apoyos')
            .select('id')
            .eq('organizacion_id', widget.organizacionId)
            .eq('cargo_id', widget.cargoId)
            .eq('organizacion_miembro_id', miembro['id'].toString())
            .maybeSingle();
        esApoyo = apoyo != null;
      }
      if (!esTitular && !esApoyo) {
        throw Exception('Esta cartera no está asignada a tu perfil.');
      }
      final actividadesRows = await _db
          .from('organizacion_calendario_actividades')
          .select('id, titulo, empieza_en, lugar')
          .eq('organizacion_id', widget.organizacionId)
          .eq('estado', 'programada')
          .gte('empieza_en', DateTime.now().toUtc().toIso8601String())
          .order('empieza_en')
          .limit(100);
      final nombre = cargo['nombre']?.toString() ?? 'Cartera';
      if (_normalizar(nombre) == 'encargado de refrigerio') {
        _servicios.add('transporte');
      }
      if (!mounted) return;
      setState(() {
        _cargoNombre = nombre;
        _actividades = List<Map<String, dynamic>>.from(actividadesRows);
        _cargando = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.toString().replaceFirst('Exception: ', '');
        _cargando = false;
      });
    }
  }

  String _fechaHora(DateTime fecha) =>
      '${fecha.day.toString().padLeft(2, '0')}/${fecha.month.toString().padLeft(2, '0')}/${fecha.year} · ${fecha.hour.toString().padLeft(2, '0')}:${fecha.minute.toString().padLeft(2, '0')}';

  String _mesActualTexto() {
    const meses = [
      '', 'enero', 'febrero', 'marzo', 'abril', 'mayo', 'junio',
      'julio', 'agosto', 'septiembre', 'octubre', 'noviembre', 'diciembre',
    ];
    final ahora = DateTime.now();
    return 'Cumpleaños del mes · ${meses[ahora.month]} ${ahora.year}';
  }

  String _fechaActividad(Object? valor) {
    final fecha = DateTime.tryParse(valor?.toString() ?? '')?.toLocal();
    if (fecha == null) return '';
    return '${fecha.day.toString().padLeft(2, '0')}/${fecha.month.toString().padLeft(2, '0')}/${fecha.year}';
  }

  Future<void> _elegirFechaHora() async {
    final ahora = DateTime.now();
    final fechaMinima = DateTime(ahora.year, ahora.month, ahora.day);
    final fecha = await showDatePicker(
      context: context,
      initialDate: _fechaServicio.isBefore(fechaMinima)
          ? fechaMinima
          : _fechaServicio,
      firstDate: fechaMinima,
      lastDate: DateTime(2100),
    );
    if (fecha == null || !mounted) return;
    final hora = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_fechaServicio),
    );
    if (hora == null || !mounted) return;
    setState(() {
      _fechaServicio = DateTime(
        fecha.year,
        fecha.month,
        fecha.day,
        hora.hour,
        hora.minute,
      );
    });
  }

  Future<void> _enviar() async {
    if (_enviando || !_formKey.currentState!.validate()) return;
    if (_servicios.isEmpty) {
      _mensaje('Selecciona qué apoyo necesitas de Logística.');
      return;
    }
    if (_actividadSeleccionada == null ||
        (_actividadSeleccionada == 'otra' && _actividad.text.trim().length < 3)) {
      _mensaje('Selecciona una actividad o escribe el motivo del pedido.');
      return;
    }
    if (_servicios.contains('transporte') &&
        _fechaServicio.isBefore(DateTime.now())) {
      _mensaje('La fecha y hora del traslado debe ser futura.');
      return;
    }
    setState(() => _enviando = true);
    try {
      await _db.rpc(
        'coral_logistica_crear_solicitud',
        params: {
          'p_cargo_id': widget.cargoId,
          'p_servicios': _servicios.toList(),
          'p_actividad_nombre': _actividad.text.trim(),
          'p_detalle': _nota.text.trim(),
          'p_articulo_traslado': _articulo.text.trim(),
          'p_lugar_origen': _origen.text.trim(),
          'p_lugar_destino': _destino.text.trim(),
          'p_fecha_servicio': _servicios.contains('transporte')
              ? _fechaServicio.toUtc().toIso8601String()
              : null,
          'p_entregar_a': _recibe.text.trim(),
        },
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('La solicitud se envió directamente a Logística.'),
        ),
      );
      context.pop(true);
    } catch (error) {
      _mensaje('No se pudo enviar la solicitud: $error');
    } finally {
      if (mounted) setState(() => _enviando = false);
    }
  }

  void _mensaje(String mensaje) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(mensaje)),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_cargando) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (_error != null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Solicitar apoyo de Logística')),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(_error!, textAlign: TextAlign.center),
          ),
        ),
      );
    }
    final requiereTraslado = _servicios.contains('transporte');
    return Scaffold(
      appBar: AppBar(title: const Text('Solicitar apoyo de Logística')),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Card(
              child: ListTile(
                leading: const Icon(Icons.badge_outlined),
                title: Text(_cargoNombre ?? 'Cartera'),
                subtitle: const Text(
                  'El pedido se enviará directamente al titular de Logística.',
                ),
              ),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              key: ValueKey(_actividadSeleccionada),
              initialValue: _actividadSeleccionada,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'Actividad relacionada',
                helperText: 'Usa el mismo nombre de actividad que ve la organización.',
                border: OutlineInputBorder(),
              ),
              items: [
                DropdownMenuItem<String>(
                  value: 'cumpleanos',
                  child: Text(_mesActualTexto()),
                ),
                ..._actividades.map(
                  (actividad) => DropdownMenuItem<String>(
                    value: 'calendario:${actividad['id']}',
                    child: Text(
                      '${actividad['titulo']} · ${_fechaActividad(actividad['empieza_en'])}',
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
                const DropdownMenuItem<String>(
                  value: 'otra',
                  child: Text('Otra actividad o motivo'),
                ),
              ],
              onChanged: _enviando
                  ? null
                  : (value) {
                      setState(() {
                        _actividadSeleccionada = value;
                        if (value == 'cumpleanos') {
                          _actividad.text = _mesActualTexto();
                        } else if (value?.startsWith('calendario:') == true) {
                          final id = value!.substring('calendario:'.length);
                          final actividad = _actividades.firstWhere(
                            (fila) => fila['id'].toString() == id,
                          );
                          _actividad.text = actividad['titulo'].toString();
                        } else {
                          _actividad.clear();
                        }
                      });
                    },
              validator: (value) => value == null
                  ? 'Selecciona una actividad.'
                  : null,
            ),
            if (_actividadSeleccionada == 'otra') ...[
              const SizedBox(height: 10),
              TextFormField(
                controller: _actividad,
                autofocus: true,
                maxLength: 160,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'Nombre de la actividad o motivo',
                  hintText: 'Ejemplo: llevar la torta para la celebración',
                  border: OutlineInputBorder(),
                ),
                validator: (value) => _actividadSeleccionada == 'otra' &&
                        (value?.trim().length ?? 0) < 3
                    ? 'Describe brevemente para qué es el pedido.'
                    : null,
              ),
            ],
            const SizedBox(height: 8),
            Text(
              'Apoyo que necesitas',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              value: _servicios.contains('transporte'),
              title: const Text('Traslado de personas o cosas'),
              onChanged: _enviando
                  ? null
                  : (value) => setState(() {
                      if (value == true) {
                        _servicios.add('transporte');
                      } else {
                        _servicios.remove('transporte');
                      }
                    }),
            ),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              value: _servicios.contains('materiales'),
              title: const Text('Sillas, mesas y materiales'),
              onChanged: _enviando
                  ? null
                  : (value) => setState(() {
                      if (value == true) {
                        _servicios.add('materiales');
                      } else {
                        _servicios.remove('materiales');
                      }
                    }),
            ),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              value: _servicios.contains('iluminacion'),
              title: const Text('Iluminación y montaje'),
              onChanged: _enviando
                  ? null
                  : (value) => setState(() {
                      if (value == true) {
                        _servicios.add('iluminacion');
                      } else {
                        _servicios.remove('iluminacion');
                      }
                    }),
            ),
            if (requiereTraslado) ...[
              const Divider(height: 28),
              Text(
                'Datos del traslado',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 8),
              TextFormField(
                controller: _articulo,
                maxLength: 160,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: '¿Qué hay que trasladar?',
                  hintText: 'Ejemplo: una torta',
                  prefixIcon: Icon(Icons.inventory_2_outlined),
                  border: OutlineInputBorder(),
                ),
                validator: (value) => requiereTraslado &&
                        (value?.trim().length ?? 0) < 2
                    ? 'Indica qué hay que trasladar.'
                    : null,
              ),
              const SizedBox(height: 8),
              TextFormField(
                controller: _origen,
                maxLength: 300,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'Lugar de inicio',
                  hintText: 'Dónde se recoge',
                  prefixIcon: Icon(Icons.trip_origin_outlined),
                  border: OutlineInputBorder(),
                ),
                validator: (value) => requiereTraslado &&
                        (value?.trim().length ?? 0) < 2
                    ? 'Escribe el lugar de inicio.'
                    : null,
              ),
              const SizedBox(height: 8),
              TextFormField(
                controller: _destino,
                maxLength: 300,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'Lugar de destino',
                  hintText: 'Dónde se entrega',
                  prefixIcon: Icon(Icons.location_on_outlined),
                  border: OutlineInputBorder(),
                ),
                validator: (value) => requiereTraslado &&
                        (value?.trim().length ?? 0) < 2
                    ? 'Escribe el lugar de destino.'
                    : null,
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: _enviando ? null : _elegirFechaHora,
                icon: const Icon(Icons.schedule_outlined),
                label: Text('Fecha y hora: ${_fechaHora(_fechaServicio)}'),
              ),
              const SizedBox(height: 8),
              TextFormField(
                controller: _recibe,
                maxLength: 160,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(
                  labelText: '¿A quién se entrega?',
                  prefixIcon: Icon(Icons.person_outline),
                  border: OutlineInputBorder(),
                ),
                validator: (value) => requiereTraslado &&
                        (value?.trim().length ?? 0) < 2
                    ? 'Indica quién recibirá el traslado.'
                    : null,
              ),
            ],
            const SizedBox(height: 8),
            TextFormField(
              controller: _nota,
              minLines: 2,
              maxLines: 5,
              maxLength: 2000,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'Nota para Logística (opcional)',
                alignLabelWithHint: true,
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: _enviando ? null : _enviar,
              icon: _enviando
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.send_outlined),
              label: const Text('Enviar directamente a Logística'),
            ),
          ],
        ),
      ),
    );
  }
}
