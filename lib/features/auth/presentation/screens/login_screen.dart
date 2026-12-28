import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key, this.onLoginSuccess});

  /// Called when a parent screen owns the post-login destination.
  final VoidCallback? onLoginSuccess;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final TextEditingController _userCtrl = TextEditingController();
  final TextEditingController _passwordCtrl = TextEditingController();

  bool _isLoading = false;
  bool _rememberMe = false;
  bool _obscurePassword = true;
  bool _isSendingRecovery = false;

  static const Color _primary = Color(0xFF3157D5);
  static const Color _dark = Color(0xFF17213D);
  static const Color _muted = Color(0xFF7D879D);
  static const Color _background = Color(0xFFF4F6FC);

  @override
  void initState() {
    super.initState();
    _cargarUsuarioGuardado();
  }

  Future<void> _cargarUsuarioGuardado() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!mounted) return;

      final usuarioGuardado = prefs.getString('usuario_guardado');

      if (usuarioGuardado != null && usuarioGuardado.isNotEmpty) {
        setState(() {
          _userCtrl.text = usuarioGuardado;
          _rememberMe = true;
        });
      }
    } catch (_) {
      // La aplicación puede continuar aunque no se pueda leer la preferencia.
    }
  }

  Future<void> _iniciarSesion() async {
    FocusScope.of(context).unfocus();

    if (!_formKey.currentState!.validate()) return;

    final inputText = _userCtrl.text.trim().toLowerCase().replaceAll(' ', '');
    final password = _passwordCtrl.text;

    setState(() => _isLoading = true);

    try {
      final supabase = Supabase.instance.client;

      if (inputText.contains('@')) {
        await supabase.auth.signInWithPassword(
          email: inputText,
          password: password,
        );
      } else {
        final response = await supabase.functions.invoke(
          'login-username',
          body: {'username': inputText, 'password': password},
        );

        if (response.status != 200 || response.data == null) {
          throw const AuthException('No se pudo validar el usuario.');
        }

        final data = response.data;

        if (data is! Map || data['session'] is! Map) {
          throw const AuthException('Respuesta de autenticación inválida.');
        }

        final session = data['session'] as Map;
        final refreshToken = session['refresh_token'];

        if (refreshToken is! String || refreshToken.isEmpty) {
          throw const AuthException('No se recibió una sesión válida.');
        }

        await supabase.auth.setSession(refreshToken);
      }

      if (!mounted) return;
      final recordarUsuario = _rememberMe;
      final onLoginSuccess = widget.onLoginSuccess;
      if (onLoginSuccess != null) {
        onLoginSuccess();
      } else {
        context.go('/inicio');
      }
      // Persisting the optional remembered username must not hold up web
      // navigation after Supabase has already authenticated the user.
      unawaited(_guardarUsuarioRecordado(inputText, recordarUsuario));
    } on AuthException catch (error) {
      if (!mounted) return;
      _mostrarMensaje(_mensajeErrorAutenticacion(error), esError: true);
    } catch (_) {
      if (!mounted) return;
      _mostrarMensaje(
        'No se pudo iniciar sesión. Verifica tus datos e inténtalo nuevamente.',
        esError: true,
      );
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _guardarUsuarioRecordado(String usuario, bool recordar) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (recordar) {
        await prefs.setString('usuario_guardado', usuario);
      } else {
        await prefs.remove('usuario_guardado');
      }
    } catch (_) {
      // Remembering the username is optional and must not block sign-in.
    }
  }

  String _mensajeErrorAutenticacion(AuthException error) {
    final message = error.message.toLowerCase();

    if (message.contains('invalid login credentials')) {
      return 'El usuario, correo o contraseña no son correctos.';
    }

    if (message.contains('email not confirmed')) {
      return 'Debes confirmar tu correo electrónico antes de ingresar.';
    }

    if (message.contains('too many requests')) {
      return 'Has realizado demasiados intentos. Espera un momento.';
    }

    return 'No se pudo iniciar sesión. Verifica tus datos e inténtalo otra vez.';
  }

  Future<void> _recuperarContrasena() async {
    FocusScope.of(context).unfocus();

    final inputText = _userCtrl.text.trim().toLowerCase();

    if (inputText.isEmpty || !inputText.contains('@')) {
      _mostrarMensaje(
        'Escribe tu correo electrónico para enviarte el enlace de recuperación.',
        esError: true,
      );
      return;
    }

    setState(() => _isSendingRecovery = true);

    try {
      await Supabase.instance.client.auth.resetPasswordForEmail(
        inputText,
        redirectTo: kIsWeb ? null : 'io.supabase.coral://login-callback',
      );

      if (!mounted) return;

      _mostrarMensaje(
        'Si el correo está registrado, recibirás instrucciones para recuperar tu contraseña.',
        esError: false,
      );
    } on AuthException {
      if (!mounted) return;

      _mostrarMensaje(
        'No se pudo enviar el correo de recuperación. Inténtalo más tarde.',
        esError: true,
      );
    } catch (_) {
      if (!mounted) return;

      _mostrarMensaje(
        'Ocurrió un problema al solicitar la recuperación.',
        esError: true,
      );
    } finally {
      if (mounted) {
        setState(() => _isSendingRecovery = false);
      }
    }
  }

  void _mostrarMensaje(String mensaje, {required bool esError}) {
    if (!mounted) return;

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(mensaje),
          behavior: SnackBarBehavior.floating,
          backgroundColor: esError
              ? const Color(0xFFB93845)
              : const Color(0xFF23865B),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          margin: const EdgeInsets.all(16),
        ),
      );
  }

  @override
  void dispose() {
    _userCtrl.dispose();
    _passwordCtrl.dispose();
    super.dispose();
  }

  InputDecoration _decoracionCampo({
    required String label,
    required String hint,
    required IconData icon,
    Widget? suffixIcon,
  }) {
    return InputDecoration(
      labelText: label,
      hintText: hint,
      prefixIcon: Icon(icon, color: _muted, size: 21),
      suffixIcon: suffixIcon,
      filled: true,
      fillColor: _background,
      labelStyle: const TextStyle(color: _muted, fontSize: 14),
      hintStyle: const TextStyle(color: Color(0xFFA8B0C0), fontSize: 14),
      contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 19),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(15),
        borderSide: BorderSide.none,
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(15),
        borderSide: const BorderSide(color: Color(0xFFE9ECF4)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(15),
        borderSide: const BorderSide(color: _primary, width: 1.5),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(15),
        borderSide: const BorderSide(color: Color(0xFFB93845)),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(15),
        borderSide: const BorderSide(color: Color(0xFFB93845), width: 1.5),
      ),
    );
  }

  Widget _construirMarca() {
    return Column(
      children: [
        Container(
          width: 76,
          height: 76,
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xFF4269E8), Color(0xFF2446B9)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(24),
            boxShadow: [
              BoxShadow(
                color: _primary.withValues(alpha: 0.25),
                blurRadius: 24,
                offset: const Offset(0, 10),
              ),
            ],
          ),
          child: const Icon(
            Icons.church_rounded,
            color: Colors.white,
            size: 39,
          ),
        ),
        const SizedBox(height: 17),
        const Text(
          'CORAL',
          style: TextStyle(
            color: _dark,
            fontSize: 27,
            fontWeight: FontWeight.w900,
            letterSpacing: 5,
          ),
        ),
        const SizedBox(height: 5),
        const Text(
          'Conectando comunidades',
          style: TextStyle(color: _muted, fontSize: 13, letterSpacing: 0.3),
        ),
      ],
    );
  }

  Widget _construirFormulario() {
    return Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Bienvenido de nuevo',
            style: TextStyle(
              color: _dark,
              fontSize: 25,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.6,
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'Ingresa tus datos para continuar.',
            style: TextStyle(color: _muted, fontSize: 14),
          ),
          const SizedBox(height: 29),

          TextFormField(
            controller: _userCtrl,
            keyboardType: TextInputType.emailAddress,
            textInputAction: TextInputAction.next,
            autocorrect: false,
            enableSuggestions: false,
            decoration: _decoracionCampo(
              label: 'Usuario o correo electrónico',
              hint: 'Escribe tu usuario o correo',
              icon: Icons.person_outline_rounded,
            ),
            validator: (value) {
              if (value == null || value.trim().isEmpty) {
                return 'Ingresa tu usuario o correo.';
              }
              return null;
            },
          ),
          const SizedBox(height: 17),

          TextFormField(
            controller: _passwordCtrl,
            obscureText: _obscurePassword,
            textInputAction: TextInputAction.done,
            onFieldSubmitted: (_) => _isLoading ? null : _iniciarSesion(),
            decoration: _decoracionCampo(
              label: 'Contraseña',
              hint: 'Ingresa tu contraseña',
              icon: Icons.lock_outline_rounded,
              suffixIcon: IconButton(
                tooltip: _obscurePassword
                    ? 'Mostrar contraseña'
                    : 'Ocultar contraseña',
                onPressed: () {
                  setState(() {
                    _obscurePassword = !_obscurePassword;
                  });
                },
                icon: Icon(
                  _obscurePassword
                      ? Icons.visibility_off_outlined
                      : Icons.visibility_outlined,
                  color: _muted,
                  size: 21,
                ),
              ),
            ),
            validator: (value) {
              if (value == null || value.isEmpty) {
                return 'Ingresa tu contraseña.';
              }
              return null;
            },
          ),

          const SizedBox(height: 13),

          Row(
            children: [
              SizedBox(
                width: 24,
                height: 24,
                child: Checkbox(
                  value: _rememberMe,
                  onChanged: _isLoading
                      ? null
                      : (value) {
                          setState(() {
                            _rememberMe = value ?? false;
                          });
                        },
                  activeColor: _primary,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(5),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              const Text(
                'Recordarme',
                style: TextStyle(color: _muted, fontSize: 13),
              ),
              const Spacer(),
              TextButton(
                onPressed: _isSendingRecovery ? null : _recuperarContrasena,
                style: TextButton.styleFrom(
                  foregroundColor: _primary,
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                ),
                child: _isSendingRecovery
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Text(
                        '¿Olvidaste tu contraseña?',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
              ),
            ],
          ),

          const SizedBox(height: 25),

          SizedBox(
            height: 56,
            child: ElevatedButton(
              onPressed: _isLoading ? null : _iniciarSesion,
              style: ElevatedButton.styleFrom(
                backgroundColor: _primary,
                foregroundColor: Colors.white,
                disabledBackgroundColor: _primary.withValues(alpha: 0.6),
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
              child: _isLoading
                  ? const SizedBox(
                      width: 23,
                      height: 23,
                      child: CircularProgressIndicator(
                        color: Colors.white,
                        strokeWidth: 2.3,
                      ),
                    )
                  : const Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          'Iniciar sesión',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        SizedBox(width: 10),
                        Icon(Icons.arrow_forward_rounded, size: 19),
                      ],
                    ),
            ),
          ),

          const SizedBox(height: 24),

          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Flexible(
                child: Text(
                  '¿Todavía no tienes una cuenta?',
                  style: TextStyle(color: _muted, fontSize: 13),
                ),
              ),
              TextButton(
                onPressed: _isLoading ? null : () => context.go('/register'),
                child: const Text(
                  'Regístrate',
                  style: TextStyle(
                    color: _primary,
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _background,
      body: Stack(
        children: [
          Positioned(
            top: -115,
            right: -95,
            child: Container(
              width: 290,
              height: 290,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: _primary.withValues(alpha: 0.07),
              ),
            ),
          ),
          Positioned(
            bottom: -140,
            left: -110,
            child: Container(
              width: 320,
              height: 320,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: const Color(0xFF8B9BEA).withValues(alpha: 0.09),
              ),
            ),
          ),
          SafeArea(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final isWide = constraints.maxWidth >= 850;

                return Center(
                  child: SingleChildScrollView(
                    padding: EdgeInsets.symmetric(
                      horizontal: isWide ? 32 : 22,
                      vertical: 28,
                    ),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 1050),
                      child: isWide
                          ? _construirDisenoAmplio()
                          : _construirDisenoMovil(),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _construirDisenoMovil() {
    return Column(
      children: [
        _construirMarca(),
        const SizedBox(height: 30),
        _construirTarjetaFormulario(),
        const SizedBox(height: 22),
        const Text(
          '© Coral · Todos los derechos reservados',
          textAlign: TextAlign.center,
          style: TextStyle(color: Color(0xFFA0A8B8), fontSize: 11),
        ),
      ],
    );
  }

  Widget _construirDisenoAmplio() {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 35),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _construirMarca(),
                const SizedBox(height: 55),
                const Text(
                  'Una comunidad,\nmuchas posibilidades.',
                  style: TextStyle(
                    color: _dark,
                    fontSize: 38,
                    height: 1.15,
                    fontWeight: FontWeight.w900,
                    letterSpacing: -1.2,
                  ),
                ),
                const SizedBox(height: 17),
                const Text(
                  'Administra, acompaña y fortalece tu iglesia '
                  'desde un solo lugar.',
                  style: TextStyle(color: _muted, fontSize: 16, height: 1.6),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(width: 30),
        Expanded(child: _construirTarjetaFormulario()),
      ],
    );
  }

  Widget _construirTarjetaFormulario() {
    return Container(
      width: double.infinity,
      constraints: const BoxConstraints(maxWidth: 470),
      padding: const EdgeInsets.all(30),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(27),
        border: Border.all(color: const Color(0xFFEAEDF5)),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF24345C).withValues(alpha: 0.07),
            blurRadius: 35,
            offset: const Offset(0, 17),
          ),
        ],
      ),
      child: _construirFormulario(),
    );
  }
}
