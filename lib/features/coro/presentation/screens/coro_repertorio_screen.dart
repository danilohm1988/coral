import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class CoroRepertorioScreen extends StatefulWidget {
  final String organizacionId;

  const CoroRepertorioScreen({super.key, required this.organizacionId});

  @override
  State<CoroRepertorioScreen> createState() => _CoroRepertorioScreenState();
}

class _CoroRepertorioScreenState extends State<CoroRepertorioScreen> {
  final _supabase = Supabase.instance.client;
  bool _cargando = true;
  bool _puedeGestionar = false;
  bool _guardando = false;
  String? _error;
  List<Map<String, dynamic>> _canciones = [];

  static const _estados = ['en_ensayo', 'lista', 'archivada'];
  static const _nombresEstado = {
    'en_ensayo': 'En ensayo',
    'lista': 'Lista para cantar',
    'archivada': 'Archivada',
  };
  static const _voces = ['soprano', 'contralto', 'tenor', 'bajo'];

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
      final permiso = await _supabase.rpc(
        'coral_puede_gestionar_modulo',
        params: {'p_organizacion_id': widget.organizacionId, 'p_modulo': 'coro'},
      );
      final respuesta = await _supabase
          .from('coro_canciones')
          .select(
            'id, titulo, autor, tono_original, letra, acordes, tonos_vocales, estado, updated_at',
          )
          .eq('organizacion_id', widget.organizacionId)
          .order('titulo');
      if (!mounted) return;
      setState(() {
        _puedeGestionar = permiso as bool;
        _canciones = List<Map<String, dynamic>>.from(respuesta);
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

  String _tonoVocal(Map<String, dynamic> cancion, String voz) {
    final tonos = Map<String, dynamic>.from(
      cancion['tonos_vocales'] as Map? ?? const {},
    );
    return tonos[voz]?.toString() ?? '';
  }

  Future<void> _editar([Map<String, dynamic>? cancion]) async {
    final titulo = TextEditingController(
      text: cancion?['titulo']?.toString() ?? '',
    );
    final autor = TextEditingController(
      text: cancion?['autor']?.toString() ?? '',
    );
    final tono = TextEditingController(
      text: cancion?['tono_original']?.toString() ?? '',
    );
    final letra = TextEditingController(
      text: cancion?['letra']?.toString() ?? '',
    );
    final acordes = TextEditingController(
      text: cancion?['acordes']?.toString() ?? '',
    );
    final tonos = {
      for (final voz in _voces) voz: TextEditingController(text: _tonoVocal(cancion ?? {}, voz)),
    };
    var estado = cancion?['estado']?.toString() ?? 'en_ensayo';
    final guardar = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, refrescar) => AlertDialog(
          title: Text(cancion == null ? 'Agregar canción' : 'Editar canción'),
          content: SizedBox(
            width: 560,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: titulo,
                    decoration: const InputDecoration(labelText: 'Título'),
                  ),
                  TextField(
                    controller: autor,
                    decoration: const InputDecoration(labelText: 'Autor'),
                  ),
                  TextField(
                    controller: tono,
                    decoration: const InputDecoration(labelText: 'Tono original'),
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(
                    initialValue: estado,
                    decoration: const InputDecoration(labelText: 'Estado'),
                    items: _estados
                        .map((e) => DropdownMenuItem(
                              value: e,
                              child: Text(_nombresEstado[e]!),
                            ))
                        .toList(),
                    onChanged: (value) {
                      if (value != null) refrescar(() => estado = value);
                    },
                  ),
                  const SizedBox(height: 12),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      'Tonos por voz',
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                  ),
                  for (final voz in _voces)
                    TextField(
                      controller: tonos[voz],
                      decoration: InputDecoration(
                        labelText: voz[0].toUpperCase() + voz.substring(1),
                      ),
                    ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: letra,
                    minLines: 5,
                    maxLines: 12,
                    decoration: const InputDecoration(
                      labelText: 'Letra',
                      alignLabelWithHint: true,
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: acordes,
                    minLines: 3,
                    maxLines: 8,
                    decoration: const InputDecoration(
                      labelText: 'Acordes / notas musicales',
                      alignLabelWithHint: true,
                      border: OutlineInputBorder(),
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
    if (guardar == true && titulo.text.trim().isEmpty) {
      _mensaje('Escribe el título de la canción.');
    } else if (guardar == true) {
      final usuarioId = _supabase.auth.currentUser?.id;
      if (usuarioId == null) {
        _mensaje('Inicia sesión para guardar cambios.');
      } else {
        setState(() => _guardando = true);
        try {
          final tonosVocales = {
            for (final voz in _voces)
              if (tonos[voz]!.text.trim().isNotEmpty)
                voz: tonos[voz]!.text.trim(),
          };
          final datos = {
            'organizacion_id': widget.organizacionId,
            'titulo': titulo.text.trim(),
            'autor': autor.text.trim().isEmpty ? null : autor.text.trim(),
            'tono_original': tono.text.trim().isEmpty ? null : tono.text.trim(),
            'letra': letra.text,
            'acordes': acordes.text,
            'tonos_vocales': tonosVocales,
            'estado': estado,
            'actualizado_por': usuarioId,
            'updated_at': DateTime.now().toUtc().toIso8601String(),
          };
          if (cancion == null) {
            await _supabase.from('coro_canciones').insert(datos);
          } else {
            await _supabase
                .from('coro_canciones')
                .update(datos)
                .eq('id', cancion['id'].toString());
          }
          await _cargar();
          _mensaje(cancion == null ? 'Canción agregada.' : 'Canción actualizada.');
        } catch (e) {
          _mensaje('No se pudo guardar: $e');
        } finally {
          if (mounted) setState(() => _guardando = false);
        }
      }
    }
    titulo.dispose();
    autor.dispose();
    tono.dispose();
    letra.dispose();
    acordes.dispose();
    for (final controller in tonos.values) {
      controller.dispose();
    }
  }

  Future<void> _borrar(Map<String, dynamic> cancion) async {
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Eliminar canción'),
        content: Text('¿Eliminar “${cancion['titulo']}” del repertorio?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Volver'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Eliminar'),
          ),
        ],
      ),
    );
    if (confirmar != true) return;
    try {
      await _supabase
          .from('coro_canciones')
          .delete()
          .eq('id', cancion['id'].toString());
      await _cargar();
      _mensaje('Canción eliminada.');
    } catch (e) {
      _mensaje('No se pudo eliminar: $e');
    }
  }

  Future<void> _detalle(Map<String, dynamic> cancion) => showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(cancion['titulo']?.toString() ?? 'Canción'),
          content: SizedBox(
            width: 560,
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  if ((cancion['autor']?.toString() ?? '').isNotEmpty)
                    Text('Autor: ${cancion['autor']}'),
                  if ((cancion['tono_original']?.toString() ?? '').isNotEmpty)
                    Text('Tono original: ${cancion['tono_original']}'),
                  Text('Estado: ${_nombresEstado[cancion['estado']]}'),
                  for (final voz in _voces)
                    if (_tonoVocal(cancion, voz).isNotEmpty)
                      Text('${voz[0].toUpperCase()}${voz.substring(1)}: ${_tonoVocal(cancion, voz)}'),
                  if ((cancion['letra']?.toString() ?? '').isNotEmpty) ...[
                    const SizedBox(height: 16),
                    Text('Letra', style: Theme.of(context).textTheme.titleMedium),
                    const SizedBox(height: 4),
                    SelectableText(cancion['letra'].toString()),
                  ],
                  if ((cancion['acordes']?.toString() ?? '').isNotEmpty) ...[
                    const SizedBox(height: 16),
                    Text('Acordes', style: Theme.of(context).textTheme.titleMedium),
                    const SizedBox(height: 4),
                    SelectableText(
                      cancion['acordes'].toString(),
                      style: const TextStyle(fontFamily: 'monospace'),
                    ),
                  ],
                ],
              ),
            ),
          ),
          actions: [
            TextButton.icon(
              onPressed: () {
                Navigator.pop(context);
                context.push(
                  '/organizacion/${widget.organizacionId}/coro/repertorio/${cancion['id']}/preparacion',
                );
              },
              icon: const Icon(Icons.assignment_outlined),
              label: Text(_puedeGestionar ? 'Preparar voces' : 'Mi parte'),
            ),
            if (_puedeGestionar)
              TextButton.icon(
                onPressed: () {
                  Navigator.pop(context);
                  _editar(cancion);
                },
                icon: const Icon(Icons.edit_outlined),
                label: const Text('Editar'),
              ),
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cerrar'),
            ),
          ],
        ),
      );

  void _mensaje(String texto) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(texto)),
      );
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          title: const Text('Repertorio del coro'),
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
                onPressed: _guardando ? null : () => _editar(),
                icon: const Icon(Icons.add),
                label: const Text('Agregar canción'),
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
                : _canciones.isEmpty
                    ? const Center(
                        child: Text('Todavía no hay canciones en el repertorio.'),
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.all(16),
                        itemCount: _canciones.length,
                        itemBuilder: (context, index) {
                          final cancion = _canciones[index];
                          final estado = cancion['estado']?.toString() ?? 'en_ensayo';
                          return Card(
                            child: ListTile(
                              leading: const CircleAvatar(
                                child: Icon(Icons.music_note_outlined),
                              ),
                              title: Text(cancion['titulo'].toString()),
                              subtitle: Text(
                                '${cancion['autor'] ?? 'Autor no indicado'} · ${_nombresEstado[estado] ?? estado}'
                                '${(cancion['tono_original']?.toString() ?? '').isEmpty ? '' : ' · ${cancion['tono_original']}'}',
                              ),
                              onTap: () => _detalle(cancion),
                              trailing: _puedeGestionar
                                  ? PopupMenuButton<String>(
                                      onSelected: (action) {
                                        if (action == 'editar') {
                                          _editar(cancion);
                                        } else if (action == 'preparacion') {
                                          context.push(
                                            '/organizacion/${widget.organizacionId}/coro/repertorio/${cancion['id']}/preparacion',
                                          );
                                        } else if (action == 'eliminar') {
                                          _borrar(cancion);
                                        }
                                      },
                                      itemBuilder: (context) => const [
                                        PopupMenuItem(
                                          value: 'preparacion',
                                          child: Text('Asignar partes / preparación'),
                                        ),
                                        PopupMenuItem(
                                          value: 'editar',
                                          child: Text('Editar'),
                                        ),
                                        PopupMenuItem(
                                          value: 'eliminar',
                                          child: Text('Eliminar'),
                                        ),
                                      ],
                                    )
                                  : null,
                            ),
                          );
                        },
                      ),
      );
}
