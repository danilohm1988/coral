import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class CoroAvisosScreen extends StatefulWidget {
  final String organizacionId;

  const CoroAvisosScreen({super.key, required this.organizacionId});

  @override
  State<CoroAvisosScreen> createState() => _CoroAvisosScreenState();
}

class _CoroAvisosScreenState extends State<CoroAvisosScreen> {
  final _supabase = Supabase.instance.client;
  bool _cargando = true;
  bool _puedePublicar = false;
  bool _guardando = false;
  String? _error;
  List<Map<String, dynamic>> _avisos = [];

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    setState(() { _cargando = true; _error = null; });
    try {
      final permisos = await _supabase.rpc(
        'coral_puede_gestionar_modulo',
        params: {'p_organizacion_id': widget.organizacionId, 'p_modulo': 'coro'},
      );
      final rows = await _supabase.from('coro_avisos')
          .select('id, titulo, mensaje, created_at')
          .eq('organizacion_id', widget.organizacionId)
          .order('created_at', ascending: false);
      if (!mounted) return;
      setState(() {
        _puedePublicar = permisos as bool;
        _avisos = List<Map<String, dynamic>>.from(rows);
        _cargando = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() { _error = e.toString(); _cargando = false; });
    }
  }

  Future<void> _publicar() async {
    final titulo = TextEditingController();
    final mensaje = TextEditingController();
    final guardar = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Nuevo aviso del coro'),
        content: SizedBox(width: 480, child: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: titulo, maxLength: 120, decoration: const InputDecoration(labelText: 'Título')),
          TextField(controller: mensaje, minLines: 3, maxLines: 6, maxLength: 2000, decoration: const InputDecoration(labelText: 'Aviso')),
        ])),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Volver')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Publicar')),
        ],
      ),
    );
    if (guardar != true) { titulo.dispose(); mensaje.dispose(); return; }
    final userId = _supabase.auth.currentUser?.id;
    if (userId == null || titulo.text.trim().length < 2 || mensaje.text.trim().length < 2) {
      _snack('Escribe un título y un aviso.');
      titulo.dispose(); mensaje.dispose(); return;
    }
    setState(() => _guardando = true);
    try {
      await _supabase.from('coro_avisos').insert({
        'organizacion_id': widget.organizacionId,
        'titulo': titulo.text.trim(),
        'mensaje': mensaje.text.trim(),
        'creado_por': userId,
      });
      await _cargar();
      _snack('Aviso publicado para el coro.');
    } catch (e) {
      _snack('No se pudo publicar el aviso: $e');
    } finally {
      titulo.dispose(); mensaje.dispose();
      if (mounted) setState(() => _guardando = false);
    }
  }

  void _snack(String texto) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(texto)));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Avisos del coro'), actions: [
      IconButton(tooltip: 'Actualizar', onPressed: _cargar, icon: const Icon(Icons.refresh)),
    ]),
    floatingActionButton: _puedePublicar ? FloatingActionButton.extended(
      onPressed: _guardando ? null : _publicar,
      icon: const Icon(Icons.campaign_outlined), label: const Text('Publicar aviso'),
    ) : null,
    body: _cargando ? const Center(child: CircularProgressIndicator())
      : _error != null ? Center(child: Padding(padding: const EdgeInsets.all(24), child: Text(_error!, textAlign: TextAlign.center)))
      : _avisos.isEmpty ? const Center(child: Text('Todavía no hay avisos del coro.'))
      : ListView.builder(padding: const EdgeInsets.all(16), itemCount: _avisos.length, itemBuilder: (context, index) {
        final aviso = _avisos[index];
        final fecha = DateTime.parse(aviso['created_at'].toString()).toLocal();
        return Card(child: ListTile(
          leading: const Icon(Icons.campaign_outlined),
          title: Text(aviso['titulo'].toString()),
          subtitle: Padding(padding: const EdgeInsets.only(top: 8), child: Text('${aviso['mensaje']}\n\n${fecha.day.toString().padLeft(2, '0')}/${fecha.month.toString().padLeft(2, '0')}/${fecha.year} · ${fecha.hour.toString().padLeft(2, '0')}:${fecha.minute.toString().padLeft(2, '0')}')),
          isThreeLine: true,
        ));
      }),
  );
}
