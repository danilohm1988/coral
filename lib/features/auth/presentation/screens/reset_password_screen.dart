import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class ResetPasswordScreen extends StatefulWidget {
  const ResetPasswordScreen({super.key});

  @override
  State<ResetPasswordScreen> createState() => _ResetPasswordScreenState();
}

class _ResetPasswordScreenState extends State<ResetPasswordScreen> {
  final _formKey = GlobalKey<FormState>();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();

  final _supabase = Supabase.instance.client;

  bool _obscurePassword = true;
  bool _obscureConfirmPassword = true;
  bool _loading = false;
  bool _initializing = true;
  String? _sessionError;

  @override
  void initState() {
    super.initState();
    _prepareRecoverySession();
  }

  Future<void> _prepareRecoverySession() async {
    try {
      // En web, procesamos el código desde la URL.
      // En Android, main.dart ya procesa el enlace mediante app_links.
      if (kIsWeb) {
        final uri = Uri.base;
        final code = uri.queryParameters['code'];

        if (code != null && code.isNotEmpty) {
          debugPrint('Código de recuperación web detectado.');

          await _supabase.auth.getSessionFromUrl(uri);

          debugPrint('Código de recuperación web procesado.');
        }
      }

      // En Android comprobamos la sesión establecida por main.dart.
      if (_supabase.auth.currentSession == null) {
        throw Exception(
          'No se pudo establecer la sesión de recuperación. '
          'Solicita un nuevo enlace e inténtalo otra vez.',
        );
      }

      if (!mounted) return;

      setState(() {
        _initializing = false;
        _sessionError = null;
      });
    } on AuthException catch (error) {
      if (!mounted) return;

      setState(() {
        _initializing = false;
        _sessionError = error.message;
      });
    } catch (error) {
      if (!mounted) return;

      setState(() {
        _initializing = false;
        _sessionError = error.toString();
      });
    }
  }

  @override
  void dispose() {
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  Future<void> _updatePassword() async {
    if (_supabase.auth.currentSession == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No existe una sesión de recuperación activa.'),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    if (!_formKey.currentState!.validate()) return;

    setState(() => _loading = true);

    try {
      await _supabase.auth.updateUser(
        UserAttributes(password: _passwordController.text),
      );

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Tu contraseña se actualizó correctamente.'),
          backgroundColor: Colors.green,
        ),
      );

      context.go('/login');
    } on AuthException catch (error) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.message), backgroundColor: Colors.red),
      );
    } catch (error) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Ocurrió un error al actualizar la contraseña.'),
          backgroundColor: Colors.red,
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Nueva contraseña'), centerTitle: true),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: _buildContent(),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildContent() {
    if (_initializing) {
      return const Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          CircularProgressIndicator(),
          SizedBox(height: 20),
          Text(
            'Verificando el enlace de recuperación...',
            textAlign: TextAlign.center,
          ),
        ],
      );
    }

    if (_sessionError != null) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.error_outline, color: Colors.red, size: 64),
          const SizedBox(height: 20),
          const Text(
            'No se pudo verificar la recuperación',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 21, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 12),
          Text(_sessionError!, textAlign: TextAlign.center),
          const SizedBox(height: 24),
          ElevatedButton(
            onPressed: () {
              context.go('/login');
            },
            child: const Text('Volver al inicio de sesión'),
          ),
        ],
      );
    }

    return Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Icon(Icons.lock_reset, size: 72),
          const SizedBox(height: 20),
          const Text(
            'Crea una nueva contraseña',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 23, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 10),
          const Text(
            'Escribe tu nueva contraseña y confírmala para '
            'recuperar el acceso a tu cuenta.',
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 30),
          TextFormField(
            controller: _passwordController,
            obscureText: _obscurePassword,
            enabled: !_loading,
            decoration: InputDecoration(
              labelText: 'Nueva contraseña',
              border: const OutlineInputBorder(),
              prefixIcon: const Icon(Icons.lock_outline),
              suffixIcon: IconButton(
                icon: Icon(
                  _obscurePassword ? Icons.visibility : Icons.visibility_off,
                ),
                onPressed: () {
                  setState(() {
                    _obscurePassword = !_obscurePassword;
                  });
                },
              ),
            ),
            validator: (value) {
              if (value == null || value.isEmpty) {
                return 'Ingresa una contraseña';
              }

              if (value.length < 8) {
                return 'Debe tener al menos 8 caracteres';
              }

              return null;
            },
          ),
          const SizedBox(height: 18),
          TextFormField(
            controller: _confirmPasswordController,
            obscureText: _obscureConfirmPassword,
            enabled: !_loading,
            decoration: InputDecoration(
              labelText: 'Confirmar contraseña',
              border: const OutlineInputBorder(),
              prefixIcon: const Icon(Icons.lock_outline),
              suffixIcon: IconButton(
                icon: Icon(
                  _obscureConfirmPassword
                      ? Icons.visibility
                      : Icons.visibility_off,
                ),
                onPressed: () {
                  setState(() {
                    _obscureConfirmPassword = !_obscureConfirmPassword;
                  });
                },
              ),
            ),
            validator: (value) {
              if (value == null || value.isEmpty) {
                return 'Confirma tu contraseña';
              }

              if (value != _passwordController.text) {
                return 'Las contraseñas no coinciden';
              }

              return null;
            },
          ),
          const SizedBox(height: 26),
          ElevatedButton(
            onPressed: _loading ? null : _updatePassword,
            style: ElevatedButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 16),
            ),
            child: _loading
                ? const SizedBox(
                    height: 22,
                    width: 22,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Text('Guardar nueva contraseña'),
          ),
        ],
      ),
    );
  }
}
