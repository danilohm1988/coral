import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class AreaCargoScreen extends StatefulWidget {
  const AreaCargoScreen({
    super.key,
    required this.organizacionId,
    required this.cargoId,
  });

  final String organizacionId;
  final String cargoId;

  @override
  State<AreaCargoScreen> createState() => _AreaCargoScreenState();
}

class _AreaCargoScreenState extends State<AreaCargoScreen> {
  final _db = Supabase.instance.client;
  bool _cargando = true;
  String? _error;
  Map<String, dynamic>? _cargo;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    try {
      final uid = _db.auth.currentUser?.id;
      if (uid == null) throw Exception('Inicia sesión para continuar.');
      final membresia = await _db
          .from('organizacion_miembros')
          .select('id')
          .eq('organizacion_id', widget.organizacionId)
          .eq('usuario_id', uid)
          .eq('estado', 'activo')
          .maybeSingle();
      if (membresia == null) {
        throw Exception('No tienes membresía activa en esta organización.');
      }
      final cargo = await _db
          .from('organizacion_cargos_directiva')
          .select('id, nombre, tareas, asignado_miembro_id')
          .eq('id', widget.cargoId)
          .eq('organizacion_id', widget.organizacionId)
          .maybeSingle();
      if (cargo == null) throw Exception('No se encontró esta cartera.');
      final miembroId = membresia['id'].toString();
      var tieneAcceso = cargo['asignado_miembro_id']?.toString() == miembroId;
      if (!tieneAcceso) {
        final apoyo = await _db
            .from('organizacion_cargo_apoyos')
            .select('id')
            .eq('organizacion_id', widget.organizacionId)
            .eq('cargo_id', widget.cargoId)
            .eq('organizacion_miembro_id', miembroId)
            .maybeSingle();
        tieneAcceso = apoyo != null;
      }
      if (!tieneAcceso) {
        throw Exception('Esta área solo está disponible para su responsable y equipo de apoyo.');
      }
      if (!mounted) return;
      setState(() {
        _cargo = Map<String, dynamic>.from(cargo);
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
        appBar: AppBar(title: const Text('Área de trabajo')),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(_error!, textAlign: TextAlign.center),
          ),
        ),
      );
    }
    final cargo = _cargo!;
    final nombre = cargo['nombre']?.toString() ?? 'Cartera';
    final tareas = cargo['tareas']?.toString().trim() ?? '';
    return Scaffold(
      appBar: AppBar(title: Text(nombre)),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Card(
            child: ListTile(
              leading: const Icon(Icons.badge_outlined),
              title: Text(nombre),
              subtitle: Text(
                tareas.isEmpty ? 'Área de trabajo de la directiva.' : tareas,
              ),
            ),
          ),
          const SizedBox(height: 12),
          Card(
            child: ListTile(
              leading: const Icon(Icons.task_alt_outlined),
              title: const Text('Tareas pendientes'),
              subtitle: const Text(
                'Consulta las tareas compartidas por Secretaría y la directiva.',
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => context.push(
                '/organizacion/${widget.organizacionId}/secretaria/tareas',
              ),
            ),
          ),
        ],
      ),
    );
  }
}
