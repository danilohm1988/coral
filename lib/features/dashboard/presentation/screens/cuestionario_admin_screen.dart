import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class CuestionarioAdminScreen extends StatefulWidget {
  const CuestionarioAdminScreen({super.key, this.organizacionId});

  final String? organizacionId;

  @override
  State<CuestionarioAdminScreen> createState() =>
      _CuestionarioAdminScreenState();
}

class _CuestionarioAdminScreenState extends State<CuestionarioAdminScreen> {
  final _supabase = Supabase.instance.client;
  bool _cargando = true;
  bool _guardando = false;
  String? _error;
  int? _version;
  List<Map<String, dynamic>> _preguntas = [];
  List<Map<String, dynamic>> _areas = [];

  String _nombreBloque(String bloque) {
    switch (bloque) {
      case 'disponibilidad':
        return 'Disponibilidad';
      case 'habilidades':
        return 'Dones';
      case 'temperamento':
        return 'Temperamento';
      case 'compromiso':
        return 'Madurez';
      default:
        return bloque;
    }
  }

  double _maximoPregunta(Map<String, dynamic> pregunta, String codigo) {
    final opciones = (pregunta['cuestionario_opciones'] as List? ?? const [])
        .where((opcion) => opcion['activa'] == true);
    final puntos = opciones.map((opcion) {
      final puntuaciones = opcion['puntuaciones'] as Map? ?? const {};
      return (puntuaciones[codigo] as num?)?.toDouble() ?? 0;
    }).toList();
    if (puntos.isEmpty) return 0;
    if (pregunta['tipo'] == 'seleccion_multiple') {
      return puntos.fold<double>(0, (total, punto) => total + punto);
    }
    return puntos.reduce((a, b) => a > b ? a : b);
  }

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
      final user = _supabase.auth.currentUser;
      if (user == null) throw Exception('Inicia sesión para continuar.');
      if (widget.organizacionId != null) {
        final areasRows = await _supabase.from('cuestionario_areas_servicio')
            .select('id, codigo, nombre, descripcion, orden, activo')
            .eq('organizacion_id', widget.organizacionId!)
            .eq('activo', true).order('orden');
        _areas = List<Map<String, dynamic>>.from(areasRows);
      }
      if (widget.organizacionId != null) {
        final esLider = await _supabase.rpc(
          'coral_es_primer_lider_org',
          params: {'p_organizacion_id': widget.organizacionId},
        );
        if (esLider != true) {
          throw Exception('Solo el primer líder puede administrar el cuestionario de su organización.');
        }
      } else {
        final rol = await _supabase
            .from('roles_globales')
            .select('rol, estado')
            .eq('usuario_id', user.id)
            .eq('rol', 'dueno_global')
            .eq('estado', 'activo')
            .maybeSingle();
        if (rol == null) throw Exception('Solo el dueño global puede administrar las preguntas base.');
      }

