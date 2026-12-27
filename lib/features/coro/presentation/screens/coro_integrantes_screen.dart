import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class CoroIntegrantesScreen extends StatefulWidget {
  final String organizacionId;

  const CoroIntegrantesScreen({super.key, required this.organizacionId});

  @override
  State<CoroIntegrantesScreen> createState() => _CoroIntegrantesScreenState();
}

class _CoroIntegrantesScreenState extends State<CoroIntegrantesScreen> {
  final _supabase = Supabase.instance.client;
  static const _voces = [
    'pendiente',
    'soprano',
    'contralto',
    'tenor',
    'bajo',
    'musico',
  ];
  static const _nombres = {
    'pendiente': 'Aún no sé mi voz',
    'soprano': 'Soprano',
    'contralto': 'Contralto',
    'tenor': 'Tenor',
    'bajo': 'Bajo',
    'musico': 'Músico/a (sin rango vocal)',
  };

  bool _cargando = true;
  String? _error;
  String? _miembroId;
  String _miVoz = 'pendiente';
  bool _esLider = false;
  bool _guardando = false;
  List<Map<String, dynamic>> _integrantes = [];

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
      final membresia = await _supabase
          .from('organizacion_miembros')
          .select('id')
          .eq('organizacion_id', widget.organizacionId)
          .eq('usuario_id', user.id)
          .eq('estado', 'activo')
          .maybeSingle();
      if (membresia == null) throw Exception('No tienes membresía activa.');

