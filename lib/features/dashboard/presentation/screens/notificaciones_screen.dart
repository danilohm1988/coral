import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class NotificacionesScreen extends StatefulWidget {
  const NotificacionesScreen({super.key});

  @override
  State<NotificacionesScreen> createState() => _NotificacionesScreenState();
}

class _NotificacionesScreenState extends State<NotificacionesScreen> {
  final _db = Supabase.instance.client;
  List<Map<String, dynamic>> _items = [];
  bool _cargando = true;
  bool _actualizando = false;
  String? _error;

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
      final uid = _db.auth.currentUser?.id;
      if (uid == null) throw Exception('Inicia sesión para ver tus avisos.');
      final rows = await _db
          .from('coral_notificaciones')
          .select(
            'id, organizacion_id, tipo, titulo, mensaje, ruta, creada_en, leida_en',
          )
          .eq('usuario_id', uid)
          .order('creada_en', ascending: false)
          .limit(150);
      if (!mounted) return;
      setState(() {
        _items = List<Map<String, dynamic>>.from(rows);
        _cargando = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.toString().replaceFirst('Exception: ', '');
        _cargando = false;
      });
    }
  }

  Future<void> _marcarTodasLeidas() async {
    final uid = _db.auth.currentUser?.id;
    if (uid == null || _items.every((item) => item['leida_en'] != null)) return;
    setState(() => _actualizando = true);
    try {
      await _db
          .from('coral_notificaciones')
          .update({'leida_en': DateTime.now().toUtc().toIso8601String()})
          .eq('usuario_id', uid)
          .isFilter('leida_en', null);
      await _cargar();
    } catch (error) {
      _mensaje('No se pudieron marcar como leídos: $error');
    } finally {
      if (mounted) setState(() => _actualizando = false);
    }
  }

  Future<void> _abrir(Map<String, dynamic> item) async {
    final uid = _db.auth.currentUser?.id;
    if (uid == null) return;
    if (item['leida_en'] == null) {
      try {
        await _db
            .from('coral_notificaciones')
            .update({'leida_en': DateTime.now().toUtc().toIso8601String()})
            .eq('id', item['id'].toString())
            .eq('usuario_id', uid);
      } catch (error) {
        _mensaje('No se pudo actualizar el aviso: $error');
        return;
      }
    }
    if (!mounted) return;
    final ruta = item['ruta']?.toString() ?? '/inicio';
    context.go(ruta.startsWith('/') ? ruta : '/inicio');
  }

  String _fecha(Object? valor) {
    final fecha = DateTime.tryParse(valor?.toString() ?? '')?.toLocal();
    if (fecha == null) return '';
    return '${fecha.day.toString().padLeft(2, '0')}/${fecha.month.toString().padLeft(2, '0')}/${fecha.year} · ${fecha.hour.toString().padLeft(2, '0')}:${fecha.minute.toString().padLeft(2, '0')}';
  }

  void _mensaje(String texto) {
    if (mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(texto)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final pendientes = _items.where((item) => item['leida_en'] == null).length;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Notificaciones'),
        actions: [
          IconButton(
            tooltip: 'Marcar todas como leídas',
            onPressed: _actualizando || pendientes == 0
                ? null
                : _marcarTodasLeidas,
            icon: const Icon(Icons.done_all),
          ),
          IconButton(
            tooltip: 'Actualizar',
            onPressed: _cargar,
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
                    FilledButton.icon(
                      onPressed: _cargar,
                      icon: const Icon(Icons.refresh),
                      label: const Text('Reintentar'),
                    ),
                  ],
                ),
              ),
            )
          : _items.isEmpty
          ? const Center(child: Text('No tienes notificaciones por ahora.'))
          : RefreshIndicator(
              onRefresh: _cargar,
              child: ListView.separated(
                padding: const EdgeInsets.all(12),
                itemCount: _items.length,
                separatorBuilder: (_, __) => const SizedBox(height: 6),
                itemBuilder: (context, index) {
                  final item = _items[index];
                  final leida = item['leida_en'] != null;
                  final tipo = item['tipo']?.toString();
                  final icono = switch (tipo) {
                    'tarea_asignada' => Icons.assignment_outlined,
                    'informe_secretaria' => Icons.article_outlined,
                    'actividad_calendario' => Icons.event_available_outlined,
                    'coro_dos_ausencias' => Icons.music_note_outlined,
                    'coro_cancion_publicada' => Icons.library_music_outlined,
                    'coro_cancion_musicos' => Icons.queue_music_outlined,
                    'coro_justificacion_pendiente' =>
                      Icons.mark_email_unread_outlined,
                    'coro_respuesta_justificacion' => Icons.reply_outlined,
                    _ => Icons.campaign_outlined,
                  };
                  return Card(
                    child: ListTile(
                      leading: Icon(icono),
                      title: Text(
                        item['titulo'].toString(),
                        style: TextStyle(
                          fontWeight: leida
                              ? FontWeight.normal
                              : FontWeight.bold,
                        ),
                      ),
                      subtitle: Text(
                        '${item['mensaje']}\n${_fecha(item['creada_en'])}',
                      ),
                      isThreeLine: true,
                      trailing: leida
                          ? null
                          : const Icon(
                              Icons.circle,
                              size: 10,
                              color: Colors.blue,
                            ),
                      onTap: () => _abrir(item),
                    ),
                  );
                },
              ),
            ),
    );
  }
}
