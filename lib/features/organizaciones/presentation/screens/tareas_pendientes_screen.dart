import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class TareasPendientesScreen extends StatefulWidget {
  const TareasPendientesScreen({super.key, required this.organizacionId});

  final String organizacionId;

  @override
  State<TareasPendientesScreen> createState() => _TareasPendientesScreenState();
}

class _TareasPendientesScreenState extends State<TareasPendientesScreen> {
  final _db = Supabase.instance.client;
  bool _cargando = true;
  bool _guardando = false;
  bool _puedeEditar = false;
  String? _error;
  List<Map<String, dynamic>> _actas = [];
  List<Map<String, dynamic>> _tareas = [];
  List<Map<String, dynamic>> _directiva = [];
  Map<String, List<Map<String, dynamic>>> _seguimientosPorTarea = {};
  String _filtro = 'pendientes';

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  String _fecha(Object? value) {
    final date = DateTime.tryParse(value?.toString() ?? '');
    if (date == null) return 'Sin fecha límite';
    return '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year}';
  }

  Future<void> _cargar() async {
    setState(() {
      _cargando = true;
      _error = null;
    });
    try {
      final puedeVer = await _db.rpc(
        'coral_puede_ver_tareas',
        params: {'p_organizacion_id': widget.organizacionId},
      ) as bool;
      final puedeEditar = await _db.rpc(
        'coral_puede_gestionar_secretaria',
        params: {'p_organizacion_id': widget.organizacionId},
      ) as bool;
      final esPrimerLider = await _db.rpc(
        'coral_es_primer_lider_org',
        params: {'p_organizacion_id': widget.organizacionId},
      ) as bool;
      if (!puedeVer) {
        throw Exception(
          'Solo los cargos, sus equipos de apoyo, Secretaría y el liderazgo pueden ver estas tareas.',
        );
      }
      final puedeGestionar = puedeEditar || esPrimerLider;
      var actas = <Map<String, dynamic>>[];
      var directiva = <Map<String, dynamic>>[];
      if (puedeGestionar) {
        actas = List<Map<String, dynamic>>.from(
          await _db
                .from('organizacion_actas')
                .select('id, titulo, fecha_reunion, estado')
                .eq('organizacion_id', widget.organizacionId)
                .order('fecha_reunion', ascending: false),
        );
        directiva = List<Map<String, dynamic>>.from(
          await _db.rpc(
                'coral_secretaria_lista_directiva',
                params: {'p_organizacion_id': widget.organizacionId},
              )
              as List,
        );
      }
      final tareas = List<Map<String, dynamic>>.from(
        await _db.rpc(
              'coral_secretaria_lista_tareas',
              params: {'p_organizacion_id': widget.organizacionId},
            )
            as List,
      );
      final filasSeguimiento = List<Map<String, dynamic>>.from(
        await _db.rpc(
              'coral_secretaria_lista_seguimientos',
              params: {'p_organizacion_id': widget.organizacionId},
            )
            as List,
      );
      final seguimientosPorTarea = <String, List<Map<String, dynamic>>>{};
      for (final seguimiento in filasSeguimiento) {
        final tareaId = seguimiento['tarea_id']?.toString();
        if (tareaId == null) continue;
        seguimientosPorTarea
            .putIfAbsent(tareaId, () => <Map<String, dynamic>>[])
            .add(seguimiento);
      }
      if (!mounted) return;
      setState(() {
        _actas = actas;
        _tareas = tareas;
        _directiva = directiva;
        _seguimientosPorTarea = seguimientosPorTarea;
        _puedeEditar = puedeEditar || esPrimerLider;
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

  Future<void> _agregarTarea() async {
    final actasEditables = _actas.where((a) => a['estado'] == 'borrador').toList();
    if (!_puedeEditar || actasEditables.isEmpty) {
      _mensaje('Primero crea o abre un acta en borrador para vincular la tarea.');
      return;
    }
    final descripcion = TextEditingController();
    final responsables = _directiva
        .where((persona) =>
            persona['miembro_id'] != null &&
            persona['persona_nombre']?.toString().trim().isNotEmpty == true)
        .toList();
    var actaId = actasEditables.first['id'].toString();
    final responsablesSeleccionados = <String>{};
    var fechaLimite = DateTime.now().add(const Duration(days: 7));
    final guardar = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, refresh) => AlertDialog(
          title: const Text('Nueva tarea pendiente'),
          content: SizedBox(
            width: 480,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  DropdownButtonFormField<String>(
                    isExpanded: true,
                    initialValue: actaId,
                    decoration: const InputDecoration(labelText: 'Acta de origen'),
                    items: actasEditables
                        .map((a) => DropdownMenuItem<String>(
                              value: a['id'].toString(),
                              child: Text(a['titulo'].toString(), overflow: TextOverflow.ellipsis),
                            ))
                        .toList(),
                    onChanged: (value) => refresh(() => actaId = value ?? actaId),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: descripcion,
                    minLines: 3,
                    maxLines: 5,
                    maxLength: 2000,
                    decoration: const InputDecoration(
                      labelText: '¿Qué se debe hacer?',
                      hintText: 'Describe la acción o decisión acordada',
                      alignLabelWithHint: true,
                    ),
                  ),
                  if (responsables.isEmpty)
                    const ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(Icons.info_outline),
                      title: Text('No hay cargos ocupados en la directiva.'),
                      subtitle: Text('Asigna primero a una persona en Líderes y equipos.'),
                    )
                  else
                    InputDecorator(
                      decoration: const InputDecoration(
                        labelText: 'Responsables de la directiva o encargados',
                        border: OutlineInputBorder(),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          OutlinedButton.icon(
                            onPressed: () async {
                              final seleccionLocal =
                                  Set<String>.from(responsablesSeleccionados);
                              final seleccionados = await showDialog<Set<String>>(
                                context: context,
                                builder: (dialogContext) => StatefulBuilder(
                                  builder: (context, refreshSeleccion) => AlertDialog(
                                    title: const Text('Elegir responsables'),
                                    content: SizedBox(
                                      width: 440,
                                      height: 420,
                                      child: ListView(
                                        children: responsables.map((persona) {
                                          final id = persona['cargo_id'].toString();
                                          return CheckboxListTile(
                                            value: seleccionLocal.contains(id),
                                            title: Text(persona['persona_nombre'].toString()),
                                            subtitle: Text(persona['cargo_nombre'].toString()),
                                            controlAffinity: ListTileControlAffinity.leading,
                                            onChanged: (marcado) => refreshSeleccion(() {
                                              if (marcado == true) {
                                                seleccionLocal.add(id);
                                              } else {
                                                seleccionLocal.remove(id);
                                              }
                                            }),
                                          );
                                        }).toList(),
                                      ),
                                    ),
                                    actions: [
                                      TextButton(
                                        onPressed: () => Navigator.pop(dialogContext),
                                        child: const Text('Cancelar'),
                                      ),
                                      FilledButton(
                                        onPressed: () => Navigator.pop(
                                          dialogContext,
                                          Set<String>.from(seleccionLocal),
                                        ),
                                        child: const Text('Guardar selección'),
                                      ),
                                    ],
                                  ),
                                ),
                              );
                              if (seleccionados != null) {
                                refresh(() {
                                  responsablesSeleccionados
                                    ..clear()
                                    ..addAll(seleccionados);
                                });
                              }
                            },
                            icon: const Icon(Icons.group_add_outlined),
                            label: Text(
                              responsablesSeleccionados.isEmpty
                                  ? 'Seleccionar una o más personas'
                                  : 'Cambiar responsables (${responsablesSeleccionados.length})',
                            ),
                          ),
                          if (responsablesSeleccionados.isNotEmpty) ...[
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: responsables
                                  .where((persona) => responsablesSeleccionados
                                      .contains(persona['cargo_id'].toString()))
                                  .map((persona) => Chip(
                                        label: SizedBox(
                                          width: 250,
                                          child: Text(
                                            '${persona['persona_nombre']} — ${persona['cargo_nombre']}',
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                      ))
                                  .toList(),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Fecha límite'),
                    subtitle: Text(_fecha(fechaLimite.toIso8601String())),
                    trailing: const Icon(Icons.calendar_month_outlined),
                    onTap: () async {
                      final date = await showDatePicker(
                        context: context,
                        initialDate: fechaLimite,
                        firstDate: DateTime.now(),
                        lastDate: DateTime.now().add(const Duration(days: 3650)),
                      );
                      if (date != null) refresh(() => fechaLimite = date);
                    },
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
              child: const Text('Guardar tarea'),
            ),
          ],
        ),
      ),
    );
    if (guardar != true) {
      descripcion.dispose();
      return;
    }
    final uid = _db.auth.currentUser?.id;
    if (descripcion.text.trim().length < 3 ||
        responsablesSeleccionados.isEmpty ||
        uid == null) {
      _mensaje('Escribe la tarea y selecciona una persona responsable.');
      descripcion.dispose();
      return;
    }
    final responsable = responsables
        .where((persona) =>
            responsablesSeleccionados.contains(persona['cargo_id'].toString()))
        .map((persona) =>
            '${persona['persona_nombre']} — ${persona['cargo_nombre']}')
        .join('\n');
    setState(() => _guardando = true);
    try {
      await _db.from('organizacion_acta_acuerdos').insert({
        'acta_id': actaId,
        'organizacion_id': widget.organizacionId,
        'descripcion': descripcion.text.trim(),
        'responsable': responsable,
        'responsable_miembro_ids': responsables
            .where((persona) => responsablesSeleccionados
                .contains(persona['cargo_id'].toString()))
            .map((persona) => persona['miembro_id'].toString())
            .toSet()
            .toList(),
        'fecha_limite': '${fechaLimite.year.toString().padLeft(4, '0')}-${fechaLimite.month.toString().padLeft(2, '0')}-${fechaLimite.day.toString().padLeft(2, '0')}',
        'creado_por': uid,
        'actualizado_por': uid,
      });
      await _cargar();
      _mensaje('Tarea pendiente guardada.');
    } catch (e) {
      _mensaje('No se pudo guardar la tarea: $e');
    } finally {
      descripcion.dispose();
      if (mounted) setState(() => _guardando = false);
    }
  }

  Future<void> _alternar(Map<String, dynamic> tarea) async {
    final uid = _db.auth.currentUser?.id;
    if (!_puedeEditar || uid == null) return;
    try {
      await _db.from('organizacion_acta_acuerdos').update({
        'estado': tarea['estado'] == 'completado' ? 'pendiente' : 'completado',
        'actualizado_por': uid,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      }).eq('id', tarea['id'].toString());
      await _cargar();
    } catch (e) {
      _mensaje('No se pudo actualizar la tarea: $e');
    }
  }

  Future<void> _reportarSeguimiento(
    Map<String, dynamic> tarea,
    Map<String, dynamic> seguimiento,
  ) async {
    if (seguimiento['puede_actualizar'] != true || _guardando) return;
    var estado = seguimiento['estado'] == 'completado'
        ? 'completado'
        : 'en_progreso';
    final comentario = TextEditingController(
      text: seguimiento['comentario']?.toString() ?? '',
    );
    final resultado = await showDialog<Map<String, String>>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, refresh) => AlertDialog(
          title: const Text('Reportar avance'),
          content: SizedBox(
            width: 440,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(tarea['descripcion']?.toString() ?? 'Tarea'),
                const SizedBox(height: 16),
                SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(
                      value: 'en_progreso',
                      label: Text('En progreso'),
                      icon: Icon(Icons.pending_actions_outlined),
                    ),
                    ButtonSegment(
                      value: 'completado',
                      label: Text('Mi parte lista'),
                      icon: Icon(Icons.check_circle_outline),
                    ),
                  ],
                  selected: {estado},
                  onSelectionChanged: (seleccion) =>
                      refresh(() => estado = seleccion.first),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: comentario,
                  maxLength: 2000,
                  minLines: 2,
                  maxLines: 5,
                  decoration: const InputDecoration(
                    labelText: 'Detalle del avance',
                    hintText: 'Escribe qué se avanzó o qué falta.',
                    border: OutlineInputBorder(),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, {
                'estado': estado,
                'comentario': comentario.text.trim(),
              }),
              child: const Text('Guardar avance'),
            ),
          ],
        ),
      ),
    );
    comentario.dispose();
    if (!mounted || resultado == null) return;