      var query = _supabase
          .from('cuestionario_versiones')
          .select('id, numero_version')
          .eq('estado', 'publicada');
      if (widget.organizacionId != null) {
        query = query.eq('organizacion_id', widget.organizacionId!);
      } else {
        query = query.isFilter('organizacion_id', null);
      }
      var version = await query.order('numero_version', ascending: false).limit(1).maybeSingle();
      if (version == null && widget.organizacionId != null) {
        final base = await _supabase.from('cuestionario_versiones')
            .select('id, numero_version').isFilter('organizacion_id', null)
            .eq('estado', 'publicada').order('numero_version', ascending: false)
            .limit(1).maybeSingle();
        if (base != null) {
          final sourceRows = await _supabase.from('cuestionario_preguntas').select(
            'id, codigo, numero, bloque, texto, tipo, obligatoria, configuracion, cuestionario_opciones(id, codigo, texto, orden, activa, puntuaciones)')
            .eq('version_id', base['id']).order('numero');
          final source = List<Map<String, dynamic>>.from(sourceRows);
          final payload = source.map((p) => {
            'codigo': p['codigo'], 'numero': p['numero'], 'bloque': p['bloque'],
            'texto': p['texto'], 'tipo': p['tipo'], 'obligatoria': p['obligatoria'],
            'configuracion': p['configuracion'] ?? {},
            'opciones': (p['cuestionario_opciones'] as List? ?? []).map((o) => {
              'codigo': o['codigo'], 'texto': o['texto'], 'orden': o['orden'],
              'activa': o['activa'], 'puntuaciones': o['puntuaciones'] ?? {},
            }).toList(),
          }).toList();
          await _supabase.rpc('coral_publicar_cuestionario_organizacion',
            params: {'p_organizacion_id': widget.organizacionId, 'p_preguntas': payload});
          await _cargar();
          return;
        }
      }
      if (version == null) {
        throw Exception('No hay una versión publicada del cuestionario.');
      }
      final rows = await _supabase
          .from('cuestionario_preguntas')
          .select(
            'id, codigo, numero, bloque, texto, tipo, obligatoria, configuracion, cuestionario_opciones(id, codigo, texto, orden, activa, puntuaciones)',
          )
          .eq('version_id', version['id'])
          .order('numero');
      final preguntas = List<Map<String, dynamic>>.from(rows);
      for (final pregunta in preguntas) {
        final opciones = List<Map<String, dynamic>>.from(
          pregunta['cuestionario_opciones'] as List? ?? [],
        );
        opciones.sort(
          (a, b) => (a['orden'] as int).compareTo(b['orden'] as int),
        );
        pregunta['cuestionario_opciones'] = opciones;
      }
      if (!mounted) return;
      setState(() {
        _version = version['numero_version'] as int?;
        _preguntas = preguntas;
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

  Future<void> _editar(Map<String, dynamic> pregunta) async {
    final texto = TextEditingController(
      text: pregunta['texto'] as String? ?? '',
    );
    final opciones = List<Map<String, dynamic>>.from(
      pregunta['cuestionario_opciones'] as List? ?? [],
    );
    final controladores = opciones
        .map((o) => TextEditingController(text: o['texto'] as String? ?? ''))
        .toList();
    var tipo = pregunta['tipo']?.toString() ?? 'seleccion_unica';
    final guardar = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, refrescar) => AlertDialog(
          title: Text('Editar pregunta ${pregunta['numero']}'),
          content: SizedBox(
            width: 520,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(
                    controller: texto,
                    minLines: 2,
                    maxLines: 5,
                    decoration: const InputDecoration(
                      labelText: 'Pregunta',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 16),
                  DropdownButtonFormField<String>(
                    initialValue: tipo,
                    decoration: const InputDecoration(labelText: 'Tipo de respuesta'),
                    items: const [
                      DropdownMenuItem(value: 'seleccion_unica', child: Text('Elegir una opción')),
                      DropdownMenuItem(value: 'seleccion_multiple', child: Text('Elegir varias opciones')),
                      DropdownMenuItem(value: 'texto', child: Text('Respuesta escrita')),
                    ],
                    onChanged: (value) => refrescar(() => tipo = value ?? tipo),
                  ),
                  const SizedBox(height: 12),
                  for (var i = 0; i < opciones.length; i++) ...[
                    TextField(
                      controller: controladores[i],
                      decoration: InputDecoration(
                        labelText: 'Opción ${opciones[i]['orden']}',
                        border: const OutlineInputBorder(),
                        suffixIcon: IconButton(
                          tooltip: 'Quitar opción',
                          icon: const Icon(Icons.remove_circle_outline),
                          onPressed: () => refrescar(() {
                            opciones.removeAt(i);
                            controladores.removeAt(i).dispose();
                          }),
                        ),
                      ),
                    ),
                    if (widget.organizacionId != null && _areas.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(left: 8, bottom: 10),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('Puntos para cada área (0 a 5)'),
                            for (final area in _areas)
                              DropdownButtonFormField<int>(
                                initialValue: ((opciones[i]['puntuaciones'] as Map?)?[area['codigo']] as num?)?.toInt() ?? 0,
                                decoration: InputDecoration(labelText: area['nombre'].toString(), isDense: true),
                                items: [for (var punto = 0; punto <= 5; punto++) DropdownMenuItem(value: punto, child: Text('$punto'))],
                                onChanged: (valor) => refrescar(() {
                                  final puntuaciones = Map<String, dynamic>.from(opciones[i]['puntuaciones'] as Map? ?? {});
                                  puntuaciones[area['codigo'].toString()] = valor ?? 0;
                                  opciones[i]['puntuaciones'] = puntuaciones;
                                }),
                              ),
                          ],
                        ),
                      ),
                    const SizedBox(height: 10),
                  ],
                  if (tipo != 'texto')
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(
                        onPressed: () => refrescar(() {
                          final nuevoOrden = opciones.length + 1;
                          opciones.add({
                            'codigo': 'op_${DateTime.now().microsecondsSinceEpoch}',
                            'orden': nuevoOrden,
                            'activa': true,
                            'puntuaciones': <String, dynamic>{
                              for (final area in _areas) area['codigo'].toString(): 0,
                            },
                          });
                          controladores.add(TextEditingController());
                        }),
                        icon: const Icon(Icons.add),
                        label: const Text('Agregar opción'),
                      ),
                    ),
                  const Text(
                    'Al guardar se publica una nueva versión. Los resultados y evaluaciones anteriores conservan su versión.',
                    style: TextStyle(fontSize: 12),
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
    if (guardar != true) return;
    if (texto.text.trim().isEmpty ||
        (tipo != 'texto' && (opciones.isEmpty || controladores.any((c) => c.text.trim().isEmpty)))) {
      _mensaje('La pregunta y sus opciones deben tener texto.');
      return;
    }
    setState(() => _guardando = true);
    try {
      final payload = _preguntas.map((fila) {
        final editada = fila['id'] == pregunta['id'];
        final filaOpciones = editada ? opciones : List<Map<String, dynamic>>.from(
          fila['cuestionario_opciones'] as List? ?? const [],
        );
        return {
          'codigo': fila['codigo'],
          'numero': fila['numero'],
          'bloque': fila['bloque'],
          'texto': editada ? texto.text.trim() : fila['texto'],
          'tipo': editada ? tipo : fila['tipo'],
          'obligatoria': fila['obligatoria'],
          'configuracion': fila['configuracion'] ?? <String, dynamic>{},
          'opciones': [
            for (var i = 0; i < filaOpciones.length; i++)
              {
                'codigo': filaOpciones[i]['codigo'],
                'orden': editada ? i + 1 : filaOpciones[i]['orden'],
                'texto': editada ? controladores[i].text.trim() : filaOpciones[i]['texto'],
                'activa': filaOpciones[i]['activa'],
                'puntuaciones': filaOpciones[i]['puntuaciones'] ?? {},
              },
          ],
        };
      }).toList();
      final versionPublicada = await _supabase.rpc(
        widget.organizacionId == null ? 'coral_publicar_cuestionario' : 'coral_publicar_cuestionario_organizacion',
        params: widget.organizacionId == null
            ? {'p_preguntas': payload}
            : {'p_organizacion_id': widget.organizacionId, 'p_preguntas': payload},
      );
      _mensaje('Cambios publicados en la versión $versionPublicada.');
      await _cargar();
    } catch (e) {
      _mensaje(
        'No se pudo guardar: ${e.toString().replaceFirst('Exception: ', '')}',
      );
    } finally {
      for (final controller in controladores) {
        controller.dispose();
      }
      texto.dispose();
      if (mounted) setState(() => _guardando = false);
    }
  }

  void _agregarPregunta() {
    if (_preguntas.length >= 100) {
      _mensaje('El cuestionario puede tener hasta 100 preguntas.');
      return;
    }
    setState(() {
      final n = _preguntas.length + 1;
      _preguntas.add({
        'id': 'local_${DateTime.now().microsecondsSinceEpoch}',
        'codigo': 'nueva_${DateTime.now().microsecondsSinceEpoch}',
        'numero': n,
        'bloque': 'general',
        'texto': 'Nueva pregunta',
        'tipo': 'seleccion_unica',
        'obligatoria': true,
        'configuracion': <String, dynamic>{},
        'cuestionario_opciones': <Map<String, dynamic>>[
          {'codigo': 'si_$n', 'texto': 'Sí', 'orden': 1, 'activa': true, 'puntuaciones': <String, dynamic>{}},
          {'codigo': 'no_$n', 'texto': 'No', 'orden': 2, 'activa': true, 'puntuaciones': <String, dynamic>{}},
        ],
      });
    });
    _editar(_preguntas.last);
  }

  Future<void> _quitarPregunta(Map<String, dynamic> pregunta) async {
    final quitar = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Quitar pregunta'),
        content: Text('¿Quitar “${pregunta['texto']}” del cuestionario nuevo? Las evaluaciones anteriores conservarán su pregunta.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('Quitar')),
        ],
      ),
    );
    if (quitar != true) return;
    setState(() {
      _preguntas.removeWhere((p) => p['id'] == pregunta['id']);
      for (var i = 0; i < _preguntas.length; i++) {
        _preguntas[i]['numero'] = i + 1;
      }
    });
    await _publicarPreguntasActuales();
  }

