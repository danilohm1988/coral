import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class CoroPartesScreen extends StatefulWidget {
  final String organizacionId;
  final String cancionId;

  const CoroPartesScreen({
    super.key,
    required this.organizacionId,
    required this.cancionId,
  });

  @override
  State<CoroPartesScreen> createState() => _CoroPartesScreenState();
}

class _CoroPartesScreenState extends State<CoroPartesScreen> {
  final _supabase = Supabase.instance.client;
  static const _partes = [
    'sin_asignar',
    'solista',
    'soprano',
    'contralto',
    'tenor',
    'bajo',
    'instrumento',
  ];
  static const _estados = ['pendiente', 'ensayando', 'lista'];
  static const _nombres = {
    'sin_asignar': 'Sin asignar',
    'solista': 'Solista',
    'soprano': 'Soprano',
    'contralto': 'Contralto',
    'tenor': 'Tenor',
    'bajo': 'Bajo',
    'instrumento': 'Instrumento',
    'pendiente': 'Pendiente',
    'ensayando': 'Ensayando',
    'lista': 'Lista para cantar',
  };

  bool _cargando = true;
  bool _puedeGestionar = false;
  bool _guardando = false;
  String? _error;
  String _titulo = 'Preparar canción';
  List<Map<String, dynamic>> _miembros = [];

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
      final permiso = await _supabase.rpc(
        'coral_puede_gestionar_modulo',
        params: {'p_organizacion_id': widget.organizacionId, 'p_modulo': 'coro'},
      ) as bool;
      final song = await _supabase
          .from('coro_canciones')
          .select('titulo')
          .eq('id', widget.cancionId)
          .eq('organizacion_id', widget.organizacionId)
          .single();
      final propia = await _supabase
          .from('organizacion_miembros')
          .select('id')
          .eq('organizacion_id', widget.organizacionId)
          .eq('usuario_id', user.id)
          .eq('estado', 'activo')
          .maybeSingle();
      if (propia == null) throw Exception('No tienes membresía activa.');

