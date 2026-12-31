import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class PerfilMiembroScreen extends StatefulWidget {
  const PerfilMiembroScreen({super.key});

  @override
  State<PerfilMiembroScreen> createState() => _PerfilMiembroScreenState();
}

class _PerfilMiembroScreenState extends State<PerfilMiembroScreen> {
  final _supabase = Supabase.instance.client;
  final _formKey = GlobalKey<FormState>();
  final _nombre = TextEditingController();
  final _celular = TextEditingController();
  final _whatsapp = TextEditingController();
  final _direccion = TextEditingController();
  final _barrio = TextEditingController();
  final _emergenciaNombre = TextEditingController();
  final _emergenciaParentesco = TextEditingController();
  final _emergenciaTelefono = TextEditingController();
  final _alergias = TextEditingController();

  DateTime? _nacimiento;
  DateTime? _asisteDesde;
  DateTime? _bautizadoDesde;
  String? _distancia;
  String? _genero;
  bool? _bautizado;
  XFile? _fotoNueva;
  Uint8List? _fotoBytes;
  String? _fotoPath;
  String? _fotoUrl;
  bool _cargando = true;
  bool _guardando = false;
  bool _perfilExiste = false;
  String? _error;
  String? _errorGuardado;

  @override
  void initState() {
    super.initState();
    _cargarPerfil();
  }

  DateTime? _fecha(Object? valor) =>
      valor == null ? null : DateTime.tryParse(valor.toString());