  void _moverPregunta(int indice, int delta) {
    final destino = indice + delta;
    if (destino < 0 || destino >= _preguntas.length) return;
    setState(() {
      final pregunta = _preguntas.removeAt(indice);
      _preguntas.insert(destino, pregunta);
      for (var i = 0; i < _preguntas.length; i++) {
        _preguntas[i]['numero'] = i + 1;
      }
    });
    _publicarPreguntasActuales();
  }

  Future<void> _publicarPreguntasActuales() async {
    if (_preguntas.isEmpty) {
      _mensaje('El cuestionario debe conservar al menos una pregunta.');
      await _cargar();
      return;
    }
    setState(() => _guardando = true);
    try {
      final payload = _preguntas.map((fila) => {
        'codigo': fila['codigo'],
        'numero': fila['numero'],
        'bloque': fila['bloque'],
        'texto': fila['texto'],
        'tipo': fila['tipo'],
        'obligatoria': fila['obligatoria'],
        'configuracion': fila['configuracion'] ?? <String, dynamic>{},
        'opciones': (fila['cuestionario_opciones'] as List? ?? const []).map((opcion) => {
          'codigo': opcion['codigo'],
          'orden': opcion['orden'],
          'texto': opcion['texto'],
          'activa': opcion['activa'],
          'puntuaciones': opcion['puntuaciones'] ?? <String, dynamic>{},
        }).toList(),
      }).toList();
      await _supabase.rpc(
        widget.organizacionId == null ? 'coral_publicar_cuestionario' : 'coral_publicar_cuestionario_organizacion',
        params: widget.organizacionId == null
            ? {'p_preguntas': payload}
            : {'p_organizacion_id': widget.organizacionId, 'p_preguntas': payload},
      );
      _mensaje('Cambios publicados en una nueva versión.');
      await _cargar();
    } catch (e) {
      _mensaje('No se pudieron guardar los cambios: ${e.toString().replaceFirst('Exception: ', '')}');
      await _cargar();
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  Future<void> _editarArea([Map<String, dynamic>? area]) async {
    if (widget.organizacionId == null) return;
    final nombre = TextEditingController(text: area?['nombre']?.toString() ?? '');
    final descripcion = TextEditingController(text: area?['descripcion']?.toString() ?? '');
    final guardar = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(area == null ? 'Nueva área de trabajo' : 'Editar área'),
        content: SizedBox(
          width: 440,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(controller: nombre, maxLength: 100, decoration: const InputDecoration(labelText: 'Nombre del área')),
            TextField(controller: descripcion, maxLength: 500, maxLines: 3, decoration: const InputDecoration(labelText: 'Descripción')),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('Guardar')),
        ],
      ),
    );
    if (guardar != true) { nombre.dispose(); descripcion.dispose(); return; }
    if (nombre.text.trim().length < 2) {
      nombre.dispose(); descripcion.dispose();
      _mensaje('El área necesita un nombre de al menos 2 caracteres.');
      return;
    }
    try {
      final datos = {'nombre': nombre.text.trim(), 'descripcion': descripcion.text.trim()};
      if (area == null) {
        await _supabase.from('cuestionario_areas_servicio').insert({
          ...datos,
          'organizacion_id': widget.organizacionId,
          'orden': _areas.isEmpty ? 10 : ((_areas.last['orden'] as num?)?.toInt() ?? 0) + 10,
        });
      } else {
        await _supabase.from('cuestionario_areas_servicio').update(datos).eq('id', area['id'].toString());
      }
      await _cargar();
      _mensaje('Área guardada. Ahora puedes asignarle puntos en las respuestas.');
    } catch (e) {
      _mensaje('No se pudo guardar el área: ${e.toString().replaceFirst('Exception: ', '')}');
    } finally {
      nombre.dispose(); descripcion.dispose();
    }
  }

  Future<void> _desactivarArea(Map<String, dynamic> area) async {
    final aceptar = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Quitar área'),
        content: Text('¿Quitar ${area['nombre']} de las áreas activas? Se conservará en resultados y evaluaciones anteriores.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('Quitar')),
        ],
      ),
    );
    if (aceptar != true) return;
    try {
      await _supabase.from('cuestionario_areas_servicio').update({'activo': false}).eq('id', area['id'].toString());
      await _cargar();
    } catch (e) {
      _mensaje('No se pudo quitar el área: ${e.toString().replaceFirst('Exception: ', '')}');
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
      title: Text(widget.organizacionId == null
          ? 'Cuestionario base de Coral'
          : 'Cuestionario de mi organización'),
      actions: [
        IconButton(
          onPressed: _cargando || _guardando ? null : _cargar,
          icon: const Icon(Icons.refresh),
          tooltip: 'Actualizar',
        ),
      ],
    ),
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
        : ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text(
                'Versión ${_version ?? ''} · ${_preguntas.length} preguntas',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 8),
              const Text(
                'Al publicar se crea una versión nueva. Las evaluaciones anteriores y las que ya están en progreso conservan sus preguntas.',
              ),
              const SizedBox(height: 12),
              if (widget.organizacionId != null) ...[
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Row(children: [
                        Expanded(child: Text('Áreas de trabajo', style: Theme.of(context).textTheme.titleMedium)),
                        IconButton(onPressed: _guardando ? null : () => _editarArea(), tooltip: 'Agregar área', icon: const Icon(Icons.add_circle_outline)),
                      ]),
                      const Text('Cada respuesta puede aportar puntos a una o más áreas.'),
                      for (final area in _areas)
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text(area['nombre'].toString()),
                          subtitle: Text(area['descripcion']?.toString() ?? ''),
                          trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                            IconButton(tooltip: 'Editar área', onPressed: _guardando ? null : () => _editarArea(area), icon: const Icon(Icons.edit_outlined)),
                            IconButton(tooltip: 'Quitar área', onPressed: _guardando ? null : () => _desactivarArea(area), icon: const Icon(Icons.remove_circle_outline)),
                          ]),
                        ),
                    ]),
                  ),
                ),
                const SizedBox(height: 8),
              ],
              FilledButton.icon(
                onPressed: _guardando ? null : _agregarPregunta,
                icon: const Icon(Icons.add),
                label: const Text('Agregar pregunta'),
              ),
              for (var index = 0; index < _preguntas.length; index++)
                Builder(builder: (context) {
                  final pregunta = _preguntas[index];
                  final opciones = (pregunta['cuestionario_opciones'] as List? ?? const [])
                      .where((opcion) => opcion['activa'] == true)
                      .map((opcion) => '• ${opcion['texto']}').join('\n');
                  return Card(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(14, 8, 8, 12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(children: [
                            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text('${pregunta['numero']}. ${pregunta['texto']}', style: Theme.of(context).textTheme.titleSmall),
                              Text('${_nombreBloque(pregunta['bloque'] as String)} · ${pregunta['tipo']}'),
                            ])),
                            PopupMenuButton<String>(
                              tooltip: 'Acciones de la pregunta',
                              onSelected: (accion) {
                                switch (accion) {
                                  case 'subir': _moverPregunta(index, -1); break;
                                  case 'bajar': _moverPregunta(index, 1); break;
                                  case 'editar': _editar(pregunta); break;
                                  case 'quitar': _quitarPregunta(pregunta); break;
                                }
                              },
                              itemBuilder: (context) => [
                                PopupMenuItem(value: 'subir', enabled: index > 0, child: const Text('Mover arriba')),
                                PopupMenuItem(value: 'bajar', enabled: index < _preguntas.length - 1, child: const Text('Mover abajo')),
                                const PopupMenuItem(value: 'editar', child: Text('Editar')),
                                const PopupMenuItem(value: 'quitar', child: Text('Quitar')),
                              ],
                            ),
                          ]),
                          if (widget.organizacionId != null && _areas.isNotEmpty) ...[
                            const SizedBox(height: 8),
                            Text('Relación con tus áreas:', style: Theme.of(context).textTheme.labelMedium),
                            const SizedBox(height: 4),
                            Wrap(
                              spacing: 6,
                              runSpacing: 4,
                              children: [for (final area in _areas)
                                Builder(builder: (context) {
                                  final puntos = _maximoPregunta(pregunta, area['codigo'].toString());
                                  final aporta = puntos > 0;
                                  return Chip(
                                    avatar: Icon(aporta ? Icons.check_circle : Icons.cancel_outlined,
                                      size: 18, color: aporta ? Colors.green.shade700 : Colors.grey),
                                    label: Text(aporta
                                      ? '${area['nombre']}: Sí (${puntos.toStringAsFixed(0)} pts)'
                                      : '${area['nombre']}: No'),
                                    visualDensity: VisualDensity.compact,
                                  );
                                }),
                              ],
                            ),
                          ],
                          if (opciones.isNotEmpty) ...[
                            const SizedBox(height: 8),
                            Text(opciones),
                          ],
                        ],
                      ),
                    ),
                  );
                }),
            ],
          ),
  );
}
