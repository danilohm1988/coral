import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class CoroAsistenciaScreen extends StatefulWidget {
  final String organizacionId;
  final String ensayoId;

  const CoroAsistenciaScreen({
    super.key,
    required this.organizacionId,
    required this.ensayoId,
  });

  @override
  State<CoroAsistenciaScreen> createState() => _CoroAsistenciaScreenState();
}

class _CoroAsistenciaScreenState extends State<CoroAsistenciaScreen> {
  final _supabase = Supabase.instance.client;
  bool _cargando = true;
  bool _puedeGestionar = false;
  bool _guardando = false;
  String? _error;
  String _tituloEnsayo = 'Asistencia del ensayo';
  List<Map<String, dynamic>> _miembros = [];

  static const _nombres = {
    'sin marcar': 'Sin marcar',
    'presente': 'Presente',
    'ausente': 'Ausente',
    'justificado': 'Justificado',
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
      final consultasIniciales = await Future.wait<dynamic>(
        <Future<dynamic>>[
          _supabase.rpc(
            'coral_puede_pasar_asistencia_coro',
            params: {'p_organizacion_id': widget.organizacionId},
          ),
          _supabase
              .from('coro_ensayos')
              .select('titulo')
              .eq('id', widget.ensayoId)
              .eq('organizacion_id', widget.organizacionId)
              .single(),
          _supabase
              .from('organizacion_miembros')
              .select('id, usuario_id')
              .eq('organizacion_id', widget.organizacionId)
              .eq('estado', 'activo'),
        ],
      );
      final permiso = consultasIniciales[0];
      final ensayo = consultasIniciales[1] as Map<String, dynamic>;
      final membersResponse = consultasIniciales[2] as List;
      final members = List<Map<String, dynamic>>.from(membersResponse);
      final memberIds = members.map((m) => m['id'].toString()).toList();
      final userIds = members.map((m) => m['usuario_id'].toString()).toList();
      final consultasIntegrantes = await Future.wait<dynamic>(
        <Future<dynamic>>[
          memberIds.isEmpty
              ? Future<List<Map<String, dynamic>>>.value([])
              : _supabase
                    .from('coro_asistencias')
                    .select('organizacion_miembro_id, estado')
                    .eq('ensayo_id', widget.ensayoId)
                    .eq('organizacion_id', widget.organizacionId),
          permiso != true || memberIds.isEmpty
              ? Future<List<Map<String, dynamic>>>.value([])
              : _supabase
                    .from('coro_justificaciones_ensayo')
                    .select(
                      'id, organizacion_miembro_id, estado, motivo, respuesta_directora, respondida_en',
                    )
                    .eq('ensayo_id', widget.ensayoId)
                    .eq('organizacion_id', widget.organizacionId),
          userIds.isEmpty
              ? Future<List<Map<String, dynamic>>>.value([])
              : _supabase
                    .from('perfiles_miembros')
                    .select('usuario_id, nombre_completo, foto_path')
                    .inFilter('usuario_id', userIds),
        ],
      );
      final attendanceResponse = consultasIntegrantes[0] as List;
      final justificacionesResponse = consultasIntegrantes[1] as List;
      final profilesResponse = consultasIntegrantes[2] as List;
      final attendance = {
        for (final row in attendanceResponse)
          row['organizacion_miembro_id'].toString(): row['estado'].toString(),
      };
      final justificaciones = {
        for (final row in justificacionesResponse)
          row['organizacion_miembro_id'].toString(): row,
      };
      final profiles = {
        for (final row in profilesResponse) row['usuario_id'].toString(): row,
      };
      final result = <Map<String, dynamic>>[];
      for (final member in members) {
        final profile = profiles[member['usuario_id'].toString()];
        result.add({
          'id': member['id'].toString(),
          'nombre': profile?['nombre_completo'] ?? 'Integrante',
          'foto_path': profile?['foto_path'],
          'estado': attendance[member['id'].toString()] ?? 'sin marcar',
          'justificacion': justificaciones[member['id'].toString()],
        });
      }
      final photoPaths = result
          .map((member) => member['foto_path']?.toString())
          .whereType<String>()
          .where((path) => path.isNotEmpty)
          .toSet();
      final signedPhotos = await Future.wait(
        photoPaths.map((path) async {
          try {
            return MapEntry(
              path,
              await _supabase.storage
                  .from('coral_fotos_miembros')
                  .createSignedUrl(path, 3600),
            );
          } catch (_) {
            return MapEntry(path, '');
          }
        }),
      );
      final photoUrls = Map<String, String>.fromEntries(signedPhotos);
      for (final member in result) {
        final path = member['foto_path']?.toString();
        member['foto_url'] = path == null ? null : photoUrls[path];
        member.remove('foto_path');
      }
      result.sort(
        (a, b) => (a['nombre'] as String).compareTo(b['nombre'] as String),
      );
      if (!mounted) return;
      setState(() {
        _puedeGestionar = permiso as bool;
        _tituloEnsayo = ensayo['titulo'].toString();
        _miembros = result;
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

  Future<void> _guardar(String miembroId, String estado) async {
    if (!_puedeGestionar) return;
    setState(() => _guardando = true);
    try {
      if (estado == 'sin marcar') {
        await _supabase
            .from('coro_asistencias')
            .delete()
            .eq('ensayo_id', widget.ensayoId)
            .eq('organizacion_miembro_id', miembroId);
      } else {
        await _supabase.from('coro_asistencias').upsert({
          'organizacion_id': widget.organizacionId,
          'ensayo_id': widget.ensayoId,
          'organizacion_miembro_id': miembroId,
          'estado': estado,
          'origen': 'manual',
          'marcado_por': _supabase.auth.currentUser?.id,
          'updated_at': DateTime.now().toUtc().toIso8601String(),
        }, onConflict: 'ensayo_id,organizacion_miembro_id');
      }
      if (!mounted) return;
      setState(() {
        final index = _miembros.indexWhere((m) => m['id'] == miembroId);
        if (index >= 0) _miembros[index]['estado'] = estado;
      });
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('No se pudo guardar la asistencia: $e')),
      );
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  Future<void> _responderJustificacion(
    Map<String, dynamic> justificacion,
  ) async {
    if (!_puedeGestionar || _guardando) return;
    final respuestaController = TextEditingController();
    final respuesta = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Responder justificación'),
        content: SizedBox(
          width: 460,
          child: SingleChildScrollView(
            child: TextField(
              controller: respuestaController,
              autofocus: true,
              minLines: 3,
              maxLines: 6,
              maxLength: 1500,
              decoration: const InputDecoration(
                labelText: 'Respuesta para el miembro',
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
                Navigator.pop(dialogContext, respuestaController.text.trim()),
            child: const Text('Enviar respuesta'),
          ),
        ],
      ),
    );
    respuestaController.dispose();
    if (respuesta == null) return;
    if (respuesta.length < 2) {
      _mensaje('Escribe una respuesta de al menos 2 caracteres.');
      return;
    }
    setState(() => _guardando = true);
    try {
      await _supabase.rpc(
        'coral_responder_justificacion_ensayo',
        params: {
          'p_justificacion_id': justificacion['id'].toString(),
          'p_respuesta': respuesta,
        },
      );
      await _cargar();
      _mensaje('Respuesta enviada al miembro.');
    } catch (e) {
      _mensaje('No se pudo enviar la respuesta: $e');
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  void _mensaje(String texto) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(texto)));
  }

  int _contar(String estado) =>
      _miembros.where((m) => m['estado'] == estado).length;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(_tituloEnsayo),
      actions: [
        IconButton(
          tooltip: 'Actualizar',
          onPressed: _cargando ? null : _cargar,
          icon: const Icon(Icons.refresh),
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
        : !_puedeGestionar
        ? const Center(
            child: Text('La lista de asistencia la gestiona un líder.'),
          )
        : Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Wrap(
                      alignment: WrapAlignment.spaceAround,
                      spacing: 14,
                      runSpacing: 12,
                      children: [
                        _resumen('Presentes', _contar('presente')),
                        _resumen('Ausentes', _contar('ausente')),
                        _resumen('Justificados', _contar('justificado')),
                        _resumen('Pendientes', _contar('sin marcar')),
                      ],
                    ),
                  ),
                ),
              ),
              Expanded(
                child: _miembros.isEmpty
                    ? const Center(child: Text('No hay miembros activos.'))
                    : ListView.builder(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                        itemCount: _miembros.length,
                        itemBuilder: (context, index) {
                          final member = _miembros[index];
                          final estado = member['estado'] as String;
                          final justificacion =
                              member['justificacion'] as Map<String, dynamic>?;
                          return Card(
                            child: Column(
                              children: [
                                ListTile(
                                  leading: CircleAvatar(
                                    backgroundImage: member['foto_url'] == null
                                        ? null
                                        : NetworkImage(
                                            member['foto_url'] as String,
                                          ),
                                    child: member['foto_url'] != null
                                        ? null
                                        : Text(
                                            (member['nombre'] as String).isEmpty
                                                ? '?'
                                                : (member['nombre'] as String)
                                                      .substring(0, 1)
                                                      .toUpperCase(),
                                          ),
                                  ),
                                  title: Text(member['nombre'] as String),
                                  subtitle: Text(_nombres[estado]!),
                                  trailing: _puedeGestionar
                                      ? Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Tooltip(
                                              message: estado == 'presente'
                                                  ? 'Quitar marca de presente'
                                                  : 'Marcar presente',
                                              child: Checkbox(
                                                value: estado == 'presente',
                                                onChanged: _guardando
                                                    ? null
                                                    : (marcado) => _guardar(
                                                        member['id'] as String,
                                                        marcado == true
                                                            ? 'presente'
                                                            : 'sin marcar',
                                                      ),
                                              ),
                                            ),
                                            PopupMenuButton<String>(
                                              tooltip: 'Estado de asistencia',
                                              enabled: !_guardando,
                                              onSelected: (valor) => _guardar(
                                                member['id'] as String,
                                                valor,
                                              ),
                                              itemBuilder: (context) => const [
                                                PopupMenuItem(
                                                  value: 'ausente',
                                                  child: Text('Marcar ausente'),
                                                ),
                                                PopupMenuItem(
                                                  value: 'justificado',
                                                  child: Text(
                                                    'Justificar ausencia',
                                                  ),
                                                ),
                                                PopupMenuItem(
                                                  value: 'sin marcar',
                                                  child: Text('Quitar marca'),
                                                ),
                                              ],
                                            ),
                                          ],
                                        )
                                      : Text(_nombres[estado]!),
                                ),
                                if (justificacion != null)
                                  Padding(
                                    padding: const EdgeInsets.fromLTRB(
                                      16,
                                      0,
                                      16,
                                      12,
                                    ),
                                    child: Align(
                                      alignment: Alignment.centerLeft,
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            'Motivo: ${justificacion['motivo'] ?? ''}',
                                          ),
                                          const SizedBox(height: 8),
                                          if (justificacion['respuesta_directora'] ==
                                              null)
                                            OutlinedButton.icon(
                                              onPressed: _guardando
                                                  ? null
                                                  : () =>
                                                        _responderJustificacion(
                                                          justificacion,
                                                        ),
                                              icon: const Icon(
                                                Icons.reply_outlined,
                                              ),
                                              label: const Text(
                                                'Responder motivo',
                                              ),
                                            )
                                          else
                                            Text(
                                              'Respuesta enviada: ${justificacion['respuesta_directora']}',
                                            ),
                                        ],
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
  );

  Widget _resumen(String titulo, int cantidad) => Column(
    children: [
      Text('$cantidad', style: Theme.of(context).textTheme.titleLarge),
      Text(titulo, style: Theme.of(context).textTheme.bodySmall),
    ],
  );
}
