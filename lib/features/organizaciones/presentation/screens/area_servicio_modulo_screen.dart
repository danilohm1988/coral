import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class AreaServicioModuloScreen extends StatefulWidget {
  const AreaServicioModuloScreen({
    super.key,
    required this.organizacionId,
    required this.codigo,
  });

  final String organizacionId;
  final String codigo;

  @override
  State<AreaServicioModuloScreen> createState() =>
      _AreaServicioModuloScreenState();
}

class _AreaServicioModuloScreenState extends State<AreaServicioModuloScreen> {
  final _db = Supabase.instance.client;
  bool _cargando = true;
  String? _error;
  Map<String, dynamic>? _area;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    try {
      final usuarioId = _db.auth.currentUser?.id;
      if (usuarioId == null) throw Exception('Inicia sesión para continuar.');
      final resultados = await Future.wait<dynamic>(<Future<dynamic>>[
        _db
            .from('organizacion_miembros')
            .select('id')
            .eq('organizacion_id', widget.organizacionId)
            .eq('usuario_id', usuarioId)
            .eq('estado', 'activo')
            .maybeSingle(),
        _db
            .from('cuestionario_areas_servicio')
            .select('codigo, nombre, descripcion, activo')
            .eq('organizacion_id', widget.organizacionId)
            .eq('codigo', widget.codigo)
            .eq('activo', true)
            .maybeSingle(),
      ]);
      final membresia = resultados[0];
      if (membresia == null) {
        throw Exception('Necesitas una membresía activa en esta organización.');
      }

      final area = resultados[1];
      if (area == null) throw Exception('Esta área ya no está activa.');

      if (!mounted) return;
      setState(() {
        _area = Map<String, dynamic>.from(area);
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
    if (_cargando) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (_error != null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Área de servicio')),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(_error!, textAlign: TextAlign.center),
          ),
        ),
      );
    }

    final nombre = _area?['nombre']?.toString() ?? 'Área de servicio';
    final descripcion = _area?['descripcion']?.toString().trim() ?? '';
    return Scaffold(
      appBar: AppBar(title: Text(nombre)),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(_icono(), size: 34),
                      const SizedBox(height: 12),
                      Text(nombre, style: Theme.of(context).textTheme.titleLarge),
                      if (descripcion.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Text(descripcion),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Módulo del área',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'Este espacio ya está creado para la organización. '
                        'Aquí se incorporarán las herramientas propias de esta área '
                        'en la siguiente etapa de trabajo.',
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Card(
                child: ListTile(
                  leading: const Icon(Icons.task_alt_outlined),
                  title: const Text('Tareas pendientes'),
                  subtitle: const Text(
                    'Abrir las tareas compartidas de la directiva y sus áreas.',
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => context.push(
                    '/organizacion/${widget.organizacionId}/secretaria/tareas',
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  IconData _icono() {
    switch (widget.codigo) {
      case 'EVA': return Icons.campaign_outlined;
      case 'ENS': return Icons.menu_book_outlined;
      case 'CON': return Icons.waving_hand_outlined;
      case 'AYV': return Icons.nightlight_outlined;
      case 'LOG': return Icons.inventory_2_outlined;
      case 'INT': return Icons.volunteer_activism_outlined;
      case 'ADM': return Icons.share_outlined;
      case 'DEC': return Icons.auto_awesome_outlined;
      case 'MUL': return Icons.present_to_all_outlined;
      default: return Icons.work_outline;
    }
  }
}
