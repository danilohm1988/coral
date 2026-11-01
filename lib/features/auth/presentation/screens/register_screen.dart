import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _nombresCtrl = TextEditingController();
  final _apPaternoCtrl = TextEditingController();
  final _apMaternoCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _userCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  final _edadCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();

  bool _isLoading = false;
  bool _obscurePassword = true;

  Future<void> _registrarUsuario() async {
    final nombres = _nombresCtrl.text.trim();
    final apPaterno = _apPaternoCtrl.text.trim();
    final apMaterno = _apMaternoCtrl.text.trim();
    final email = _emailCtrl.text.trim().toLowerCase();
    final usuario = _userCtrl.text.trim().toLowerCase();
    final password = _passCtrl.text;

    if (nombres.isEmpty ||
        apPaterno.isEmpty ||
        email.isEmpty ||
        usuario.isEmpty ||
        password.isEmpty) {
      _mostrarMensaje('Completa todos los campos obligatorios.', esError: true);
      return;
    }

    final emailValido = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email);

    if (!emailValido) {
      _mostrarMensaje('Ingresa un correo electrónico válido.', esError: true);
      return;
    }

    final usuarioValido = RegExp(r'^[a-z0-9_]{3,20}$').hasMatch(usuario);

    if (!usuarioValido) {
      _mostrarMensaje(
        'El usuario debe tener entre 3 y 20 caracteres: letras, números o guion bajo.',
        esError: true,
      );
      return;
    }

    if (password.length < 8) {
      _mostrarMensaje(
        'La contraseña debe tener al menos 8 caracteres.',
        esError: true,
      );
      return;
    }

    if (!mounted) return;
    setState(() => _isLoading = true);

    final nombreCompleto = [
      nombres,
      apPaterno,
      apMaterno,
    ].where((parte) => parte.isNotEmpty).join(' ');

    try {
      final response = await Supabase.instance.client.auth.signUp(
        email: email,
        password: password,
        data: {
          'nombre': nombreCompleto,
          'usuario': usuario,
          'edad': int.tryParse(_edadCtrl.text.trim()) ?? 0,
          'telefono': _phoneCtrl.text.trim(),
        },
      );

      if (!mounted) return;

      if (response.user == null) {
        _mostrarMensaje(
          'No se pudo crear la cuenta. Inténtalo nuevamente.',
          esError: true,
        );
        return;
      }

      if (response.session != null) {
        context.go('/cuestionario');
      } else {
        _mostrarMensaje(
          '¡Cuenta creada! Revisa tu correo y confirma tu dirección para iniciar sesión.',
          esError: false,
        );

        await Future.delayed(const Duration(seconds: 2));

        if (mounted) {
          context.go('/login');
        }
      }
    } on AuthException catch (e) {
      if (!mounted) return;

      _mostrarMensaje(_traducirError(e.message), esError: true);
    } catch (e) {
      if (!mounted) return;

      _mostrarMensaje(
        'Ocurrió un error inesperado. Inténtalo nuevamente.',
        esError: true,
      );

      debugPrint('Error de registro Coral: $e');
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  String _traducirError(String mensaje) {
    final error = mensaje.toLowerCase();

    if (error.contains('already registered') ||
        error.contains('already exists')) {
      return 'Este correo electrónico ya tiene una cuenta.';
    }

    if (error.contains('password')) {
      return 'La contraseña no cumple los requisitos.';
    }

    if (error.contains('signup') && error.contains('disabled')) {
      return 'El registro está deshabilitado en Supabase.';
    }

    if (error.contains('username_taken')) {
      return 'Ese nombre de usuario ya está ocupado.';
    }

    return mensaje;
  }

  void _mostrarMensaje(String mensaje, {required bool esError}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(mensaje),
        backgroundColor: esError ? Colors.red.shade400 : Colors.green.shade600,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Widget _campo({
    required String label,
    required String hint,
    required IconData icon,
    required TextEditingController controller,
    TextInputType keyboardType = TextInputType.text,
    bool password = false,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontWeight: FontWeight.w600,
            fontSize: 13,
            color: Colors.black87,
          ),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: controller,
          keyboardType: keyboardType,
          obscureText: password && _obscurePassword,
          autocorrect: false,
          enableSuggestions: !password,
          decoration: InputDecoration(
            hintText: hint,
            prefixIcon: Icon(icon, color: Colors.grey.shade500),
            suffixIcon: password
                ? IconButton(
                    icon: Icon(
                      _obscurePassword
                          ? Icons.visibility_off_outlined
                          : Icons.visibility_outlined,
                    ),
                    onPressed: () {
                      setState(() {
                        _obscurePassword = !_obscurePassword;
                      });
                    },
                  )
                : null,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: Colors.grey.shade300),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(
                color: Color(0xFF246BFD),
                width: 1.5,
              ),
            ),
          ),
        ),
      ],
    );
  }

  @override
  void dispose() {
    _nombresCtrl.dispose();
    _apPaternoCtrl.dispose();
    _apMaternoCtrl.dispose();
    _emailCtrl.dispose();
    _userCtrl.dispose();
    _passCtrl.dispose();
    _edadCtrl.dispose();
    _phoneCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.black87),
          onPressed: () => context.go('/login'),
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Crear cuenta',
                style: TextStyle(
                  fontSize: 32,
                  fontWeight: FontWeight.bold,
                  color: Colors.black87,
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'Únete a la comunidad Coral.',
                style: TextStyle(fontSize: 14, color: Colors.grey),
              ),
              const SizedBox(height: 30),

              _campo(
                label: 'Nombres *',
                hint: 'Ej. Juan Carlos',
                icon: Icons.person_outline,
                controller: _nombresCtrl,
              ),
              const SizedBox(height: 16),

              _campo(
                label: 'Apellido paterno *',
                hint: 'Ej. Pérez',
                icon: Icons.badge_outlined,
                controller: _apPaternoCtrl,
              ),
              const SizedBox(height: 16),

              _campo(
                label: 'Apellido materno',
                hint: 'Ej. López',
                icon: Icons.badge_outlined,
                controller: _apMaternoCtrl,
              ),
              const SizedBox(height: 16),

              _campo(
                label: 'Correo electrónico *',
                hint: 'tunombre@ejemplo.com',
                icon: Icons.email_outlined,
                controller: _emailCtrl,
                keyboardType: TextInputType.emailAddress,
              ),
              const SizedBox(height: 16),

              _campo(
                label: 'Nombre de usuario *',
                hint: 'Ej. juanperez123',
                icon: Icons.alternate_email,
                controller: _userCtrl,
              ),
              const Padding(
                padding: EdgeInsets.only(top: 6),
                child: Text(
                  'Entre 3 y 20 caracteres. Usa letras, números o guion bajo.',
                  style: TextStyle(fontSize: 11, color: Colors.grey),
                ),
              ),
              const SizedBox(height: 16),

              _campo(
                label: 'Contraseña *',
                hint: 'Mínimo 8 caracteres',
                icon: Icons.lock_outline,
                controller: _passCtrl,
                password: true,
              ),
              const SizedBox(height: 16),

              _campo(
                label: 'Edad',
                hint: 'Ej. 25',
                icon: Icons.cake_outlined,
                controller: _edadCtrl,
                keyboardType: TextInputType.number,
              ),
              const SizedBox(height: 16),

              _campo(
                label: 'WhatsApp',
                hint: '71234567',
                icon: Icons.phone_outlined,
                controller: _phoneCtrl,
                keyboardType: TextInputType.phone,
              ),

              const SizedBox(height: 32),

              SizedBox(
                width: double.infinity,
                height: 56,
                child: ElevatedButton(
                  onPressed: _isLoading ? null : _registrarUsuario,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Theme.of(context).colorScheme.primary,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: _isLoading
                      ? const SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(
                            color: Colors.white,
                            strokeWidth: 2,
                          ),
                        )
                      : const Text(
                          'Crear mi cuenta',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                ),
              ),

              const SizedBox(height: 20),

              Center(
                child: TextButton(
                  onPressed: () => context.go('/login'),
                  child: const Text('¿Ya tienes una cuenta? Inicia sesión'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
