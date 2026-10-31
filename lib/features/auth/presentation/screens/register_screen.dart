import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final TextEditingController _nombresCtrl = TextEditingController();
  final TextEditingController _apPaternoCtrl = TextEditingController();
  final TextEditingController _apMaternoCtrl = TextEditingController();
  final TextEditingController _userCtrl = TextEditingController();
  final TextEditingController _passCtrl = TextEditingController();
  final TextEditingController _edadCtrl = TextEditingController();
  final TextEditingController _phoneCtrl = TextEditingController();
  bool _isLoading = false;

  Future<void> _registrarUsuario() async {
    final nombres = _nombresCtrl.text.trim();
    final apPaterno = _apPaternoCtrl.text.trim();
    final apMaterno = _apMaternoCtrl.text.trim();
    final usuario = _userCtrl.text.trim().toLowerCase().replaceAll(' ', '');
    final password = _passCtrl.text.trim();

    if (nombres.isEmpty ||
        apPaterno.isEmpty ||
        usuario.isEmpty ||
        password.isEmpty) {
      _mostrarMensaje(
        'Por favor, completa los campos obligatorios.',
        esError: true,
      );
      return;
    }

    if (password.length < 6) {
      _mostrarMensaje(
        'La contraseña debe tener al menos 6 caracteres.',
        esError: true,
      );
      return;
    }

    setState(() => _isLoading = true);

    final nombreCompleto = '$nombres $apPaterno $apMaterno'.trim();
    final fakeEmail = '$usuario@coral.app';

    try {
      final response = await Supabase.instance.client.auth.signUp(
        email: fakeEmail,
        password: password,
      );

      if (response.user != null) {
        await Supabase.instance.client.from('usuarios').insert({
          'id': response.user!.id,
          'nombre': nombreCompleto,
          'usuario': usuario,
          'edad': int.tryParse(_edadCtrl.text.trim()) ?? 0,
          'telefono': _phoneCtrl.text.trim(),
        });

        if (!mounted) return;
        context.go('/cuestionario');
      }
    } catch (e) {
      if (!mounted) return;
      // AQUÍ ESTÁ EL CAMBIO: Ahora mostrará el error real que envía Supabase
      _mostrarMensaje('Error real: $e', esError: true);
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _mostrarMensaje(String mensaje, {required bool esError}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(mensaje, style: const TextStyle(color: Colors.white)),
        backgroundColor: esError ? Colors.red.shade400 : Colors.green.shade500,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  @override
  void dispose() {
    _nombresCtrl.dispose();
    _apPaternoCtrl.dispose();
    _apMaternoCtrl.dispose();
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
          padding: const EdgeInsets.symmetric(horizontal: 24.0, vertical: 10.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Regístrate',
                style: TextStyle(
                  fontSize: 32,
                  fontWeight: FontWeight.bold,
                  color: Colors.black87,
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'Crea tu perfil con un usuario único',
                style: TextStyle(fontSize: 14, color: Colors.grey),
              ),
              const SizedBox(height: 32),

              _buildInputField(
                'Nombres',
                'Ej. Juan Carlos',
                Icons.person_outline,
                _nombresCtrl,
              ),
              const SizedBox(height: 16),

              Row(
                children: [
                  Expanded(
                    child: _buildInputField(
                      'Ap. Paterno',
                      'Ej. Pérez',
                      Icons.badge_outlined,
                      _apPaternoCtrl,
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: _buildInputField(
                      'Ap. Materno',
                      'Ej. López',
                      Icons.badge_outlined,
                      _apMaternoCtrl,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),

              _buildInputField(
                'Usuario único (sin espacios)',
                'ej. juanperez123',
                Icons.alternate_email,
                _userCtrl,
              ),
              const SizedBox(height: 16),

              _buildInputField(
                'Contraseña',
                '********',
                Icons.lock_outline,
                _passCtrl,
                isPassword: true,
              ),
              const SizedBox(height: 16),

              Row(
                children: [
                  Expanded(
                    child: _buildInputField(
                      'Edad',
                      'Ej. 25',
                      Icons.cake_outlined,
                      _edadCtrl,
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: _buildInputField(
                      'WhatsApp',
                      '71234567',
                      Icons.phone_outlined,
                      _phoneCtrl,
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 40),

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
                      ? const CircularProgressIndicator(color: Colors.white)
                      : const Text(
                          'Siguiente: Descubre tu Llamado',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildInputField(
    String label,
    String hint,
    IconData icon,
    TextEditingController controller, {
    bool isPassword = false,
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
          obscureText: isPassword,
          decoration: InputDecoration(
            hintText: hint,
            hintStyle: TextStyle(color: Colors.grey.shade400, fontSize: 14),
            prefixIcon: Icon(icon, color: Colors.grey.shade400, size: 20),
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 16,
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: Colors.grey.shade200, width: 1.5),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(
                color: const Color(0xFF246BFD),
                width: 1.5,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
