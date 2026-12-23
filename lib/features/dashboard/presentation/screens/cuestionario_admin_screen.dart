import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class CuestionarioAdminScreen extends StatefulWidget {
  const CuestionarioAdminScreen({super.key});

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
      final rol = await _supabase
          .from('roles_globales')
          .select('rol, estado')
          .eq('usuario_id', user.id)
          .eq('rol', 'dueno_global')
          .eq('estado', 'activo')
          .maybeSingle();
      if (rol == null) {
        throw Exception(
          'Solo el dueño global puede administrar las preguntas.',
        );
      }

      final version = await _supabase
          .from('cuestionario_versiones')
          .select('id, numero_version')
          .eq('estado', 'publicada')
          .order('numero_version', ascending: false)
          .limit(1)
          .maybeSingle();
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
                  for (var i = 0; i < opciones.length; i++) ...[
                    TextField(
                      controller: controladores[i],
                      decoration: InputDecoration(
                        labelText: 'Opción ${opciones[i]['orden']}',
                        border: const OutlineInputBorder(),
                        suffixIcon: IconButton(
                          tooltip: opciones[i]['activa'] == true
                              ? 'Desactivar opción'
                              : 'Activar opción',
                          icon: Icon(
                            opciones[i]['activa'] == true
                                ? Icons.visibility
                                : Icons.visibility_off,
                          ),
                          onPressed: () => refrescar(
                            () => opciones[i]['activa'] =
                                !(opciones[i]['activa'] == true),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                  ],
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
        controladores.any((c) => c.text.trim().isEmpty)) {
      _mensaje('La pregunta y sus opciones deben tener texto.');
      return;
    }
    setState(() => _guardando = true);
    try {
      final payload = _preguntas.map((fila) {
        final editada = fila['id'] == pregunta['id'];
        final filaOpciones = List<Map<String, dynamic>>.from(
          fila['cuestionario_opciones'] as List? ?? const [],
        );
        return {
          'codigo': fila['codigo'],
          'numero': fila['numero'],
          'bloque': fila['bloque'],
          'texto': editada ? texto.text.trim() : fila['texto'],
          'tipo': fila['tipo'],
          'obligatoria': fila['obligatoria'],
          'configuracion': fila['configuracion'] ?? <String, dynamic>{},
          'opciones': [
            for (var i = 0; i < filaOpciones.length; i++)
              {
                'codigo': filaOpciones[i]['codigo'],
                'orden': filaOpciones[i]['orden'],
                'texto': editada
                    ? controladores[i].text.trim()
                    : filaOpciones[i]['texto'],
                'activa': editada
                    ? filaOpciones[i]['activa']
                    : filaOpciones[i]['activa'],
                'puntuaciones': filaOpciones[i]['puntuaciones'] ?? {},
              },
          ],
        };
      }).toList();
      final versionPublicada = await _supabase.rpc(
        'coral_publicar_cuestionario',
        params: {'p_preguntas': payload},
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
      title: const Text('Administrar cuestionario'),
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
        : _preguntas.isEmpty
        ? const Center(child: Text('Esta versión no tiene preguntas.'))
        : ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text(
                'Versión publicada ${_version ?? ''} · ${_preguntas.length} preguntas',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 8),
              const Text(
                'Guardar publica una versión nueva. Los resultados y cuestionarios ya iniciados conservan su versión.',
              ),
              const SizedBox(height: 12),
              for (final pregunta in _preguntas)
                Card(
                  child: ListTile(
                    isThreeLine: true,
                    title: Text('${pregunta['numero']}. ${pregunta['texto']}'),
                    subtitle: Text(
                      '${_nombreBloque(pregunta['bloque'] as String)} · ${pregunta['tipo']}\n${(pregunta['cuestionario_opciones'] as List).where((o) => o['activa'] == true).map((o) => '• ${o['texto']}').join('\n')}',
                    ),
                    trailing: IconButton(
                      tooltip: 'Editar',
                      onPressed: _guardando ? null : () => _editar(pregunta),
                      icon: const Icon(Icons.edit_outlined),
                    ),
                  ),
                ),
            ],
          ),
  );
}
