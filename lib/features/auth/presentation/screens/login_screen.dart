import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter/foundation.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final TextEditingController _userCtrl = TextEditingController();
  final TextEditingController _passwordCtrl = TextEditingController();

  bool _isLoading = false;
  bool _rememberMe = false;
  bool _obscurePassword = true;

  final supabase = Supabase.instance.client;

  @override
  void initState() {
    super.initState();
    _cargarUsuarioGuardado();
  }

  Future<void> _cargarUsuarioGuardado() async {
    final prefs = await SharedPreferences.getInstance();

    if (!mounted) return;

    final guardado = prefs.getString('usuario_guardado');

    if (guardado != null && guardado.isNotEmpty) {
      setState(() {
        _userCtrl.text = guardado;
        _rememberMe = true;
      });
    }
  }

  Future<void> _iniciarSesion() async {
    final input = _userCtrl.text.trim();
    final password = _passwordCtrl.text;

    if (input.isEmpty || password.isEmpty) {
      _mostrarMensaje(
        'Completa tu usuario o correo y contraseña.',
        esError: true,
      );
      return;
    }

    setState(() => _isLoading = true);

    try {
      if (input.contains('@')) {
        // Inicio de sesión con correo electrónico.
        await supabase.auth.signInWithPassword(
          email: input.toLowerCase(),
          password: password,
        );
      } else {
        // Inicio de sesión con nombre de usuario.
        final response = await supabase.functions.invoke(
          'login-username',
          body: {'username': input.toLowerCase(), 'password': password},
        );

        if (response.status != 200) {
          throw Exception('Credenciales incorrectas');
        }

        final data = response.data;

        if (data is! Map || data['session'] == null) {
          throw Exception('No se recibió una sesión válida');
        }

        final session = data['session'];
        final refreshToken = session['refresh_token'];

        if (refreshToken == null || refreshToken.toString().isEmpty) {
          throw Exception('No se recibió el token de sesión');
        }

        // Guardar la sesión en Supabase Flutter.
        await supabase.auth.setSession(refreshToken.toString());
      }

      // Recordar el identificador si el usuario lo solicita.
      final prefs = await SharedPreferences.getInstance();

      if (_rememberMe) {
        await prefs.setString('usuario_guardado', input);
      } else {
        await prefs.remove('usuario_guardado');
      }

      if (!mounted) return;

      context.go('/cuestionario');
    } catch (e) {
      if (!mounted) return;

      _mostrarMensaje(
        'Usuario, correo o contraseña incorrectos. Verifica tus datos.',
        esError: true,
      );
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _recuperarPassword() async {
    String emailIngresado = '';

    final email = await showDialog<String>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Recuperar contraseña'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'Escribe el correo electrónico asociado a tu cuenta '
                'para recibir un enlace de recuperación.',
              ),
              const SizedBox(height: 16),
              TextField(
                keyboardType: TextInputType.emailAddress,
                onChanged: (value) {
                  emailIngresado = value;
                },
                decoration: const InputDecoration(
                  labelText: 'Correo electrónico',
                  border: OutlineInputBorder(),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Cancelar'),
            ),
            ElevatedButton(
              onPressed: () {
                Navigator.pop(dialogContext, emailIngresado.trim());
              },
              child: const Text('Enviar'),
            ),
          ],
        );
      },
    );

    if (email == null || email.isEmpty) return;

    if (!email.contains('@') || !email.contains('.')) {
      _mostrarMensaje('Escribe un correo válido.', esError: true);
      return;
    }

    try {
      final redirectUrl = kIsWeb
          ? '${Uri.base.origin}/#/reset-password'
          : 'io.supabase.coral://login-callback';

      await supabase.auth.resetPasswordForEmail(
        email.toLowerCase(),
        redirectTo: redirectUrl,
      );

      if (!mounted) return;

      _mostrarMensaje(
        'Si el correo está registrado, recibirás un enlace para recuperar tu contraseña.',
        esError: false,
      );
    } on AuthException catch (e) {
      if (!mounted) return;

      _mostrarMensaje(
        'No se pudo enviar el correo: ${e.message}',
        esError: true,
      );
    } catch (e, stackTrace) {
      debugPrint('ERROR AL RECUPERAR CONTRASEÑA: $e');
      debugPrint('DETALLES: $stackTrace');

      if (!mounted) return;

      _mostrarMensaje('Error: $e', esError: true);
    }
  }

  void _mostrarMensaje(String mensaje, {required bool esError}) {
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(mensaje, style: const TextStyle(color: Colors.white)),
        backgroundColor: esError ? Colors.red.shade400 : Colors.green.shade500,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
    );
  }

  @override
  void dispose() {
    _userCtrl.dispose();
    _passwordCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        width: double.infinity,
        height: double.infinity,
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFFFFF0E6), Color(0xFFEAE6F5)],
          ),
        ),
        child: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 40),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                const SizedBox(height: 20),

                const Text(
                  'Iniciar Sesión',
                  style: TextStyle(
                    fontSize: 32,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF1A1A24),
                  ),
                ),

                const SizedBox(height: 12),

                const Text(
                  'Ingresa tu usuario o correo para entrar',
                  style: TextStyle(fontSize: 14, color: Colors.black54),
                ),

                const SizedBox(height: 40),

                Container(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: TextField(
                    controller: _userCtrl,
                    keyboardType: TextInputType.emailAddress,
                    decoration: InputDecoration(
                      hintText: 'Usuario único o correo electrónico',
                      hintStyle: TextStyle(
                        color: Colors.grey.shade400,
                        fontSize: 14,
                      ),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 18,
                      ),
                      border: InputBorder.none,
                      prefixIcon: const Icon(
                        Icons.person_outline,
                        color: Colors.grey,
                      ),
                    ),
                  ),
                ),

                const SizedBox(height: 16),

                Container(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: TextField(
                    controller: _passwordCtrl,
                    obscureText: _obscurePassword,
                    decoration: InputDecoration(
                      hintText: 'Contraseña',
                      hintStyle: TextStyle(
                        color: Colors.grey.shade400,
                        fontSize: 14,
                      ),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 18,
                      ),
                      border: InputBorder.none,
                      prefixIcon: const Icon(
                        Icons.lock_outline,
                        color: Colors.grey,
                      ),
                      suffixIcon: IconButton(
                        icon: Icon(
                          _obscurePassword
                              ? Icons.visibility_off_outlined
                              : Icons.visibility_outlined,
                          color: Colors.grey.shade400,
                        ),
                        onPressed: () {
                          setState(() {
                            _obscurePassword = !_obscurePassword;
                          });
                        },
                      ),
                    ),
                    onSubmitted: (_) {
                      if (!_isLoading) {
                        _iniciarSesion();
                      }
                    },
                  ),
                ),

                const SizedBox(height: 16),

                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        SizedBox(
                          height: 24,
                          width: 24,
                          child: Checkbox(
                            value: _rememberMe,
                            onChanged: (value) {
                              setState(() {
                                _rememberMe = value ?? false;
                              });
                            },
                            activeColor: const Color(0xFF2E65F3),
                          ),
                        ),
                        const SizedBox(width: 8),
                        const Text(
                          'Recordarme',
                          style: TextStyle(fontSize: 13, color: Colors.black54),
                        ),
                      ],
                    ),

                    TextButton(
                      onPressed: _isLoading ? null : _recuperarPassword,
                      style: TextButton.styleFrom(
                        padding: EdgeInsets.zero,
                        minimumSize: Size.zero,
                      ),
                      child: const Text(
                        '¿Olvidaste tu contraseña?',
                        style: TextStyle(
                          color: Color(0xFF2E65F3),
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 32),

                SizedBox(
                  width: double.infinity,
                  height: 56,
                  child: ElevatedButton(
                    onPressed: _isLoading ? null : _iniciarSesion,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF2E65F3),
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      elevation: 0,
                    ),
                    child: _isLoading
                        ? const SizedBox(
                            height: 20,
                            width: 20,
                            child: CircularProgressIndicator(
                              color: Colors.white,
                              strokeWidth: 2,
                            ),
                          )
                        : const Text(
                            'Iniciar Sesión',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                  ),
                ),

                const SizedBox(height: 32),

                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Text(
                      '¿No tienes una cuenta? ',
                      style: TextStyle(color: Colors.black54, fontSize: 14),
                    ),
                    TextButton(
                      onPressed: () => context.go('/register'),
                      style: TextButton.styleFrom(
                        padding: EdgeInsets.zero,
                        minimumSize: Size.zero,
                      ),
                      child: const Text(
                        'Regístrate',
                        style: TextStyle(
                          color: Color(0xFF2E65F3),
                          fontWeight: FontWeight.bold,
                          fontSize: 14,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