  Future<void> _cargarPerfil() async {
    try {
      final usuario = _supabase.auth.currentUser;
      if (usuario == null) throw Exception('Inicia sesión para continuar.');

      final membresiaActiva = await _supabase
          .from('organizacion_miembros')
          .select('id')
          .eq('usuario_id', usuario.id)
          .eq('estado', 'activo')
          .limit(1)
          .maybeSingle();
      final rolGlobal = await _supabase
          .from('roles_globales')
          .select('usuario_id')
          .eq('usuario_id', usuario.id)
          .eq('rol', 'dueno_global')
          .eq('estado', 'activo')
          .maybeSingle();
      if (membresiaActiva == null && rolGlobal == null) {
        if (mounted) context.go('/solicitar-ingreso');
        return;
      }

      final perfil = await _supabase
          .from('perfiles_miembros')
          .select()
          .eq('usuario_id', usuario.id)
          .maybeSingle();
      final metadata = usuario.userMetadata ?? const <String, dynamic>{};
      if (perfil != null) {
        _perfilExiste = true;
        _nombre.text = perfil['nombre_completo']?.toString() ?? '';
        _celular.text = perfil['celular']?.toString() ?? '';
        _whatsapp.text = perfil['whatsapp']?.toString() ?? '';
        _direccion.text = perfil['direccion']?.toString() ?? '';
        _barrio.text = perfil['barrio']?.toString() ?? '';
        _emergenciaNombre.text =
            perfil['contacto_emergencia_nombre']?.toString() ?? '';
        _emergenciaParentesco.text =
            perfil['contacto_emergencia_parentesco']?.toString() ?? '';
        _emergenciaTelefono.text =
            perfil['contacto_emergencia_telefono']?.toString() ?? '';
        _alergias.text = perfil['alergias_medicamentos']?.toString() ?? '';
        _nacimiento = _fecha(perfil['fecha_nacimiento']);
        _asisteDesde = _fecha(perfil['asiste_desde']);
        _bautizadoDesde = _fecha(perfil['bautizado_desde']);
        _distancia = perfil['distancia_iglesia']?.toString();
        _genero = perfil['genero']?.toString();
        _bautizado = perfil['bautizado'] as bool?;
        _fotoPath = perfil['foto_path']?.toString();
        if (_fotoPath != null && _fotoPath!.isNotEmpty) {
          _fotoUrl = await _supabase.storage
              .from('coral_fotos_miembros')
              .createSignedUrl(_fotoPath!, 3600);
        }
      } else {
        _nombre.text = metadata['nombre']?.toString() ?? '';
      }
      if (!mounted) return;
      setState(() => _cargando = false);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString().replaceFirst('Exception: ', '');
        _cargando = false;
      });
    }
  }

  int? get _edad {
    final fecha = _nacimiento;
    if (fecha == null) return null;
    final hoy = DateTime.now();
    var edad = hoy.year - fecha.year;
    if (hoy.month < fecha.month ||
        (hoy.month == fecha.month && hoy.day < fecha.day)) {
      edad--;
    }
    return edad;
  }

  String _mostrarFecha(DateTime? fecha) {
    if (fecha == null) return 'Seleccionar fecha';
    return '${fecha.day.toString().padLeft(2, '0')}/'
        '${fecha.month.toString().padLeft(2, '0')}/${fecha.year}';
  }

  String _guardarFecha(DateTime? fecha) =>
      fecha == null ? '' : fecha.toIso8601String().substring(0, 10);

  Future<void> _elegirFecha({
    required DateTime? actual,
    required ValueChanged<DateTime> alElegir,
    DateTime? primera,
  }) async {
    final hoy = DateTime.now();
    final elegida = await showDatePicker(
      context: context,
      initialDate: actual ?? DateTime(hoy.year - 16, hoy.month, hoy.day),
      firstDate: primera ?? DateTime(1900),
      lastDate: hoy,
    );
    if (elegida != null) setState(() => alElegir(elegida));
  }

  Future<void> _elegirFoto() async {
    try {
      final foto = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        imageQuality: 82,
        maxWidth: 1400,
      );
      if (foto == null) return;
      final bytes = await foto.readAsBytes();
      if (!mounted) return;
      setState(() {
        _fotoNueva = foto;
        _fotoBytes = bytes;
      });
    } catch (e) {
      if (!mounted) return;
      _mensaje('No se pudo elegir la foto: $e', error: true);
    }
  }

  Future<void> _guardar() async {
    FocusScope.of(context).unfocus();
    setState(() => _errorGuardado = null);
    if (!_formKey.currentState!.validate()) {
      setState(() => _errorGuardado = 'Revisa los campos marcados antes de guardar.');
      return;
    }
    if (_nacimiento == null || _asisteDesde == null || _bautizado == null) {
      const mensaje = 'Completa fecha de nacimiento, asistencia y bautismo.';
      setState(() => _errorGuardado = mensaje);
      _mensaje(mensaje);
      return;
    }
    if (_distancia == null) {
      const mensaje = 'Selecciona si vives cerca o lejos de la iglesia.';
      setState(() => _errorGuardado = mensaje);
      _mensaje(mensaje);
      return;
    }
    if (_bautizado == true && _bautizadoDesde == null) {
      const mensaje = 'Indica desde cuándo estás bautizado.';
      setState(() => _errorGuardado = mensaje);
      _mensaje(mensaje);
      return;
    }
    final usuario = _supabase.auth.currentUser;
    if (usuario == null) {
      _mensaje('Tu sesión venció. Inicia sesión nuevamente.', error: true);
      return;
    }
    setState(() => _guardando = true);
    try {
      var fotoPath = _fotoPath;
      if (_fotoNueva != null && _fotoBytes != null) {
        final extension = _fotoNueva!.name.split('.').last.toLowerCase();
        fotoPath = '${usuario.id}/perfil.$extension';
        await _supabase.storage.from('coral_fotos_miembros').uploadBinary(
          fotoPath,
          _fotoBytes!,
          fileOptions: FileOptions(
            upsert: true,
            contentType: _fotoNueva!.mimeType ?? 'image/jpeg',
          ),
        );
      }
      await _supabase.from('perfiles_miembros').upsert({
        'usuario_id': usuario.id,
        'nombre_completo': _nombre.text.trim(),
        'fecha_nacimiento': _guardarFecha(_nacimiento),
        'celular': _celular.text.trim(),
        'whatsapp': _whatsapp.text.trim(),
        'direccion': _direccion.text.trim(),
        'barrio': _barrio.text.trim(),
        'distancia_iglesia': _distancia,
        'genero': _genero,
        'contacto_emergencia_nombre': _emergenciaNombre.text.trim(),
        'contacto_emergencia_parentesco': _emergenciaParentesco.text.trim(),
        'contacto_emergencia_telefono': _emergenciaTelefono.text.trim(),
        'alergias_medicamentos': _alergias.text.trim(),
        'bautizado': _bautizado,
        'bautizado_desde': _bautizado == true
            ? _guardarFecha(_bautizadoDesde)
            : null,
        'asiste_desde': _guardarFecha(_asisteDesde),
        'foto_path': fotoPath,
      }, onConflict: 'usuario_id');
      if (!mounted) return;
      // First-time members can go straight to the questionnaire. Returning
      // through the startup gate repeats several network checks first.
      // Keep that gate for profile edits so completed members return Home.
      context.go(_perfilExiste ? '/inicio' : '/cuestionario');
    } catch (e) {
      if (!mounted) return;
      final mensaje = 'No se pudo guardar la información: $e';
      setState(() => _errorGuardado = mensaje);
      _mensaje(mensaje, error: true);
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  void _mensaje(String texto, {bool error = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(texto),
        backgroundColor: error ? Colors.red.shade700 : null,
      ),
    );
  }

  Widget _campo(
    String etiqueta,
    TextEditingController controlador, {
    bool obligatorio = false,
    TextInputType? tipo,
    int maxLines = 1,
    String? ayuda,
  }) => TextFormField(
    controller: controlador,
    keyboardType: tipo,
    maxLines: maxLines,
    textCapitalization: TextCapitalization.sentences,
    decoration: InputDecoration(
      labelText: etiqueta,
      helperText: ayuda,
      border: const OutlineInputBorder(),
    ),
    validator: obligatorio
        ? (value) => value == null || value.trim().isEmpty
              ? 'Completa este dato.'
              : null
        : null,
  );

  Widget _fechaBoton(
    String etiqueta,
    DateTime? fecha,
    ValueChanged<DateTime> alElegir, {
    DateTime? primera,
  }) => OutlinedButton.icon(
    onPressed: _guardando
        ? null
        : () => _elegirFecha(actual: fecha, alElegir: alElegir, primera: primera),
    icon: const Icon(Icons.calendar_month_outlined),
    label: Text('$etiqueta: ${_mostrarFecha(fecha)}'),
  );

  Widget _seccion(String titulo, List<Widget> hijos) => Padding(
    padding: const EdgeInsets.only(bottom: 22),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(titulo, style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 12),
        ...hijos,
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    if (_cargando) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (_error != null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Completa tu información')),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(_error!, textAlign: TextAlign.center),
                const SizedBox(height: 12),
                FilledButton(onPressed: _cargarPerfil, child: const Text('Reintentar')),
              ],
            ),
          ),
        ),
      );
    }
    return Scaffold(
      appBar: AppBar(
        title: Text(_perfilExiste ? 'Mi información' : 'Completa tu información'),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: Form(
            key: _formKey,
            child: ListView(
              padding: const EdgeInsets.all(20),
              children: [
                const Text(
                  'Completa la información para continuar y mantener tus datos actualizados.',
                  style: TextStyle(height: 1.45),
                ),
                const SizedBox(height: 20),
                Center(
                  child: InkWell(
                    onTap: _elegirFoto,
                    borderRadius: BorderRadius.circular(60),
                    child: CircleAvatar(
                      radius: 48,
                      backgroundImage: _fotoBytes != null
                          ? MemoryImage(_fotoBytes!)
                          : (_fotoUrl == null ? null : NetworkImage(_fotoUrl!))
                                as ImageProvider<Object>?,
                      child: _fotoBytes == null && _fotoUrl == null
                          ? const Icon(Icons.add_a_photo_outlined, size: 30)
                          : null,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                const Text('Foto de perfil (opcional)', textAlign: TextAlign.center),
                const SizedBox(height: 20),
                _seccion('Datos personales', [
                  _campo('Nombre completo', _nombre, obligatorio: true),
                  const SizedBox(height: 12),
                  _fechaBoton(
                    'Fecha de nacimiento',
                    _nacimiento,
                    (fecha) => _nacimiento = fecha,
                    primera: DateTime(1900),
                  ),
                  if (_edad != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text('Edad calculada: $_edad años'),
                    ),
                  const SizedBox(height: 12),
                  _campo('Celular', _celular, obligatorio: true, tipo: TextInputType.phone),
                  const SizedBox(height: 12),
                  _campo('WhatsApp', _whatsapp, obligatorio: true, tipo: TextInputType.phone),
                  const SizedBox(height: 12),
                  _campo('Dirección', _direccion),
                  const SizedBox(height: 12),
                  _campo('Barrio', _barrio),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    initialValue: _distancia,
                    decoration: const InputDecoration(
                      labelText: '¿Vives cerca o lejos de la iglesia?',
                      border: OutlineInputBorder(),
                    ),
                    items: const [
                      DropdownMenuItem(value: 'cerca', child: Text('Cerca')),
                      DropdownMenuItem(value: 'lejos', child: Text('Lejos')),
                    ],
                    onChanged: _guardando
                        ? null
                        : (value) => setState(() => _distancia = value),
                    validator: (value) => value == null
                        ? 'Selecciona una opción.'
                        : null,
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    initialValue: _genero,
                    decoration: const InputDecoration(
                      labelText: 'Género (opcional)',
                      helperText:
                          'Se usa para formar equipos equilibrados de evangelismo.',
                      border: OutlineInputBorder(),
                    ),
                    items: const [
                      DropdownMenuItem(value: 'hombre', child: Text('Hombre')),
                      DropdownMenuItem(value: 'mujer', child: Text('Mujer')),
                    ],
                    onChanged: _guardando
                        ? null
                        : (value) => setState(() => _genero = value),
                  ),
                ]),
                _seccion('Contacto de emergencia', [
                  _campo('Nombre', _emergenciaNombre, obligatorio: true),
                  const SizedBox(height: 12),
                  _campo('Parentesco', _emergenciaParentesco, obligatorio: true),
                  const SizedBox(height: 12),
                  _campo('Celular', _emergenciaTelefono, obligatorio: true, tipo: TextInputType.phone),
                  const SizedBox(height: 12),
                  _campo(
                    'Alergias o medicamentos importantes',
                    _alergias,
                    maxLines: 3,
                    ayuda: 'Puedes dejarlo vacío si no hay información que debamos conocer.',
                  ),
                ]),
                _seccion('Información de la iglesia', [
                  _fechaBoton(
                    '¿Desde cuándo asistes?',
                    _asisteDesde,
                    (fecha) => _asisteDesde = fecha,
                    primera: DateTime(1900),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<bool>(
                    initialValue: _bautizado,
                    decoration: const InputDecoration(
                      labelText: '¿Ya estás bautizado?',
                      border: OutlineInputBorder(),
                    ),
                    items: const [
                      DropdownMenuItem(value: true, child: Text('Sí')),
                      DropdownMenuItem(value: false, child: Text('No')),
                    ],
                    onChanged: _guardando
                        ? null
                        : (value) => setState(() {
                            _bautizado = value;
                            if (value != true) _bautizadoDesde = null;
                          }),
                    validator: (value) => value == null
                        ? 'Selecciona una opción.'
                        : null,
                  ),
                  if (_bautizado == true) ...[
                    const SizedBox(height: 12),
                    _fechaBoton(
                      '¿Desde cuándo?',
                      _bautizadoDesde,
                      (fecha) => _bautizadoDesde = fecha,
                      primera: DateTime(1900),
                    ),
                  ],
                ]),
                if (_errorGuardado != null) ...[
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Text(
                      _errorGuardado!,
                      style: TextStyle(color: Colors.red.shade700),
                    ),
                  ),
                ],
                FilledButton.icon(
                  onPressed: _guardando ? null : _guardar,
                  icon: _guardando
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.arrow_forward),
                  label: Text(
                    _guardando
                        ? 'Guardando...'
                        : _perfilExiste
                        ? 'Guardar cambios'
                        : 'Guardar y continuar al cuestionario',
                  ),
                  style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  void dispose() {
    _nombre.dispose();
    _celular.dispose();
    _whatsapp.dispose();
    _direccion.dispose();
    _barrio.dispose();
    _emergenciaNombre.dispose();
    _emergenciaParentesco.dispose();
    _emergenciaTelefono.dispose();
    _alergias.dispose();
    super.dispose();
  }
}
