import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class AsignacionesScreen extends StatefulWidget {
  final String organizacionId;

  const AsignacionesScreen({super.key, required this.organizacionId});

  @override
  State<AsignacionesScreen> createState() => _AsignacionesScreenState();
}

class _AsignacionesScreenState extends State<AsignacionesScreen> {
  final _supabase = Supabase.instance.client;
  final Map<String, String> _cambios = {};
  List<Map<String, dynamic>> _filas = [];
  List<Map<String, dynamic>> _areas = [];
  bool _cargando = true;
  String? _error;
  String? _guardandoId;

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
      final respuesta = await _supabase.rpc(
        'coral_listar_asignaciones',
        params: {'p_organizacion_id': widget.organizacionId},
      );
      final areas = await _supabase.from('cuestionario_areas_servicio')
          .select('codigo, nombre, activo').eq('organizacion_id', widget.organizacionId)
          .order('orden');
      if (!mounted) return;
      setState(() {
        _filas = List<Map<String, dynamic>>.from(respuesta as List);
        _areas = List<Map<String, dynamic>>.from(areas);
        _cambios.clear();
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

  String _nombreArea(Object? codigo) {
    for (final area in _areas) {
      if (area['codigo']?.toString() == codigo?.toString()) {
        return area['nombre']?.toString() ?? 'Área de servicio';
      }
    }
    return 'Sin sugerencia';
  }

  String _seleccion(Map<String, dynamic> fila) {
    final id = fila['evaluacion_id'].toString();
    return _cambios[id] ?? fila['afinidad_asignada']?.toString() ?? '';
  }

  bool _tieneCambio(Map<String, dynamic> fila) {
    final valor = _cambios[fila['evaluacion_id'].toString()];
    final actual = fila['afinidad_asignada']?.toString() ?? '';
    return valor != null && valor != actual;
  }

  Future<void> _guardar(Map<String, dynamic> fila) async {
    final id = fila['evaluacion_id'].toString();
    final valor = _seleccion(fila);
    setState(() => _guardandoId = id);
    try {
      await _supabase.rpc(
        'coral_asignar_afinidad',
        params: {
          'p_evaluacion_id': id,
          'p_afinidad_codigo': valor.isEmpty ? null : valor,
        },
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Asignación guardada.')),
      );
      await _cargar();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'No se pudo guardar: ${e.toString().replaceFirst('Exception: ', '')}',
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _guardandoId = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Asignaciones de jóvenes'),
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
                    FilledButton(onPressed: _cargar, child: const Text('Reintentar')),
                  ],
                ),
              ),
            )
          : _filas.isEmpty
          ? const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'Todavía no hay jóvenes con el cuestionario completado en esta organización.',
                  textAlign: TextAlign.center,
                ),
              ),
            )
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                const Text(
                  'Revisa la sugerencia de afinidad y, si hace falta, cambia el área. Puedes volver a la sugerencia automática cuando quieras.',
                  style: TextStyle(height: 1.45),
                ),
                const SizedBox(height: 12),
                for (final fila in _filas)
                  Card(
                    margin: const EdgeInsets.only(bottom: 12),
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            fila['nombre']?.toString() ?? 'Joven',
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          if ((fila['correo']?.toString() ?? '').isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.only(top: 3),
                              child: Text(fila['correo'].toString()),
                            ),
                          const SizedBox(height: 10),
                          Text(
                            'Sugerencia: ${_nombreArea(fila['afinidad_sugerida'])}'
                            '${fila['puntuacion_sugerida'] == null ? '' : ' · ${(fila['puntuacion_sugerida'] as num).toStringAsFixed(1)}%'}',
                          ),
                          if (fila['es_manual'] == true)
                            const Padding(
                              padding: EdgeInsets.only(top: 4),
                              child: Text('Asignación cambiada por un líder.'),
                            ),
                          const SizedBox(height: 12),
                          DropdownButtonFormField<String>(
                            initialValue: _seleccion(fila),
                            decoration: const InputDecoration(
                              labelText: 'Área asignada',
                              border: OutlineInputBorder(),
                            ),
                            items: [
                              const DropdownMenuItem(
                                value: '',
                                child: Text('Usar sugerencia automática'),
                              ),
                              for (final entry in _areas.where((area) => area['activo'] == true || area['codigo']?.toString() == _seleccion(fila)))
                                DropdownMenuItem(
                                  value: entry['codigo'].toString(),
                                  child: Text(entry['nombre'].toString(), overflow: TextOverflow.ellipsis),
                                ),
                            ],
                            onChanged: _guardandoId != null
                                ? null
                                : (value) => setState(() {
                                    _cambios[fila['evaluacion_id'].toString()] =
                                        value ?? '';
                                  }),
                          ),
                          if (_tieneCambio(fila)) ...[
                            const SizedBox(height: 10),
                            Align(
                              alignment: Alignment.centerRight,
                              child: FilledButton.icon(
                                onPressed: _guardandoId == null
                                    ? () => _guardar(fila)
                                    : null,
                                icon: _guardandoId == fila['evaluacion_id']
                                    ? const SizedBox(
                                        width: 16,
                                        height: 16,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                        ),
                                      )
                                    : const Icon(Icons.save_outlined),
                                label: const Text('Guardar asignación'),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
              ],
            ),
    );
  }
}