    setState(() => _guardando = true);
    try {
      await _db.rpc(
        'coral_registrar_seguimiento_tarea',
        params: {
          'p_tarea_id': tarea['id'].toString(),
          'p_estado': resultado['estado'],
          'p_comentario': resultado['comentario'],
        },
      );
      await _cargar();
      _mensaje('Tu avance quedó registrado.');
    } catch (e) {
      _mensaje('No se pudo guardar el avance: $e');
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  Future<void> _editarResponsables(Map<String, dynamic> tarea) async {
    if (!_puedeEditar) return;
    final disponibles = _directiva
        .where((persona) =>
            persona['miembro_id'] != null &&
            persona['persona_nombre']?.toString().trim().isNotEmpty == true)
        .toList();
    if (disponibles.isEmpty) {
      _mensaje('No hay cargos ocupados para asignar a esta tarea.');
      return;
    }
    String etiqueta(Map<String, dynamic> persona) =>
        '${persona['persona_nombre']} — ${persona['cargo_nombre']}';
    final etiquetas = disponibles.map(etiqueta).toSet();
    final anteriores = (tarea['responsable']?.toString() ?? '')
        .split('\n')
        .map((linea) => linea.trim())
        .where((linea) => linea.isNotEmpty)
        .toList();
    final seleccionLocal = <String>{
      for (final persona in disponibles)
        if (anteriores.contains(etiqueta(persona))) persona['cargo_id'].toString(),
    };
    final conservarAnteriores = anteriores
        .where((nombre) => !etiquetas.contains(nombre))
        .toList();
    final seleccionados = await showDialog<Set<String>>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, refresh) => AlertDialog(
          title: const Text('Editar responsables'),
          content: SizedBox(
            width: 440,
            height: 440,
            child: ListView(
              children: [
                const Text('Marca a todas las personas que compartirán esta tarea.'),
                const SizedBox(height: 8),
                ...disponibles.map((persona) {
                  final id = persona['cargo_id'].toString();
                  return CheckboxListTile(
                    value: seleccionLocal.contains(id),
                    title: Text(persona['persona_nombre'].toString()),
                    subtitle: Text(persona['cargo_nombre'].toString()),
                    controlAffinity: ListTileControlAffinity.leading,
                    onChanged: (marcado) => refresh(() {
                      if (marcado == true) {
                        seleccionLocal.add(id);
                      } else {
                        seleccionLocal.remove(id);
                      }
                    }),
                  );
                }),
                if (conservarAnteriores.isNotEmpty) ...[
                  const Divider(),
                  const Text(
                    'Responsables anteriores que no coinciden con un cargo actual; se conservarán:',
                  ),
                  ...conservarAnteriores.map((nombre) => ListTile(
                        dense: true,
                        leading: const Icon(Icons.person_outline),
                        title: Text(nombre),
                      )),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(
                dialogContext,
                Set<String>.from(seleccionLocal),
              ),
              child: const Text('Guardar responsables'),
            ),
          ],
        ),
      ),
    );
    if (seleccionados == null) return;
    final responsablesNuevos = disponibles
        .where((persona) =>
            seleccionados.contains(persona['cargo_id'].toString()))
        .map(etiqueta)
        .toList();
    final responsablesFinales = <String>{
      ...responsablesNuevos,
      ...conservarAnteriores,
    }.toList();
    if (responsablesFinales.isEmpty) {
      _mensaje('Selecciona al menos una persona responsable.');
      return;
    }
    final uid = _db.auth.currentUser?.id;
    if (uid == null) return;
    setState(() => _guardando = true);
    try {
      await _db.from('organizacion_acta_acuerdos').update({
        'responsable': responsablesFinales.join('\n'),
        'responsable_miembro_ids': disponibles
            .where((persona) => seleccionados
                .contains(persona['cargo_id'].toString()))
            .map((persona) => persona['miembro_id'].toString())
            .toSet()
            .toList(),
        'actualizado_por': uid,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      }).eq('id', tarea['id'].toString());
      await _cargar();
      _mensaje('Responsables actualizados.');
    } catch (e) {
      _mensaje('No se pudieron actualizar los responsables: $e');
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  void _mensaje(String text) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  @override
  Widget build(BuildContext context) {
    if (_cargando) return const Scaffold(body: Center(child: CircularProgressIndicator()));
    if (_error != null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Tareas pendientes')),
        body: Center(child: Padding(padding: const EdgeInsets.all(24), child: Text(_error!, textAlign: TextAlign.center))),
      );
    }
    final visible = _tareas.where((t) => _filtro == 'todas' || t['estado'] == (_filtro == 'pendientes' ? 'pendiente' : 'completado')).toList();
    final pendientes = _tareas.where((t) => t['estado'] == 'pendiente').length;
    return Scaffold(
      appBar: AppBar(title: const Text('Tareas pendientes')),
      floatingActionButton: _puedeEditar
          ? FloatingActionButton.extended(
              onPressed: _guardando ? null : _agregarTarea,
              icon: const Icon(Icons.add_task),
              label: const Text('Nueva tarea'),
            )
          : null,
      body: RefreshIndicator(
        onRefresh: _cargar,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 100),
          children: [
            Card(
              child: ListTile(
                leading: const Icon(Icons.assignment_turned_in_outlined),
                title: Text('$pendientes tareas por completar'),
                subtitle: const Text('Da seguimiento a los compromisos acordados en las reuniones.'),
              ),
            ),
            const SizedBox(height: 8),
            SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'pendientes', label: Text('Pendientes')),
                ButtonSegment(value: 'completadas', label: Text('Completadas')),
                ButtonSegment(value: 'todas', label: Text('Todas')),
              ],
              selected: {_filtro},
              onSelectionChanged: (selection) => setState(() => _filtro = selection.first),
            ),
            const SizedBox(height: 12),
            if (visible.isEmpty)
              const Card(child: Padding(padding: EdgeInsets.all(20), child: Text('No hay tareas en esta vista.'))),
            ...visible.map((tarea) {
              Map<String, dynamic>? acta;
              for (final candidata in _actas) {
                if (candidata['id'].toString() ==
                    tarea['acta_id'].toString()) {
                  acta = candidata;
                  break;
                }
              }
              final completada = tarea['estado'] == 'completado';
              final limite = DateTime.tryParse(tarea['fecha_limite']?.toString() ?? '');
              final vencida = !completada && limite != null && limite.isBefore(DateTime.now());
              final seguimientos =
                  _seguimientosPorTarea[tarea['id'].toString()] ??
                      const <Map<String, dynamic>>[];
              return Card(
                child: ListTile(
                  leading: _puedeEditar
                      ? Checkbox(value: completada, onChanged: _guardando ? null : (_) => _alternar(tarea))
                      : Icon(completada ? Icons.check_circle : Icons.radio_button_unchecked),
                  title: Text(tarea['descripcion'].toString()),
                  subtitle: Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Responsables:\n${tarea['responsable']}\n'
                          'Acta: ${acta?['titulo'] ?? tarea['acta_titulo'] ?? 'Acta archivada'} · '
                          '${_fecha(acta?['fecha_reunion'] ?? tarea['acta_fecha'])}\n'
                          'Fecha límite: ${_fecha(tarea['fecha_limite'])}'
                          '${vencida ? ' · VENCIDA' : ''}',
                        ),
                        if (seguimientos.isNotEmpty) ...[
                          const Divider(height: 20),
                          const Text(
                            'Seguimiento por responsable',
                            style: TextStyle(fontWeight: FontWeight.w600),
                          ),
                          const SizedBox(height: 4),
                          ...seguimientos.map((seguimiento) {
                            final estadoSeguimiento =
                                seguimiento['estado']?.toString() ?? 'pendiente';
                            final etiquetaEstado = switch (estadoSeguimiento) {
                              'completado' => 'Mi parte lista',
                              'en_progreso' => 'En progreso',
                              _ => 'Sin reporte',
                            };
                            final detalle =
                                seguimiento['comentario']?.toString().trim() ?? '';
                            final puedeReportar =
                                seguimiento['puede_actualizar'] == true;
                            return Padding(
                              padding: const EdgeInsets.only(bottom: 6),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          '${seguimiento['persona_nombre']} · $etiquetaEstado',
                                        ),
                                      ),
                                      if (puedeReportar)
                                        TextButton(
                                          onPressed: _guardando
                                              ? null
                                              : () => _reportarSeguimiento(
                                                    tarea,
                                                    seguimiento,
                                                  ),
                                          child: const Text('Reportar avance'),
                                        ),
                                    ],
                                  ),
                                  if (detalle.isNotEmpty)
                                    Padding(
                                      padding: const EdgeInsets.only(left: 8),
                                      child: Text('Nota: $detalle'),
                                    ),
                                ],
                              ),
                            );
                          }),
                        ],
                      ],
                    ),
                  ),
                  trailing: _puedeEditar
                      ? IconButton(
                          tooltip: 'Añadir o cambiar responsables',
                          onPressed: _guardando
                              ? null
                              : () => _editarResponsables(tarea),
                          icon: const Icon(Icons.group_add_outlined),
                        )
                      : null,
                  isThreeLine: true,
                ),
              );
            }),
          ],
        ),
      ),
    );
  }
}
