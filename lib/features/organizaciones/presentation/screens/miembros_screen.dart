import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class MiembrosScreen extends StatefulWidget {
  final String organizacionId;

  const MiembrosScreen({super.key, required this.organizacionId});

  @override
  State<MiembrosScreen> createState() => _MiembrosScreenState();
}

class _MiembrosScreenState extends State<MiembrosScreen> {
  final _supabase = Supabase.instance.client;
  final _busqueda = TextEditingController();
  bool _cargando = true;
  String? _error;
  List<Map<String, dynamic>> _miembros = [];

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  @override
  void dispose() {
    _busqueda.dispose();
    super.dispose();
  }

  Future<void> _cargar() async {
    setState(() { _cargando = true; _error = null; });
    try {
      final membresias = await _supabase.from('organizacion_miembros')
          .select('id, usuario_id, rol, estado, created_at')
          .eq('organizacion_id', widget.organizacionId)
          .eq('estado', 'activo');
      final usuarios = membresias.map((m) => m['usuario_id'].toString()).toList();
      final perfiles = usuarios.isEmpty
          ? <Map<String, dynamic>>[]
          : List<Map<String, dynamic>>.from(await _supabase.from('perfiles_miembros')
              .select('usuario_id, nombre_completo, celular, whatsapp, foto_path')
              .inFilter('usuario_id', usuarios));
      final porUsuario = {for (final perfil in perfiles) perfil['usuario_id'].toString(): perfil};
      final resultado = <Map<String, dynamic>>[];
      for (final membresia in membresias) {
        final perfil = porUsuario[membresia['usuario_id'].toString()];
        String? fotoUrl;
        final ruta = perfil?['foto_path']?.toString();
        if (ruta != null && ruta.isNotEmpty) {
          try {
            fotoUrl = await _supabase.storage.from('coral_fotos_miembros').createSignedUrl(ruta, 3600);
          } catch (_) {}
        }
        resultado.add({...membresia, 'perfil': perfil, 'foto_url': fotoUrl});
      }
      resultado.sort((a, b) => (a['perfil']?['nombre_completo']?.toString() ?? 'Integrante')
          .toLowerCase().compareTo((b['perfil']?['nombre_completo']?.toString() ?? 'Integrante').toLowerCase()));
      if (!mounted) return;
      setState(() { _miembros = resultado; _cargando = false; });
    } catch (e) {
      if (!mounted) return;
      setState(() { _error = e.toString(); _cargando = false; });
    }
  }

  String _nombreRol(String rol) => switch (rol) {
    'propietario' => 'Propietario',
    'administrador' => 'Administrador',
    'lider' => 'Líder',
    _ => 'Miembro',
  };

  @override
  Widget build(BuildContext context) {
    final texto = _busqueda.text.trim().toLowerCase();
    final visibles = _miembros.where((m) {
      final perfil = m['perfil'] as Map<String, dynamic>?;
      final nombre = perfil?['nombre_completo']?.toString().toLowerCase() ?? 'integrante';
      final contacto = '${perfil?['celular'] ?? ''} ${perfil?['whatsapp'] ?? ''}'.toLowerCase();
      return nombre.contains(texto) || contacto.contains(texto);
    }).toList();
    return Scaffold(
      appBar: AppBar(title: const Text('Miembros'), actions: [
        IconButton(tooltip: 'Actualizar', onPressed: _cargar, icon: const Icon(Icons.refresh)),
      ]),
      body: _cargando ? const Center(child: CircularProgressIndicator())
          : _error != null ? Center(child: Padding(padding: const EdgeInsets.all(24), child: Column(
              mainAxisSize: MainAxisSize.min, children: [Text(_error!, textAlign: TextAlign.center), const SizedBox(height: 12), FilledButton(onPressed: _cargar, child: const Text('Reintentar'))],
            )))
          : Column(children: [
              Padding(padding: const EdgeInsets.fromLTRB(16, 16, 16, 8), child: TextField(
                controller: _busqueda,
                decoration: InputDecoration(labelText: 'Buscar miembros', prefixIcon: const Icon(Icons.search), suffixIcon: _busqueda.text.isEmpty ? null : IconButton(onPressed: () { _busqueda.clear(); setState(() {}); }, icon: const Icon(Icons.clear)), border: const OutlineInputBorder()),
                onChanged: (_) => setState(() {}),
              )),
              Padding(padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8), child: Align(
                alignment: Alignment.centerLeft,
                child: Text('${visibles.length} de ${_miembros.length} miembros activos'),
              )),
              Expanded(child: visibles.isEmpty ? Center(child: Text(_miembros.isEmpty ? 'Todavía no hay miembros activos.' : 'No se encontraron miembros.'))
                : ListView.builder(padding: const EdgeInsets.fromLTRB(12, 0, 12, 16), itemCount: visibles.length, itemBuilder: (context, index) {
                    final miembro = visibles[index];
                    final perfil = miembro['perfil'] as Map<String, dynamic>?;
                    final nombre = perfil?['nombre_completo']?.toString() ?? 'Perfil pendiente';
                    final contactos = <String>{
                      if ((perfil?['celular']?.toString() ?? '').isNotEmpty) 'Celular: ${perfil!['celular']}',
                      if ((perfil?['whatsapp']?.toString() ?? '').isNotEmpty) 'WhatsApp: ${perfil!['whatsapp']}',
                    };
                    return Card(child: ListTile(
                      leading: CircleAvatar(backgroundImage: miembro['foto_url'] == null ? null : NetworkImage(miembro['foto_url'] as String), child: miembro['foto_url'] == null ? Text(nombre.isEmpty ? '?' : nombre[0].toUpperCase()) : null),
                      title: Text(nombre),
                      subtitle: Text(contactos.isEmpty ? _nombreRol(miembro['rol'].toString()) : '${_nombreRol(miembro['rol'].toString())}\n${contactos.join(' · ')}'),
                      isThreeLine: contactos.isNotEmpty,
                    ));
                  })),
            ]),
    );
  }
}
