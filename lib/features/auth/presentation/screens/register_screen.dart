import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _formKey = GlobalKey<FormState>();

  final _nombresCtrl = TextEditingController();
  final _apPaternoCtrl = TextEditingController();
  final _apMaternoCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _userCtrl = TextEditingController();
  final _passCtrl = TextEditingController();

  bool _isLoading = false;
  bool _obscurePassword = true;
  bool _aceptaCondiciones = false;

  static const Color _primary = Color(0xFF3157D5);
  static const Color _dark = Color(0xFF17213D);
  static const Color _muted = Color(0xFF7D879D);
  static const Color _background = Color(0xFFF4F6FC);

  // ============================================================
  // REGISTRO DE USUARIO
  // ============================================================

  Future<void> _registrarUsuario() async {
    FocusScope.of(context).unfocus();

    if (!_formKey.currentState!.validate()) return;

    if (!_aceptaCondiciones) {
      _mostrarMensaje(
        'Debes aceptar las condiciones para continuar.',
        esError: true,
      );
      return;
    }

    final nombres = _nombresCtrl.text.trim();
    final apPaterno = _apPaternoCtrl.text.trim();
    final apMaterno = _apMaternoCtrl.text.trim();

    final nombreCompleto = '$nombres $apPaterno $apMaterno'.trim();

    final correo = _emailCtrl.text.trim().toLowerCase();
    final usuario = _userCtrl.text.trim().toLowerCase();
    final password = _passCtrl.text;

    setState(() {
      _isLoading = true;
    });

    try {
      final supabase = Supabase.instance.client;

      // Supabase Auth crea la cuenta y el trigger crea su registro base.
      // Los datos completos del miembro se capturan después de iniciar sesión
      // en PerfilMiembroScreen y se guardan en perfiles_miembros.

      final response = await supabase.auth.signUp(
        email: correo,
        password: password,
        emailRedirectTo: 'io.supabase.coral://login-callback',
        data: {
          'nombre': nombreCompleto,
          'usuario': usuario,
        },
      );

      if (response.user == null) {
        throw const AuthException(
          'No se pudo crear la cuenta. Inténtalo nuevamente.',
        );
      }

      if (!mounted) return;

      // Cuando Supabase exige confirmación por correo,
      // normalmente devuelve el usuario sin una sesión activa.
      if (response.session == null) {
        _mostrarMensaje(
          'Tu cuenta fue creada. Revisa tu correo electrónico '
          'y confirma tu dirección para iniciar sesión.',
          esError: false,
        );

        context.go('/login');
        return;
      }

      // Si la confirmación no es obligatoria y Supabase
      // devuelve una sesión, el usuario puede continuar.
      _mostrarMensaje('Tu cuenta fue creada correctamente.', esError: false);

      context.go('/perfil-miembro');
    } on AuthException catch (error) {
      if (!mounted) return;

      final mensaje = _traducirErrorAuth(error.message);

      _mostrarMensaje(mensaje, esError: true);
    } on PostgrestException catch (error) {
      if (!mounted) return;

      _mostrarMensaje(
        'No se pudo completar el registro: ${error.message}',
        esError: true,
      );
    } catch (error) {
      if (!mounted) return;

      _mostrarMensaje(
        'Ocurrió un problema durante el registro: $error',
        esError: true,
      );
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  String _traducirErrorAuth(String mensaje) {
    final error = mensaje.toLowerCase();

    if (error.contains('already registered') ||
        error.contains('already been registered') ||
        error.contains('user already exists')) {
      return 'Este correo electrónico ya se encuentra registrado.';
    }

    if (error.contains('invalid email')) {
      return 'El correo electrónico no es válido.';
    }

    if (error.contains('password should be at least')) {
      return 'La contraseña no cumple con los requisitos mínimos.';
    }

    if (error.contains('email rate limit')) {
      return 'Se han enviado demasiadas solicitudes. '
          'Inténtalo nuevamente más tarde.';
    }

    return mensaje;
  }

  // ============================================================
  // MENSAJES
  // ============================================================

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

  // ============================================================
  // VALIDACIONES
  // ============================================================

  String? _validarNombre(String? value) {
    if (value == null || value.trim().isEmpty) {
      return 'Este campo es obligatorio.';
    }

    if (value.trim().length < 2) {
      return 'Escribe al menos 2 caracteres.';
    }

    return null;
  }

  String? _validarCorreo(String? value) {
    if (value == null || value.trim().isEmpty) {
      return 'El correo electrónico es obligatorio.';
    }

    final correo = value.trim();

    final expresion = RegExp(
      r'^[A-Za-z0-9.!#$%&*+/=?^_`{|}~-]+@[A-Za-z0-9-]+(\.[A-Za-z0-9-]+)+$',
    );

    if (!expresion.hasMatch(correo)) {
      return 'Ingresa un correo electrónico válido.';
    }

    return null;
  }

  String? _validarUsuario(String? value) {
    if (value == null || value.trim().isEmpty) {
      return 'El usuario es obligatorio.';
    }

    final usuario = value.trim().toLowerCase();

    if (!RegExp(r'^[a-z0-9_]{3,20}$').hasMatch(usuario)) {
      return 'Usa 3 a 20 caracteres: letras, números o guion bajo.';
    }

    return null;
  }

  String? _validarContrasena(String? value) {
    if (value == null || value.isEmpty) {
      return 'La contraseña es obligatoria.';
    }

    if (value.length < 6) {
      return 'Usa al menos 6 caracteres.';
    }

    return null;
  }

  // ============================================================
  // DECORACIÓN DE CAMPOS
  // ============================================================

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
      contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 18),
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

  Widget _campoTexto({
    required String label,
    required String hint,
    required IconData icon,
    required TextEditingController controller,
    String? Function(String?)? validator,
    TextInputType keyboardType = TextInputType.text,
    TextCapitalization capitalization = TextCapitalization.none,
    TextInputAction action = TextInputAction.next,
    bool obscureText = false,
    Widget? suffixIcon,
  }) {
    return TextFormField(
      controller: controller,
      validator: validator,
      keyboardType: keyboardType,
      textCapitalization: capitalization,
      textInputAction: action,
      obscureText: obscureText,
      autocorrect: false,
      enableSuggestions: !obscureText,
      decoration: _decoracionCampo(
        label: label,
        hint: hint,
        icon: icon,
        suffixIcon: suffixIcon,
      ),
    );
  }

  // ============================================================
  // MARCA CORAL
  // ============================================================

  Widget _construirMarca() {
    return Column(
      children: [
        Container(
          width: 70,
          height: 70,
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xFF4269E8), Color(0xFF2446B9)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(22),
            boxShadow: [
              BoxShadow(
                color: _primary.withValues(alpha: 0.22),
                blurRadius: 22,
                offset: const Offset(0, 9),
              ),
            ],
          ),
          child: const Icon(
            Icons.church_rounded,
            color: Colors.white,
            size: 36,
          ),
        ),
        const SizedBox(height: 13),
        const Text(
          'CORAL',
          style: TextStyle(
            color: _dark,
            fontSize: 25,
            fontWeight: FontWeight.w900,
            letterSpacing: 5,
          ),
        ),
        const SizedBox(height: 5),
        const Text(
          'Conectando comunidades',
          style: TextStyle(color: _muted, fontSize: 13),
        ),
      ],
    );
  }

  // ============================================================
  // FORMULARIO
  // ============================================================

  Widget _construirFormulario() {
    return Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Crea tu cuenta',
            style: TextStyle(
              color: _dark,
              fontSize: 27,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.7,
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'Completa tus datos para formar parte de Coral.',
            style: TextStyle(color: _muted, fontSize: 14, height: 1.5),
          ),
          const SizedBox(height: 27),

          const _SeccionFormulario(titulo: 'Información personal'),
          const SizedBox(height: 15),

          _campoTexto(
            label: 'Nombres',
            hint: 'Ej. Juan Carlos',
            icon: Icons.person_outline_rounded,
            controller: _nombresCtrl,
            validator: _validarNombre,
            capitalization: TextCapitalization.words,
          ),
          const SizedBox(height: 15),

          LayoutBuilder(
            builder: (context, constraints) {
              if (constraints.maxWidth < 390) {
                return Column(
                  children: [
                    _campoTexto(
                      label: 'Apellido paterno',
                      hint: 'Ej. Pérez',
                      icon: Icons.badge_outlined,
                      controller: _apPaternoCtrl,
                      validator: _validarNombre,
                      capitalization: TextCapitalization.words,
                    ),
                    const SizedBox(height: 15),
                    _campoTexto(
                      label: 'Apellido materno',
                      hint: 'Ej. López',
                      icon: Icons.badge_outlined,
                      controller: _apMaternoCtrl,
                      capitalization: TextCapitalization.words,
                    ),
                  ],
                );
              }

              return Row(
                children: [
                  Expanded(
                    child: _campoTexto(
                      label: 'Apellido paterno',
                      hint: 'Ej. Pérez',
                      icon: Icons.badge_outlined,
                      controller: _apPaternoCtrl,
                      validator: _validarNombre,
                      capitalization: TextCapitalization.words,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _campoTexto(
                      label: 'Apellido materno',
                      hint: 'Ej. López',
                      icon: Icons.badge_outlined,
                      controller: _apMaternoCtrl,
                      capitalization: TextCapitalization.words,
                    ),
                  ),
                ],
              );
            },
          ),

          const SizedBox(height: 15),

          Container(
            padding: const EdgeInsets.all(15),
            decoration: BoxDecoration(
              color: const Color(0xFFEFF4FF),
              borderRadius: BorderRadius.circular(14),
            ),
            child: const Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.person_pin_outlined, color: _primary),
                SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Después de crear la cuenta completarás tu perfil de miembro: fecha de nacimiento, contacto de emergencia, información de la iglesia y más.',
                    style: TextStyle(color: _dark, height: 1.4, fontSize: 13),
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 28),

          const _SeccionFormulario(titulo: 'Datos de acceso'),
          const SizedBox(height: 15),

          // CORREO ELECTRÓNICO PERSONAL
          _campoTexto(
            label: 'Correo electrónico',
            hint: 'Ej. tunombre@gmail.com',
            icon: Icons.email_outlined,
            controller: _emailCtrl,
            validator: _validarCorreo,
            keyboardType: TextInputType.emailAddress,
          ),
          const SizedBox(height: 15),

          _campoTexto(
            label: 'Nombre de usuario',
            hint: 'Ej. juanperez123',
            icon: Icons.alternate_email_rounded,
            controller: _userCtrl,
            validator: _validarUsuario,
          ),
          const SizedBox(height: 8),

          const Padding(
            padding: EdgeInsets.only(left: 4),
            child: Text(
              'De 3 a 20 caracteres. Sin espacios ni símbolos especiales.',
              style: TextStyle(color: _muted, fontSize: 11),
            ),
          ),

          const SizedBox(height: 16),

          _campoTexto(
            label: 'Contraseña',
            hint: 'Crea una contraseña segura',
            icon: Icons.lock_outline_rounded,
            controller: _passCtrl,
            validator: _validarContrasena,
            obscureText: _obscurePassword,
            action: TextInputAction.done,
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
              ),
            ),
          ),

          const SizedBox(height: 20),

          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Checkbox(
                value: _aceptaCondiciones,
                activeColor: _primary,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(5),
                ),
                onChanged: _isLoading
                    ? null
                    : (value) {
                        setState(() {
                          _aceptaCondiciones = value ?? false;
                        });
                      },
              ),
              const Expanded(
                child: Padding(
                  padding: EdgeInsets.only(top: 12),
                  child: Text(
                    'Confirmo que los datos proporcionados son correctos '
                    'y autorizo su uso para crear mi cuenta en Coral.',
                    style: TextStyle(color: _muted, fontSize: 12, height: 1.45),
                  ),
                ),
              ),
            ],
          ),

          const SizedBox(height: 20),

          SizedBox(
            height: 56,
            child: ElevatedButton(
              onPressed: _isLoading ? null : _registrarUsuario,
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
                          'Crear mi cuenta',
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

          const SizedBox(height: 20),

          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Flexible(
                child: Text(
                  '¿Ya tienes una cuenta?',
                  style: TextStyle(color: _muted, fontSize: 13),
                ),
              ),
              TextButton(
                onPressed: _isLoading ? null : () => context.go('/login'),
                child: const Text(
                  'Inicia sesión',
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

  // ============================================================
  // TARJETA DEL FORMULARIO
  // ============================================================

  Widget _construirTarjeta() {
    return Container(
      width: double.infinity,
      constraints: const BoxConstraints(maxWidth: 560),
      padding: const EdgeInsets.all(28),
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

  // ============================================================
  // INTERFAZ PRINCIPAL
  // ============================================================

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
            child: Column(
              children: [
                Align(
                  alignment: Alignment.centerLeft,
                  child: Padding(
                    padding: const EdgeInsets.only(left: 12, top: 5),
                    child: IconButton(
                      tooltip: 'Volver al inicio de sesión',
                      onPressed: _isLoading ? null : () => context.go('/login'),
                      icon: const Icon(Icons.arrow_back_rounded, color: _dark),
                    ),
                  ),
                ),

                Expanded(
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final isWide = constraints.maxWidth >= 900;

                      return Center(
                        child: SingleChildScrollView(
                          padding: EdgeInsets.symmetric(
                            horizontal: isWide ? 32 : 22,
                            vertical: 20,
                          ),
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 1120),
                            child: isWide
                                ? Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.center,
                                    children: [
                                      Expanded(
                                        child: Padding(
                                          padding: const EdgeInsets.all(30),
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              _construirMarca(),
                                              const SizedBox(height: 55),
                                              const Text(
                                                'Tu comunidad comienza aquí.',
                                                style: TextStyle(
                                                  color: _dark,
                                                  fontSize: 38,
                                                  height: 1.15,
                                                  fontWeight: FontWeight.w900,
                                                  letterSpacing: -1.2,
                                                ),
                                              ),
                                              const SizedBox(height: 18),
                                              const Text(
                                                'Crea tu perfil y prepárate '
                                                'para conectar con tu '
                                                'comunidad.',
                                                style: TextStyle(
                                                  color: _muted,
                                                  fontSize: 16,
                                                  height: 1.6,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 30),
                                      Expanded(child: _construirTarjeta()),
                                    ],
                                  )
                                : Column(
                                    children: [
                                      _construirMarca(),
                                      const SizedBox(height: 28),
                                      _construirTarjeta(),
                                      const SizedBox(height: 20),
                                      const Text(
                                        '© Coral · Todos los derechos reservados',
                                        textAlign: TextAlign.center,
                                        style: TextStyle(
                                          color: Color(0xFFA0A8B8),
                                          fontSize: 11,
                                        ),
                                      ),
                                    ],
                                  ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // LIBERAR CONTROLADORES
  // ============================================================

  @override
  void dispose() {
    _nombresCtrl.dispose();
    _apPaternoCtrl.dispose();
    _apMaternoCtrl.dispose();
    _emailCtrl.dispose();
    _userCtrl.dispose();
    _passCtrl.dispose();

    super.dispose();
  }
}

// ============================================================
// TÍTULOS DE SECCIÓN
// ============================================================

class _SeccionFormulario extends StatelessWidget {
  const _SeccionFormulario({required this.titulo});

  final String titulo;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 4,
          height: 20,
          decoration: BoxDecoration(
            color: const Color(0xFF3157D5),
            borderRadius: BorderRadius.circular(4),
          ),
        ),
        const SizedBox(width: 10),
        Text(
          titulo,
          style: const TextStyle(
            color: Color(0xFF17213D),
            fontSize: 15,
            fontWeight: FontWeight.w800,
          ),
        ),
      ],
    );
  }
}
