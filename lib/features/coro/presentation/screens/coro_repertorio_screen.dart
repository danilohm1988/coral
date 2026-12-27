import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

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
  bool _puedeCoordinarMusica = false;
  bool _puedeGestionarSolistas = false;
  bool _guardando = false;
  String? _error;
  List<Map<String, dynamic>> _canciones = [];

  static const _estados = ['en_ensayo', 'lista', 'archivada'];
  static const _nombresEstado = {
    'en_ensayo': 'En ensayo',
    'lista': 'Lista para cantar',
    'archivada': 'Archivada',
  };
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
      final resultados = await Future.wait<dynamic>(<Future<dynamic>>[
        _supabase.rpc(
          'coral_puede_gestionar_modulo',
          params: {
            'p_organizacion_id': widget.organizacionId,
            'p_modulo': 'coro',
          },
        ),
        _supabase.rpc(
          'coral_puede_coordinar_coro_musica',
          params: {'p_organizacion_id': widget.organizacionId},
        ),
        _supabase.rpc(
          'coral_puede_gestionar_solistas_coro',
          params: {'p_organizacion_id': widget.organizacionId},
        ),
        _supabase
            .from('coro_canciones')
            .select(
              'id, titulo, autor, tono_original, letra, acordes, estado, pista_url, archivo_audio_path, archivo_audio_nombre, archivo_pdf_path, archivo_pdf_nombre, updated_at',
            )
            .eq('organizacion_id', widget.organizacionId)
            .order('titulo'),
      ]);
      if (!mounted) return;
      setState(() {
        _puedeGestionar = resultados[0] as bool;
        _puedeCoordinarMusica = resultados[1] as bool;
        _puedeGestionarSolistas = resultados[2] as bool;
        _canciones = List<Map<String, dynamic>>.from(resultados[3] as List);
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

  Future<List<Map<String, String>>> _miembrosActivos() async {
    final filas = await _supabase.rpc(
      'coral_coro_lista_miembros_para_solistas',
      params: {'p_organizacion_id': widget.organizacionId},
    );
    final resultado = List<Map<String, dynamic>>.from(filas)
        .map(
          (miembro) => {
            'id': miembro['organizacion_miembro_id'].toString(),
            'nombre': miembro['nombre']?.toString() ?? 'Integrante',
          },
        )
        .toList();
    resultado.sort((a, b) => a['nombre']!.compareTo(b['nombre']!));
    return resultado;
  }

  Future<void> _editarSolistas(Map<String, dynamic> cancion) async {
    if (!_puedeGestionarSolistas || _guardando) return;
    try {
      final miembros = await _miembrosActivos();
      final respuesta = await _supabase.rpc(
        'coral_coro_lista_solistas',
        params: {
          'p_organizacion_id': widget.organizacionId,
          'p_cancion_id': cancion['id'].toString(),
        },
      );
      final seleccionados = List<Map<String, dynamic>>.from(respuesta)
          .map((fila) => fila['organizacion_miembro_id'].toString())
          .toSet();
      if (!mounted) return;
      final resultado = await showDialog<List<String>>(
        context: context,
        builder: (dialogContext) => StatefulBuilder(
          builder: (context, setDialogState) => AlertDialog(
            insetPadding: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 20,
            ),
            constraints: const BoxConstraints(maxWidth: 560),
            title: Text('Solistas · ${cancion['titulo']}'),
            content: SizedBox(
              width: double.maxFinite,
              height: MediaQuery.sizeOf(context).height * 0.55,
              child: miembros.isEmpty
                  ? const Center(child: Text('No hay miembros activos.'))
                  : ListView.builder(
                      itemCount: miembros.length,
                      itemBuilder: (context, index) {
                        final miembro = miembros[index];
                        final id = miembro['id']!;
                        return CheckboxListTile(
                          value: seleccionados.contains(id),
                          title: Text(miembro['nombre']!),
                          controlAffinity: ListTileControlAffinity.leading,
                          onChanged: (marcado) => setDialogState(() {
                            if (marcado == true) {
                              seleccionados.add(id);
                            } else {
                              seleccionados.remove(id);
                            }
                          }),
                        );
                      },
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
                  seleccionados.toList(),
                ),
                child: const Text('Guardar solistas'),
              ),
            ],
          ),
        ),
      );
      if (resultado == null) return;
      setState(() => _guardando = true);
      await _supabase.rpc(
        'coral_coro_guardar_solistas',
        params: {
          'p_organizacion_id': widget.organizacionId,
          'p_cancion_id': cancion['id'].toString(),
          'p_miembro_ids': resultado,
        },
      );
      await _cargar();
      _mensaje('Solistas actualizados.');
    } catch (e) {
      _mensaje('No se pudieron actualizar los solistas: $e');
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  Future<void> _editar([Map<String, dynamic>? cancion]) async {
    List<Map<String, String>> miembros = [];
    final solistasSeleccionados = <String>{};
    if (_puedeGestionar) {
      try {
        miembros = await _miembrosActivos();
        if (cancion != null) {
          final asignados = await _supabase
              .from('coro_cancion_partes')
              .select('organizacion_miembro_id')
              .eq('organizacion_id', widget.organizacionId)
              .eq('cancion_id', cancion['id'].toString())
              .eq('parte', 'solista');
          solistasSeleccionados.addAll(
            asignados.map((row) => row['organizacion_miembro_id'].toString()),
          );
        }
      } catch (e) {
        _mensaje('No se pudo cargar la lista de integrantes: $e');
        return;
      }
    }
    if (!mounted) return;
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
    final pistaUrl = TextEditingController(
      text: cancion?['pista_url']?.toString() ?? '',
    );
    final buscadorSolistas = TextEditingController();
    PlatformFile? audioSeleccionado;
    var quitarAudio = false;
    var filtroSolistas = '';
    var estado = cancion?['estado']?.toString() ?? 'en_ensayo';
    final guardar = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, refrescar) => AlertDialog(
          insetPadding: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 20,
          ),
          constraints: const BoxConstraints(maxWidth: 560),
          title: Text(cancion == null ? 'Agregar canción' : 'Editar canción'),
          content: SizedBox(
            width: double.maxFinite,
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
                    decoration: const InputDecoration(
                      labelText: 'Tono original',
                    ),
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(
                    initialValue: estado,
                    decoration: const InputDecoration(labelText: 'Estado'),
                    items: _estados
                        .map(
                          (e) => DropdownMenuItem(
                            value: e,
                            child: Text(_nombresEstado[e]!),
                          ),
                        )
                        .toList(),
                    onChanged: (value) {
                      if (value != null) refrescar(() => estado = value);
                    },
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
                  const SizedBox(height: 12),
                  TextField(
                    controller: pistaUrl,
                    keyboardType: TextInputType.url,
                    decoration: const InputDecoration(
                      labelText: 'Enlace de la pista o canción',
                      hintText: 'https://youtube.com/...',
                      prefixIcon: Icon(Icons.link_outlined),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      audioSeleccionado?.name ??
                          (quitarAudio
                              ? 'Se quitará la pista de audio adjunta.'
                              : cancion?['archivo_audio_nombre']?.toString() ??
                                    'Sin archivo de audio adjunto.'),
                    ),
                  ),
                  Wrap(
                    spacing: 8,
                    children: [
                      OutlinedButton.icon(
                        onPressed: () async {
                          try {
                            final resultado = await FilePicker.pickFiles(
                              type: FileType.custom,
                              allowedExtensions: const [
                                'mp3',
                                'm4a',
                                'aac',
                                'wav',
                                'ogg',
                                'opus',
                                'flac',
                                'webm',
                              ],
                              withData: true,
                            );
                            if (resultado == null || resultado.files.isEmpty) {
                              return;
                            }
                            final archivo = resultado.files.first;
                            if (archivo.bytes == null ||
                                archivo.bytes!.isEmpty) {
                              _mensaje('No se pudo leer el archivo de audio.');
                              return;
                            }
                            if (archivo.bytes!.lengthInBytes >
                                50 * 1024 * 1024) {
                              _mensaje('El audio no puede superar 50 MB.');
                              return;
                            }
                            if (!context.mounted) return;
                            refrescar(() {
                              audioSeleccionado = archivo;
                              quitarAudio = false;
                            });
                          } catch (e) {
                            _mensaje('No se pudo seleccionar el audio: $e');
                          }
                        },
                        icon: const Icon(Icons.audio_file_outlined),
                        label: const Text('Seleccionar audio'),
                      ),
                      if (cancion?['archivo_audio_path'] != null ||
                          audioSeleccionado != null)
                        TextButton.icon(
                          onPressed: () => refrescar(() {
                            audioSeleccionado = null;
                            quitarAudio = true;
                          }),
                          icon: const Icon(Icons.delete_outline),
                          label: const Text('Quitar audio'),
                        ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      'Solistas',
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                  ),
                  const SizedBox(height: 4),
                  TextField(
                    controller: buscadorSolistas,
                    decoration: const InputDecoration(
                      labelText: 'Buscar integrante',
                      prefixIcon: Icon(Icons.search),
                      isDense: true,
                    ),
                    onChanged: (value) =>
                        refrescar(() => filtroSolistas = value),
                  ),
                  const SizedBox(height: 4),
                  if (miembros.isEmpty)
                    const Align(
                      alignment: Alignment.centerLeft,
                      child: Text('No hay miembros activos para seleccionar.'),
                    ),
                  for (final miembro in miembros.where(
                    (miembro) => miembro['nombre']!.toLowerCase().contains(
                      filtroSolistas.toLowerCase(),
                    ),
                  ))
                    CheckboxListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      value: solistasSeleccionados.contains(miembro['id']),
                      title: Text(miembro['nombre']!),
                      onChanged: (seleccionado) => refrescar(() {
                        if (seleccionado == true) {
                          solistasSeleccionados.add(miembro['id']!);
                        } else {
                          solistasSeleccionados.remove(miembro['id']);
                        }
                      }),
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
    if (!mounted) {
      titulo.dispose();
      autor.dispose();
      tono.dispose();
      letra.dispose();
      acordes.dispose();
      pistaUrl.dispose();
      buscadorSolistas.dispose();
      return;
    }
    if (guardar == true && titulo.text.trim().isEmpty) {
      _mensaje('Escribe el título de la canción.');
    } else if (guardar == true) {
      final enlace = pistaUrl.text.trim();
      final uri = enlace.isEmpty ? null : Uri.tryParse(enlace);
      if (enlace.isNotEmpty &&
          (uri == null ||
              !const ['http', 'https'].contains(uri.scheme) ||
              uri.host.isEmpty)) {
        _mensaje('El enlace debe comenzar con http:// o https://.');
      } else {
        final usuarioId = _supabase.auth.currentUser?.id;
        if (usuarioId == null) {
          _mensaje('Inicia sesión para guardar cambios.');
        } else {
          setState(() => _guardando = true);
          try {
            final datos = {
              'organizacion_id': widget.organizacionId,
              'titulo': titulo.text.trim(),
              'autor': autor.text.trim().isEmpty ? null : autor.text.trim(),
              'tono_original': tono.text.trim().isEmpty
                  ? null
                  : tono.text.trim(),
              'letra': letra.text,
              'acordes': acordes.text,
              'pista_url': enlace.isEmpty ? null : enlace,
              'estado': estado,
              'actualizado_por': usuarioId,
              'updated_at': DateTime.now().toUtc().toIso8601String(),
            };
            late final Map<String, dynamic> guardada;
            if (cancion == null) {
              guardada = Map<String, dynamic>.from(
                await _supabase
                    .from('coro_canciones')
                    .insert(datos)
                    .select('id, archivo_audio_path')
                    .single(),
              );
            } else {
              guardada = Map<String, dynamic>.from(
                await _supabase
                    .from('coro_canciones')
                    .update(datos)
                    .eq('id', cancion['id'].toString())
                    .select('id, archivo_audio_path')
                    .single(),
              );
            }
            final cancionId = guardada['id'].toString();
            String? avisoSecundario;
            try {
              await _supabase.rpc(
                'coral_coro_guardar_solistas',
                params: {
                  'p_organizacion_id': widget.organizacionId,
                  'p_cancion_id': cancionId,
                  'p_miembro_ids': solistasSeleccionados.toList(),
                },
              );
            } catch (e) {
              avisoSecundario =
                  'La canción se guardó, pero no se guardaron los solistas: $e';
            }
            final audioAnterior = guardada['archivo_audio_path']?.toString();
            if (audioSeleccionado != null) {
              try {
                await _subirAudio(
                  cancionId,
                  audioSeleccionado!,
                  usuarioId,
                  audioAnterior,
                );
              } catch (e) {
                avisoSecundario =
                    'La canción se guardó, pero no se pudo adjuntar el audio: $e';
              }
            } else if (quitarAudio && audioAnterior != null) {
              try {
                await _supabase
                    .from('coro_canciones')
                    .update({
                      'archivo_audio_path': null,
                      'archivo_audio_nombre': null,
                      'actualizado_por': usuarioId,
                      'updated_at': DateTime.now().toUtc().toIso8601String(),
                    })
                    .eq('id', cancionId);
                await _supabase.storage.from('coro_pistas').remove([
                  audioAnterior,
                ]);
              } catch (e) {
                avisoSecundario =
                    'La canción se guardó, pero no se pudo quitar el audio anterior: $e';
              }
            }
            await _cargar();
            _mensaje(
              avisoSecundario ??
                  (cancion == null
                      ? 'Canción agregada.'
                      : 'Canción actualizada.'),
            );
          } catch (e) {
            _mensaje('No se pudo guardar: $e');
          } finally {
            if (mounted) setState(() => _guardando = false);
          }
        }
      }
    }
    titulo.dispose();
    autor.dispose();
    tono.dispose();
    letra.dispose();
    acordes.dispose();
    pistaUrl.dispose();
    buscadorSolistas.dispose();
  }

  Future<void> _subirAudio(
    String cancionId,
    PlatformFile archivo,
    String usuarioId,
    String? rutaAnterior,
  ) async {
    final bytes = archivo.bytes;
    if (bytes == null || bytes.isEmpty) {
      throw Exception('No se pudieron leer los datos del audio.');
    }
    if (bytes.lengthInBytes > 50 * 1024 * 1024) {
      throw Exception('El audio no puede superar 50 MB.');
    }
    final extension = (archivo.extension ?? '').toLowerCase();
    final tipo = switch (extension) {
      'mp3' => 'audio/mpeg',
      'm4a' => 'audio/mp4',
      'aac' => 'audio/aac',
      'wav' => 'audio/wav',
      'ogg' || 'opus' => 'audio/ogg',
      'flac' => 'audio/flac',
      'webm' => 'audio/webm',
      _ => 'application/octet-stream',
    };
    final nombreSeguro = archivo.name.replaceAll(
      RegExp(r'[^A-Za-z0-9._-]'),
      '_',
    );
    final rutaNueva =
        '${widget.organizacionId}/$cancionId/${DateTime.now().microsecondsSinceEpoch}_$nombreSeguro';
    await _supabase.storage
        .from('coro_pistas')
        .uploadBinary(
          rutaNueva,
          bytes,
          fileOptions: FileOptions(contentType: tipo),
        );
    try {
      await _supabase
          .from('coro_canciones')
          .update({
            'archivo_audio_path': rutaNueva,
            'archivo_audio_nombre': archivo.name,
            'actualizado_por': usuarioId,
            'updated_at': DateTime.now().toUtc().toIso8601String(),
          })
          .eq('id', cancionId);
    } catch (_) {
      await _supabase.storage.from('coro_pistas').remove([rutaNueva]);
      rethrow;
    }
    if (rutaAnterior != null && rutaAnterior.isNotEmpty) {
      try {
        await _supabase.storage.from('coro_pistas').remove([rutaAnterior]);
      } catch (_) {}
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
      final archivoPath = cancion['archivo_pdf_path']?.toString();
      if (archivoPath != null && archivoPath.isNotEmpty) {
        await _supabase.storage.from('coro_partituras').remove([archivoPath]);
      }
      final audioPath = cancion['archivo_audio_path']?.toString();
      if (audioPath != null && audioPath.isNotEmpty) {
        await _supabase.storage.from('coro_pistas').remove([audioPath]);
      }
      await _cargar();
      _mensaje('Canción eliminada.');
    } catch (e) {
      _mensaje('No se pudo eliminar: $e');
    }
  }

  Future<void> _adjuntarPdf(Map<String, dynamic> cancion) async {
    if (!_puedeGestionar || _guardando) return;
    FilePickerResult? resultado;
    try {
      resultado = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['pdf'],
        withData: true,
      );
    } catch (e) {
      _mensaje('No se pudo abrir el selector de archivos: $e');
      return;
    }
    if (resultado == null || resultado.files.isEmpty) return;
    final archivo = resultado.files.first;
    final bytes = archivo.bytes;
    if (bytes == null) {
      _mensaje('No se pudo leer el PDF seleccionado.');
      return;
    }
    if (bytes.isEmpty) {
      _mensaje('El PDF seleccionado está vacío.');
      return;
    }
    if (bytes.lengthInBytes > 20 * 1024 * 1024) {
      _mensaje('El PDF no puede superar 20 MB.');
      return;
    }
    final uid = _supabase.auth.currentUser?.id;
    if (uid == null) return;
    final cancionId = cancion['id'].toString();
    final rutaNueva =
        '${widget.organizacionId}/$cancionId/${DateTime.now().microsecondsSinceEpoch}.pdf';
    final rutaAnterior = cancion['archivo_pdf_path']?.toString();
    setState(() => _guardando = true);
    try {
      await _supabase.storage
          .from('coro_partituras')
          .uploadBinary(
            rutaNueva,
            bytes,
            fileOptions: const FileOptions(contentType: 'application/pdf'),
          );
      await _supabase
          .from('coro_canciones')
          .update({
            'archivo_pdf_path': rutaNueva,
            'archivo_pdf_nombre': archivo.name,
            'actualizado_por': uid,
            'updated_at': DateTime.now().toUtc().toIso8601String(),
          })
          .eq('id', cancionId);
      if (rutaAnterior != null && rutaAnterior.isNotEmpty) {
        await _supabase.storage.from('coro_partituras').remove([rutaAnterior]);
      }
      await _cargar();
      _mensaje('PDF adjuntado a la canción.');
    } catch (e) {
      try {
        await _supabase.storage.from('coro_partituras').remove([rutaNueva]);
      } catch (_) {}
      _mensaje('No se pudo adjuntar el PDF: $e');
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  Future<void> _abrirPdf(Map<String, dynamic> cancion) async {
    final path = cancion['archivo_pdf_path']?.toString();
    if (path == null || path.isEmpty) return;
    try {
      final url = await _supabase.storage
          .from('coro_partituras')
          .createSignedUrl(path, 3600);
      final abierto = await launchUrl(
        Uri.parse(url),
        mode: LaunchMode.externalApplication,
      );
      if (!abierto) _mensaje('No se pudo abrir el PDF.');
    } catch (e) {
      _mensaje('No se pudo abrir el PDF: $e');
    }
  }

  Future<void> _abrirAudio(Map<String, dynamic> cancion) async {
    final path = cancion['archivo_audio_path']?.toString();
    if (path == null || path.isEmpty) return;
    try {
      final url = await _supabase.storage
          .from('coro_pistas')
          .createSignedUrl(path, 3600);
      final abierto = await launchUrl(
        Uri.parse(url),
        mode: LaunchMode.externalApplication,
      );
      if (!abierto) _mensaje('No se pudo abrir el audio.');
    } catch (e) {
      _mensaje('No se pudo abrir el audio: $e');
    }
  }

  Future<void> _abrirEnlace(String enlace) async {
    final uri = Uri.tryParse(enlace);
    if (uri == null || !const ['http', 'https'].contains(uri.scheme)) {
      _mensaje('El enlace guardado no es válido.');
      return;
    }
    final abierto = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!abierto) _mensaje('No se pudo abrir el enlace.');
  }

  Future<void> _detalle(Map<String, dynamic> cancion) async {
    List<String> nombresSolistas = [];
    try {
      final respuesta = await _supabase.rpc(
        'coral_coro_lista_solistas',
        params: {
          'p_organizacion_id': widget.organizacionId,
          'p_cancion_id': cancion['id'].toString(),
        },
      );
      nombresSolistas = List<Map<String, dynamic>>.from(
        respuesta,
      ).map((fila) => fila['nombre']?.toString() ?? 'Integrante').toList();
    } catch (e) {
      _mensaje('No se pudo cargar la lista de solistas: $e');
    }
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
        constraints: const BoxConstraints(maxWidth: 560),
        title: Text(cancion['titulo']?.toString() ?? 'Canción'),
        content: SizedBox(
          width: double.maxFinite,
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
                if (nombresSolistas.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Text(
                    'Solistas: ${nombresSolistas.join(', ')}',
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                ],
                if ((cancion['pista_url']?.toString() ?? '').isNotEmpty)
                  OutlinedButton.icon(
                    onPressed: () =>
                        _abrirEnlace(cancion['pista_url'].toString()),
                    icon: const Icon(Icons.open_in_new_outlined),
                    label: const Text('Abrir enlace de la pista'),
                  ),
                if ((cancion['archivo_audio_path']?.toString() ?? '')
                    .isNotEmpty)
                  OutlinedButton.icon(
                    onPressed: () => _abrirAudio(cancion),
                    icon: const Icon(Icons.play_circle_outline),
                    label: Text(
                      cancion['archivo_audio_nombre']?.toString() ??
                          'Escuchar pista de audio',
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                if ((cancion['archivo_pdf_nombre']?.toString() ?? '')
                    .isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: OutlinedButton.icon(
                      onPressed: () {
                        Navigator.pop(context);
                        _abrirPdf(cancion);
                      },
                      icon: const Icon(Icons.picture_as_pdf_outlined),
                      label: Text(
                        'Abrir PDF: ${cancion['archivo_pdf_nombre']}',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                if (_puedeGestionar)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: OutlinedButton.icon(
                      onPressed: () {
                        Navigator.pop(context);
                        _adjuntarPdf(cancion);
                      },
                      icon: const Icon(Icons.attach_file_outlined),
                      label: Text(
                        (cancion['archivo_pdf_path']?.toString().isNotEmpty ??
                                false)
                            ? 'Cambiar PDF'
                            : 'Adjuntar PDF',
                      ),
                    ),
                  ),
                if ((cancion['letra']?.toString() ?? '').isNotEmpty) ...[
                  const SizedBox(height: 16),
                  Text('Letra', style: Theme.of(context).textTheme.titleMedium),
                  const SizedBox(height: 4),
                  SelectableText(cancion['letra'].toString()),
                ],
                if ((cancion['acordes']?.toString() ?? '').isNotEmpty) ...[
                  const SizedBox(height: 16),
                  Text(
                    'Acordes',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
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
            label: Text(
              _puedeCoordinarMusica ? 'Preparación musical' : 'Mi parte',
            ),
          ),
          if (_puedeGestionarSolistas)
            TextButton.icon(
              onPressed: () {
                Navigator.pop(context);
                _editarSolistas(cancion);
              },
              icon: const Icon(Icons.mic_none_outlined),
              label: const Text('Asignar solistas'),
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
                    '${(cancion['tono_original']?.toString() ?? '').isEmpty ? '' : ' · ${cancion['tono_original']}'}'
                    '${(cancion['archivo_pdf_nombre']?.toString() ?? '').isEmpty ? '' : '\nPDF adjunto'}'
                    '${(cancion['archivo_audio_nombre']?.toString() ?? '').isEmpty ? '' : '\nPista de audio adjunta'}'
                    '${(cancion['pista_url']?.toString() ?? '').isEmpty ? '' : '\nEnlace de pista disponible'}',
                  ),
                  onTap: () => _detalle(cancion),
                  trailing: _puedeCoordinarMusica || _puedeGestionarSolistas
                      ? PopupMenuButton<String>(
                          onSelected: (action) {
                            if (action == 'editar') {
                              _editar(cancion);
                            } else if (action == 'preparacion') {
                              context.push(
                                '/organizacion/${widget.organizacionId}/coro/repertorio/${cancion['id']}/preparacion',
                              );
                            } else if (action == 'solistas') {
                              _editarSolistas(cancion);
                            } else if (action == 'eliminar') {
                              _borrar(cancion);
                            }
                          },
                          itemBuilder: (context) => [
                            if (_puedeCoordinarMusica)
                              const PopupMenuItem(
                                value: 'preparacion',
                                child: Text('Preparación musical'),
                              ),
                            if (_puedeGestionarSolistas)
                              const PopupMenuItem(
                                value: 'solistas',
                                child: Text('Asignar solistas'),
                              ),
                            if (_puedeGestionar)
                              const PopupMenuItem(
                                value: 'editar',
                                child: Text('Editar'),
                              ),
                            if (_puedeGestionar)
                              const PopupMenuItem(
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
