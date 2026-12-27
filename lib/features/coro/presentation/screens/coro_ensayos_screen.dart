import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class CoroEnsayosScreen extends StatefulWidget {
  final String organizacionId;

  const CoroEnsayosScreen({super.key, required this.organizacionId});

  @override
  State<CoroEnsayosScreen> createState() => _CoroEnsayosScreenState();
}

class _CoroEnsayosScreenState extends State<CoroEnsayosScreen> {
  final _supabase = Supabase.instance.client;
  bool _cargando = true;
  bool _puedeGestionar = false;
  bool _puedePasarAsistencia = false;
  bool _guardando = false;
  String? _error;
  List<Map<String, dynamic>> _ensayos = [];
  Map<String, Map<String, dynamic>> _misSolicitudesAusencia = {};

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    setState(() {
      _cargando = true;
      _error = null;
    });
    try {
      final usuarioId = _supabase.auth.currentUser?.id;
      final consultas = await Future.wait<dynamic>(<Future<dynamic>>[
        _supabase.rpc(
          'coral_puede_gestionar_modulo',
          params: {
            'p_organizacion_id': widget.organizacionId,
            'p_modulo': 'coro',
          },
        ),
        _supabase.rpc(
          'coral_puede_pasar_asistencia_coro',
          params: {'p_organizacion_id': widget.organizacionId},
        ),
        _supabase
            .from('coro_ensayos')
            .select('id, titulo, inicia_en, termina_en, lugar, notas')
            .eq('organizacion_id', widget.organizacionId)
            .order('inicia_en'),
        usuarioId == null
            ? Future<Map<String, dynamic>?>.value(null)
            : _supabase
                  .from('organizacion_miembros')
                  .select('id')
                  .eq('organizacion_id', widget.organizacionId)
                  .eq('usuario_id', usuarioId)
                  .eq('estado', 'activo')
                  .maybeSingle(),
      ]);
      final membresia = consultas[3] as Map<String, dynamic>?;
      final miembroId = membresia?['id']?.toString();
      final solicitudes = miembroId == null
          ? <Map<String, dynamic>>[]
          : List<Map<String, dynamic>>.from(
              await _supabase
                  .from('coro_justificaciones_ensayo')
                  .select(
                    'ensayo_id, estado, motivo, respuesta_directora, respondida_en',
                  )
                  .eq('organizacion_id', widget.organizacionId)
                  .eq('organizacion_miembro_id', miembroId),
            );
      if (!mounted) return;
      setState(() {
        _puedeGestionar = consultas[0] as bool;
        _puedePasarAsistencia = consultas[1] as bool;
        _ensayos = List<Map<String, dynamic>>.from(consultas[2] as List);
        _misSolicitudesAusencia = {
          for (final solicitud in solicitudes)
            solicitud['ensayo_id'].toString(): solicitud,
        };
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

  String _fecha(DateTime fecha) =>
      '${fecha.day.toString().padLeft(2, '0')}/${fecha.month.toString().padLeft(2, '0')}/${fecha.year}';

  String _hora(DateTime fecha) =>
      '${fecha.hour.toString().padLeft(2, '0')}:${fecha.minute.toString().padLeft(2, '0')}';

  Future<void> _justificarAusencia(Map<String, dynamic> ensayo) async {
    if (_guardando) return;
    final motivoController = TextEditingController();
    final motivo = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Justificar ausencia'),
        content: SizedBox(
          width: 460,
          child: SingleChildScrollView(
            child: TextField(
              controller: motivoController,
              autofocus: true,
              minLines: 3,
              maxLines: 6,
              maxLength: 1500,
              decoration: const InputDecoration(
                labelText: 'Motivo de la ausencia',
                hintText:
                    'Cuéntales a las directoras por qué no podrás asistir.',
                border: OutlineInputBorder(),
              ),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.pop(dialogContext, motivoController.text.trim()),
            child: const Text('Enviar motivo'),
          ),
        ],
      ),
    );
    motivoController.dispose();
    if (motivo == null) return;
    if (motivo.length < 5) {
      _mensaje('Escribe un motivo de al menos 5 caracteres.');
      return;
    }
    setState(() => _guardando = true);
    try {
      final resultado = await _supabase.rpc(
        'coral_justificar_ausencia_ensayo',
        params: {
          'p_organizacion_id': widget.organizacionId,
          'p_ensayo_id': ensayo['id'].toString(),
          'p_motivo': motivo,
        },
      );
      final estado = resultado.toString();
      if (!mounted) return;
      setState(() {
        _misSolicitudesAusencia[ensayo['id'].toString()] = {
          'ensayo_id': ensayo['id'].toString(),
          'estado': estado,
          'motivo': motivo,
          'respuesta_directora': null,
          'respondida_en': null,
        };
      });
      if (estado == 'justificada') {
        _mensaje(
          'Motivo enviado. Tu ausencia quedó justificada; las directoras podrán responderte.',
        );
      } else {
        _mensaje(
          'Eres parte del coral y tienes que esforzarte a asistir; contamos '
          'con tu apoyo. Esta vez tu ausencia quedó marcada como ausente.',
        );
      }
    } catch (e) {
      _mensaje('No se pudo justificar la ausencia: $e');
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  Future<void> _crear([Map<String, dynamic>? existente]) async {
    final iniciaExistente = existente == null
        ? null
        : DateTime.parse(existente['inicia_en'].toString()).toLocal();
    final terminaExistente = existente == null
        ? null
        : DateTime.parse(existente['termina_en'].toString()).toLocal();
    final titulo = TextEditingController(
      text: existente?['titulo']?.toString() ?? 'Ensayo del coro',
    );
    final lugar = TextEditingController(
      text: existente?['lugar']?.toString() ?? '',
    );
    final notas = TextEditingController(
      text: existente?['notas']?.toString() ?? '',
    );
    var fecha = iniciaExistente ?? DateTime.now().add(const Duration(days: 1));
    var inicio = iniciaExistente == null
        ? const TimeOfDay(hour: 19, minute: 0)
        : TimeOfDay.fromDateTime(iniciaExistente);
    var fin = terminaExistente == null
        ? const TimeOfDay(hour: 21, minute: 0)
        : TimeOfDay.fromDateTime(terminaExistente);
    final guardar = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, refrescar) => AlertDialog(
          title: Text(existente == null ? 'Programar ensayo' : 'Editar ensayo'),
          content: SizedBox(
            width: 480,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: titulo,
                    decoration: const InputDecoration(labelText: 'Nombre'),
                  ),
                  TextField(
                    controller: lugar,
                    decoration: const InputDecoration(labelText: 'Lugar'),
                  ),
                  const SizedBox(height: 12),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Fecha'),
                    subtitle: Text(_fecha(fecha)),
                    trailing: const Icon(Icons.calendar_month_outlined),
                    onTap: () async {
                      final elegida = await showDatePicker(
                        context: context,
                        initialDate: fecha,
                        firstDate: DateTime.now(),
                        lastDate: DateTime.now().add(const Duration(days: 730)),
                      );
                      if (elegida != null) {
                        refrescar(() => fecha = elegida);
                      }
                    },
                  ),
                  Row(
                    children: [
                      Expanded(
                        child: ListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text('Inicio'),
                          subtitle: Text(inicio.format(context)),
                          onTap: () async {
                            final elegida = await showTimePicker(
                              context: context,
                              initialTime: inicio,
                            );
                            if (elegida != null) {
                              refrescar(() => inicio = elegida);
                            }
                          },
                        ),
                      ),
                      Expanded(
                        child: ListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text('Fin'),
                          subtitle: Text(fin.format(context)),
                          onTap: () async {
                            final elegida = await showTimePicker(
                              context: context,
                              initialTime: fin,
                            );
                            if (elegida != null) {
                              refrescar(() => fin = elegida);
                            }
                          },
                        ),
                      ),
                    ],
                  ),
                  TextField(
                    controller: notas,
                    minLines: 2,
                    maxLines: 4,
                    decoration: const InputDecoration(
                      labelText: 'Notas (opcional)',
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
              child: const Text('Guardar'),
            ),
          ],
        ),
      ),
    );
    if (guardar != true) {
      titulo.dispose();
      lugar.dispose();
      notas.dispose();
      return;
    }
    final usuarioId = _supabase.auth.currentUser?.id;
    if (usuarioId == null ||
        titulo.text.trim().length < 2 ||
        lugar.text.trim().length < 2) {
      _mensaje('Completa el nombre y el lugar del ensayo.');
      titulo.dispose();
      lugar.dispose();
      notas.dispose();
      return;
    }
    final inicia = DateTime(
      fecha.year,
      fecha.month,
      fecha.day,
      inicio.hour,
      inicio.minute,
    );
    final termina = DateTime(
      fecha.year,
      fecha.month,
      fecha.day,
      fin.hour,
      fin.minute,
    );
    if (!termina.isAfter(inicia)) {
      _mensaje('La hora de fin debe ser posterior a la hora de inicio.');
      titulo.dispose();
      lugar.dispose();
      notas.dispose();
      return;
    }
    setState(() => _guardando = true);
    try {
      final datos = {
        'organizacion_id': widget.organizacionId,
        'titulo': titulo.text.trim(),
        'inicia_en': inicia.toUtc().toIso8601String(),
        'termina_en': termina.toUtc().toIso8601String(),
        'lugar': lugar.text.trim(),
        'notas': notas.text.trim().isEmpty ? null : notas.text.trim(),
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      };
      if (existente == null) {
        datos['creado_por'] = usuarioId;
        await _supabase.from('coro_ensayos').insert(datos);
      } else {
        await _supabase
            .from('coro_ensayos')
            .update(datos)
            .eq('id', existente['id']);
      }
      await _cargar();
      _mensaje(
        existente == null ? 'Ensayo programado.' : 'Ensayo actualizado.',
      );
    } catch (e) {
      _mensaje('No se pudo programar: $e');
    } finally {
      titulo.dispose();
      lugar.dispose();
      notas.dispose();
      if (mounted) setState(() => _guardando = false);
    }
  }

  Future<void> _cancelar(Map<String, dynamic> ensayo) async {
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Cancelar ensayo'),
        content: Text('¿Quieres quitar “${ensayo['titulo']}” del calendario?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Volver'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Cancelar ensayo'),
          ),
        ],
      ),
    );
    if (confirmar != true) return;
    try {
      await _supabase
          .from('coro_ensayos')
          .delete()
          .eq('id', ensayo['id'].toString());
      await _cargar();
      _mensaje('Ensayo cancelado.');
    } catch (e) {
      _mensaje('No se pudo cancelar: $e');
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
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Ensayos del coro'),
      actions: [
        IconButton(
          tooltip: 'Actualizar',
          onPressed: _cargando ? null : _cargar,
          icon: const Icon(Icons.refresh),
        ),
      ],
    ),
    floatingActionButton: _puedeGestionar
        ? FloatingActionButton.extended(
            onPressed: _guardando ? null : _crear,
            icon: const Icon(Icons.add),
            label: const Text('Programar'),
          )
        : null,
    body: _cargando
        ? const Center(child: CircularProgressIndicator())
        : _error != null
        ? Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(_error!, textAlign: TextAlign.center),
                  const SizedBox(height: 12),
                  FilledButton(
                    onPressed: _cargar,
                    child: const Text('Reintentar'),
                  ),
                ],
              ),
            ),
          )
        : _ensayos.isEmpty
        ? const Center(child: Text('Todavía no hay ensayos programados.'))
        : ListView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: _ensayos.length,
            itemBuilder: (context, index) {
              final ensayo = _ensayos[index];
              final inicia = DateTime.parse(
                ensayo['inicia_en'].toString(),
              ).toLocal();
              final termina = DateTime.parse(
                ensayo['termina_en'].toString(),
              ).toLocal();
              final solicitud =
                  _misSolicitudesAusencia[ensayo['id'].toString()];
              final estadoSolicitud = solicitud?['estado']?.toString();
              final respuestaDirectora = solicitud?['respuesta_directora']
                  ?.toString();
              return Card(
                child: Column(
                  children: [
                    ListTile(
                      leading: const CircleAvatar(
                        child: Icon(Icons.music_note_outlined),
                      ),
                      title: Text(ensayo['titulo'].toString()),
                      subtitle: Text(
                        '${_fecha(inicia)} · ${_hora(inicia)}–${_hora(termina)}\n'
                        '${ensayo['lugar']}'
                        '${ensayo['notas'] == null ? '' : '\n${ensayo['notas']}'}',
                      ),
                      isThreeLine: ensayo['notas'] != null,
                      onTap: _puedeGestionar ? () => _crear(ensayo) : null,
                      trailing: _puedeGestionar
                          ? PopupMenuButton<String>(
                              onSelected: (accion) {
                                if (accion == 'editar') {
                                  _crear(ensayo);
                                } else if (accion == 'cancelar') {
                                  _cancelar(ensayo);
                                }
                              },
                              itemBuilder: (context) => const [
                                PopupMenuItem(
                                  value: 'editar',
                                  child: Text('Editar'),
                                ),
                                PopupMenuItem(
                                  value: 'cancelar',
                                  child: Text('Cancelar ensayo'),
                                ),
                              ],
                            )
                          : null,
                    ),
                    if (_puedePasarAsistencia)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                        child: SizedBox(
                          width: double.infinity,
                          child: FilledButton.tonalIcon(
                            onPressed: () => context.push(
                              '/organizacion/${widget.organizacionId}/coro/ensayos/${ensayo['id']}/asistencia',
                            ),
                            icon: const Icon(Icons.fact_check_outlined),
                            label: const Text('Pasar asistencia'),
                          ),
                        ),
                      ),
                    if (!_puedeGestionar && inicia.isAfter(DateTime.now()))
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                        child: SizedBox(
                          width: double.infinity,
                          child: OutlinedButton.icon(
                            onPressed:
                                _guardando ||
                                    _misSolicitudesAusencia.containsKey(
                                      ensayo['id'].toString(),
                                    )
                                ? null
                                : () => _justificarAusencia(ensayo),
                            icon: Icon(
                              estadoSolicitud == 'justificada'
                                  ? Icons.event_available_outlined
                                  : Icons.event_busy_outlined,
                            ),
                            label: Text(switch (estadoSolicitud) {
                              'justificada' =>
                                respuestaDirectora == null
                                    ? 'Justificación enviada'
                                    : 'Justificación respondida',
                              'ausente_por_limite' => 'Marcada como ausente',
                              _ => 'Justificar ausencia',
                            }),
                          ),
                        ),
                      ),
                    if (!_puedeGestionar &&
                        _misSolicitudesAusencia.containsKey(
                          ensayo['id'].toString(),
                        ))
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('Motivo: ${solicitud?['motivo'] ?? ''}'),
                              if (respuestaDirectora != null) ...[
                                const SizedBox(height: 6),
                                Text(
                                  'Respuesta de las directoras: $respuestaDirectora',
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              );
            },
          ),
  );
}