      final id = membresia['id'].toString();
      final propia = await _supabase
          .from('coro_integrantes')
          .select('voz')
          .eq('organizacion_miembro_id', id)
          .maybeSingle();
      final puedeGestionar = await _supabase.rpc(
        'coral_puede_gestionar_integrantes_coro',
        params: {'p_organizacion_id': widget.organizacionId},
      ) as bool;
      var filas = <Map<String, dynamic>>[];
      if (puedeGestionar) {
        final integrantes = await _supabase.rpc(
          'coral_coro_lista_integrantes',
          params: {'p_organizacion_id': widget.organizacionId},
        );
        for (final integrante in List<Map<String, dynamic>>.from(integrantes)) {
          final fotoPath = integrante['foto_path']?.toString();
          String? fotoUrl;
          if (fotoPath != null && fotoPath.isNotEmpty) {
            try {
              fotoUrl = await _supabase.storage
                  .from('coral_fotos_miembros')
                  .createSignedUrl(fotoPath, 3600);
            } catch (_) {
              fotoUrl = null;
            }
          }
          filas.add({
            'id': integrante['organizacion_miembro_id'].toString(),
            'nombre': integrante['nombre']?.toString() ?? 'Integrante',
            'foto_url': fotoUrl,
            'edad': _edad(integrante['fecha_nacimiento']),
            'voz': integrante['voz']?.toString() ?? 'pendiente',
          });
        }
        filas.sort((a, b) {
          final voz = _voces.indexOf(a['voz'] as String)
              .compareTo(_voces.indexOf(b['voz'] as String));
          return voz != 0
              ? voz
              : (a['nombre'] as String).compareTo(b['nombre'] as String);
        });
      }
      if (!mounted) return;
      setState(() {
        _miembroId = id;
        _miVoz = propia?['voz']?.toString() ?? 'pendiente';
        _esLider = puedeGestionar;
        _integrantes = filas;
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

  int? _edad(Object? fecha) {
    if (fecha == null) return null;
    final nacimiento = DateTime.tryParse(fecha.toString());
    if (nacimiento == null) return null;
    final hoy = DateTime.now();
    var edad = hoy.year - nacimiento.year;
    if (hoy.month < nacimiento.month ||
        (hoy.month == nacimiento.month && hoy.day < nacimiento.day)) {
      edad--;
    }
    return edad;
  }

  Future<void> _guardarVoz(String miembroId, String voz) async {
    setState(() => _guardando = true);
    try {
      final existente = await _supabase
          .from('coro_integrantes')
          .select('id')
          .eq('organizacion_id', widget.organizacionId)
          .eq('organizacion_miembro_id', miembroId)
          .maybeSingle();
      final datos = {
        'voz': voz,
        'actualizado_por': _supabase.auth.currentUser?.id,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      };
      if (existente == null) {
        await _supabase.from('coro_integrantes').insert({
          ...datos,
          'organizacion_id': widget.organizacionId,
          'organizacion_miembro_id': miembroId,
        });
      } else {
        await _supabase
            .from('coro_integrantes')
            .update(datos)
            .eq('id', existente['id'].toString());
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Voz guardada.')),
      );
      await _cargar();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('No se pudo guardar: $e')),
      );
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Integrantes del coro'),
        actions: [
          IconButton(
            tooltip: 'Avisos',
            icon: const Icon(Icons.campaign_outlined),
            onPressed: () => context.push(
              '/organizacion/${widget.organizacionId}/coro/avisos',
            ),
          ),
          IconButton(
            tooltip: 'Ensayos',
            icon: const Icon(Icons.event_note_outlined),
            onPressed: () => context.push(
              '/organizacion/${widget.organizacionId}/coro/ensayos',
            ),
          ),
          IconButton(
            tooltip: 'Repertorio',
            icon: const Icon(Icons.library_music_outlined),
            onPressed: () => context.push(
              '/organizacion/${widget.organizacionId}/coro/repertorio',
            ),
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
                    Card(
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Mi participación en el coro',
                                style: Theme.of(context).textTheme.titleMedium,
                              ),
                              const SizedBox(height: 10),
                              DropdownButtonFormField<String>(
                                initialValue: _miVoz,
                                decoration: const InputDecoration(
                                  border: OutlineInputBorder(),
                                ),
                                items: _voces
                                    .map((voz) => DropdownMenuItem(
                                          value: voz,
                                          child: Text(_nombres[voz]!),
                                        ))
                                    .toList(),
                                onChanged: _guardando
                                    ? null
                                    : (voz) {
                                        if (voz != null) {
                                          _guardarVoz(_miembroId!, voz);
                                        }
                                      },
                              ),
                              const SizedBox(height: 8),
                              const Text(
                                'Elige tu rango vocal o marca Músico/a si participas con un instrumento.',
                              ),
                            ],
                          ),
                        ),
                    ),
                    if (_esLider) ...[
                      const SizedBox(height: 12),
                      Text(
                        'Integrantes por participación',
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      for (final voz in _voces)
                        if (_integrantes.any((i) => i['voz'] == voz)) ...[
                          Padding(
                            padding: const EdgeInsets.only(top: 14, bottom: 6),
                            child: Text(
                              _nombres[voz]!,
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                          ),
                          ..._integrantes
                              .where((i) => i['voz'] == voz)
                              .map(
                                (i) => Card(
                                  child: ListTile(
                                    leading: CircleAvatar(
                                      backgroundImage: i['foto_url'] == null
                                          ? null
                                          : NetworkImage(
                                              i['foto_url'] as String,
                                            ),
                                      child: i['foto_url'] != null
                                          ? null
                                          : Text(
                                              (i['nombre'] as String).isEmpty
                                                  ? '?'
                                                  : (i['nombre'] as String)[0]
                                                      .toUpperCase(),
                                            ),
                                    ),
                                    title: Text(i['nombre'] as String),
                                    subtitle: i['edad'] == null
                                        ? null
                                        : Text('${i['edad']} años'),
                                    trailing: DropdownButton<String>(
                                      value: voz,
                                      underline: const SizedBox.shrink(),
                                      items: _voces
                                          .map((v) => DropdownMenuItem(
                                                value: v,
                                                child: Text(_nombres[v]!),
                                              ))
                                          .toList(),
                                      onChanged: _guardando
                                          ? null
                                          : (nuevo) {
                                              if (nuevo != null) {
                                                _guardarVoz(
                                                  i['id'] as String,
                                                  nuevo,
                                                );
                                              }
                                            },
                                    ),
                                  ),
                                ),
                              ),
                        ],
                    ],
                  ],
                ),
    );
  }
}
