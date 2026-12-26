import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class MiAsignacionScreen extends StatefulWidget {
  const MiAsignacionScreen({super.key});

  @override
  State<MiAsignacionScreen> createState() => _MiAsignacionScreenState();
}

class _MiAsignacionScreenState extends State<MiAsignacionScreen> {
  final _supabase = Supabase.instance.client;
  bool _cargando = true;
  String? _error;
  Map<String, dynamic>? _asignacion;

  static const Map<String, String> _areas = {
    'ALB': 'Dirección del coral',
    'EVA': 'Evangelismo',
    'LOG': 'Logística',
    'ENS': 'Cultos familiares',
    'ADM': 'Multimedia',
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
      final respuesta = await _supabase.rpc('coral_mis_afinidades');
      final filas = List<Map<String, dynamic>>.from(respuesta as List);
      final seleccionada = filas.where((fila) => fila['es_asignada'] == true).toList();
      if (!mounted) return;
      setState(() {
        _asignacion = seleccionada.isEmpty ? null : seleccionada.first;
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

  @override
  Widget build(BuildContext context) {
    final fila = _asignacion;
    final codigo = fila?['afinidad_asignada']?.toString();
    final area = fila?['afinidad_nombre']?.toString() ??
        _areas[codigo] ?? 'Aún no hay una sugerencia';
    final manual = fila?['es_manual'] == true;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Mi área de servicio'),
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
          : fila == null
          ? const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'Completa el cuestionario para recibir una sugerencia de servicio.',
                  textAlign: TextAlign.center,
                ),
              ),
            )
          : ListView(
              padding: const EdgeInsets.all(20),
              children: [
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(22),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          fila['organizacion_nombre']?.toString() ??
                              'Mi organización',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const SizedBox(height: 18),
                        Text(
                          manual
                              ? 'Área asignada por tu líder'
                              : 'Tu afinidad principal',
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          area,
                          style: Theme.of(context).textTheme.headlineSmall,
                        ),
                        const SizedBox(height: 12),
                        LinearProgressIndicator(
                          value:
                              ((fila['puntuacion'] as num?)?.toDouble() ?? 0)
                                  .clamp(0, 100) /
                              100,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Afinidad: ${((fila['puntuacion'] as num?)?.toDouble() ?? 0).toStringAsFixed(1)}%',
                        ),
                        const SizedBox(height: 18),
                        Text(
                          fila['explicacion']?.toString() ??
                              'Esta sugerencia se basa en tus respuestas. Conversa con tu líder para conocer los siguientes pasos.',
                          style: const TextStyle(height: 1.5),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                const Text(
                  'Esta área es una guía para conversar con tu líder. La asignación puede cambiar según tus intereses y las necesidades de la iglesia.',
                  textAlign: TextAlign.center,
                  style: TextStyle(height: 1.45),
                ),
              ],
            ),
    );
  }
}