      final rows = permiso
          ? await _supabase
                .from('organizacion_miembros')
                .select('id, usuario_id')
                .eq('organizacion_id', widget.organizacionId)
                .eq('estado', 'activo')
          : [
              {
                'id': propia['id'],
                'usuario_id': user.id,
              },
            ];
      final miembros = List<Map<String, dynamic>>.from(rows);
      final memberIds = miembros.map((m) => m['id'].toString()).toList();
      final userIds = miembros.map((m) => m['usuario_id'].toString()).toList();
      final asignaciones = await _supabase
          .from('coro_cancion_partes')
          .select('organizacion_miembro_id, parte, estado_preparacion')
          .eq('organizacion_id', widget.organizacionId)
          .eq('cancion_id', widget.cancionId)
          .inFilter('organizacion_miembro_id', memberIds);
      final perfiles = await _supabase
          .from('perfiles_miembros')
          .select('usuario_id, nombre_completo')
          .inFilter('usuario_id', userIds);
      final asignacionPorMiembro = {
        for (final asignacion in asignaciones)
          asignacion['organizacion_miembro_id'].toString(): asignacion,
      };
      final perfilPorUsuario = {
        for (final perfil in perfiles)
          perfil['usuario_id'].toString(): perfil,
      };
      final resultado = miembros.map((miembro) {
        final miembroId = miembro['id'].toString();
        final perfil = perfilPorUsuario[miembro['usuario_id'].toString()];
        final asignacion = asignacionPorMiembro[miembroId];
        return {
          'id': miembroId,
          'nombre': perfil?['nombre_completo'] ?? 'Integrante',
          'parte': asignacion?['parte']?.toString() ?? 'sin_asignar',
          'estado': asignacion?['estado_preparacion']?.toString() ?? 'pendiente',
        };
      }).toList();
      resultado.sort(
        (a, b) => (a['nombre'] as String).compareTo(b['nombre'] as String),
      );
      if (!mounted) return;
      setState(() {
        _titulo = song['titulo'].toString();
        _puedeGestionar = permiso;
        _miembros = resultado;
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

  Future<void> _guardarParte(Map<String, dynamic> miembro, String parte) async {
    if (!_puedeGestionar) return;
    setState(() => _guardando = true);
    try {
      if (parte == 'sin_asignar') {
        await _supabase
            .from('coro_cancion_partes')
            .delete()
            .eq('cancion_id', widget.cancionId)
            .eq('organizacion_miembro_id', miembro['id'].toString());
      } else {
        await _supabase.from('coro_cancion_partes').upsert({
          'organizacion_id': widget.organizacionId,
          'cancion_id': widget.cancionId,
          'organizacion_miembro_id': miembro['id'],
          'parte': parte,
          'estado_preparacion': miembro['estado'] == 'pendiente'
              ? 'pendiente'
              : miembro['estado'],
          'actualizado_por': _supabase.auth.currentUser?.id,
          'updated_at': DateTime.now().toUtc().toIso8601String(),
        }, onConflict: 'cancion_id,organizacion_miembro_id');
      }
      await _cargar();
    } catch (e) {
      _mensaje('No se pudo guardar la parte: $e');
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  Future<void> _guardarEstado(Map<String, dynamic> miembro, String estado) async {
    if (!_puedeGestionar || miembro['parte'] == 'sin_asignar') return;
    setState(() => _guardando = true);
    try {
      await _supabase
          .from('coro_cancion_partes')
          .update({
            'estado_preparacion': estado,
            'actualizado_por': _supabase.auth.currentUser?.id,
            'updated_at': DateTime.now().toUtc().toIso8601String(),
          })
          .eq('cancion_id', widget.cancionId)
          .eq('organizacion_miembro_id', miembro['id'].toString());
      await _cargar();
    } catch (e) {
      _mensaje('No se pudo actualizar el estado: $e');
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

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
          title: Text('Preparación · $_titulo'),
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
                : _miembros.isEmpty
                    ? const Center(child: Text('No hay integrantes para mostrar.'))
                    : ListView(
                        padding: const EdgeInsets.all(16),
                        children: [
                          Text(
                            _puedeGestionar
                                ? 'Asigna solistas o partes y marca quién ya está listo para cantar.'
                                : 'Esta es tu parte y tu estado de preparación para la canción.',
                          ),
                          const SizedBox(height: 12),
                          for (final miembro in _miembros)
                            Card(
                              child: Padding(
                                padding: const EdgeInsets.all(14),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      miembro['nombre'] as String,
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleMedium,
                                    ),
                                    const SizedBox(height: 8),
                                    if (_puedeGestionar)
                                      DropdownButtonFormField<String>(
                                        initialValue: miembro['parte'] as String,
                                        decoration: const InputDecoration(
                                          labelText: 'Parte asignada',
                                          border: OutlineInputBorder(),
                                        ),
                                        items: _partes
                                            .map((parte) => DropdownMenuItem(
                                                  value: parte,
                                                  child: Text(_nombres[parte]!),
                                                ))
                                            .toList(),
                                        onChanged: _guardando
                                            ? null
                                            : (parte) {
                                                if (parte != null) {
                                                  _guardarParte(miembro, parte);
                                                }
                                              },
                                      )
                                    else
                                      Text(
                                        'Parte: ${_nombres[miembro['parte']]}',
                                      ),
                                    const SizedBox(height: 8),
                                    if (_puedeGestionar &&
                                        miembro['parte'] != 'sin_asignar')
                                      DropdownButtonFormField<String>(
                                        initialValue: miembro['estado'] as String,
                                        decoration: const InputDecoration(
                                          labelText: 'Preparación',
                                          border: OutlineInputBorder(),
                                        ),
                                        items: _estados
                                            .map((estado) => DropdownMenuItem(
                                                  value: estado,
                                                  child: Text(_nombres[estado]!),
                                                ))
                                            .toList(),
                                        onChanged: _guardando
                                            ? null
                                            : (estado) {
                                                if (estado != null) {
                                                  _guardarEstado(miembro, estado);
                                                }
                                              },
                                      )
                                    else if (!_puedeGestionar)
                                      Text(
                                        'Preparación: ${_nombres[miembro['estado']]}',
                                      ),
                                  ],
                                ),
                              ),
                            ),
                        ],
                      ),
      );
}
