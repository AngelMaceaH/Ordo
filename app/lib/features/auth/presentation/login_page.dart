import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ordo/features/auth/domain/auth_repository.dart';
import 'package:ordo/features/auth/domain/credentials_validator.dart';
import 'package:ordo/features/auth/presentation/session_providers.dart';

class LoginPage extends ConsumerStatefulWidget {
  const LoginPage({super.key});

  @override
  ConsumerState<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends ConsumerState<LoginPage> {
  final _formKey = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _isSignUp = false;
  bool _busy = false;
  String? _error;
  String? _info;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy || !(_formKey.currentState?.validate() ?? false)) return;
    setState(() {
      _busy = true;
      _error = null;
      _info = null;
    });
    final repo = ref.read(authRepositoryProvider);
    try {
      if (_isSignUp) {
        final outcome = await repo.signUp(
          email: _email.text,
          password: _password.text,
        );
        if (outcome == SignUpOutcome.confirmationRequired && mounted) {
          setState(() {
            _info = 'Te enviamos un correo para confirmar tu cuenta.';
            _isSignUp = false;
          });
        }
      } else {
        await repo.signIn(email: _email.text, password: _password.text);
      }
      // On success the router redirects automatically.
    } on AuthFailure catch (e) {
      if (mounted) setState(() => _error = authFailureMessage(e.reason));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 400),
            child: Form(
              key: _formKey,
              child: AutofillGroup(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Ordo',
                      style: theme.textTheme.displaySmall,
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      _isSignUp
                          ? 'Crea tu cuenta y empieza a subir de nivel'
                          : 'Bienvenido de vuelta',
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 32),
                    TextFormField(
                      key: const Key('login.email'),
                      controller: _email,
                      decoration: const InputDecoration(labelText: 'Correo'),
                      keyboardType: TextInputType.emailAddress,
                      autofillHints: const [AutofillHints.email],
                      textInputAction: TextInputAction.next,
                      validator: CredentialsValidator.email,
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      key: const Key('login.password'),
                      controller: _password,
                      decoration: const InputDecoration(
                        labelText: 'Contraseña',
                      ),
                      obscureText: true,
                      autofillHints: [
                        if (_isSignUp)
                          AutofillHints.newPassword
                        else
                          AutofillHints.password,
                      ],
                      onFieldSubmitted: (_) => _submit(),
                      validator: CredentialsValidator.password,
                    ),
                    if (_error != null) ...[
                      const SizedBox(height: 12),
                      Text(
                        _error!,
                        style: TextStyle(color: theme.colorScheme.error),
                      ),
                    ],
                    if (_info != null) ...[
                      const SizedBox(height: 12),
                      Text(_info!),
                    ],
                    const SizedBox(height: 24),
                    FilledButton(
                      key: const Key('login.submit'),
                      onPressed: _busy ? null : _submit,
                      child: _busy
                          ? const SizedBox.square(
                              dimension: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : Text(_isSignUp ? 'Crear cuenta' : 'Entrar'),
                    ),
                    TextButton(
                      onPressed: _busy
                          ? null
                          : () => setState(() {
                              _isSignUp = !_isSignUp;
                              _error = null;
                            }),
                      child: Text(
                        _isSignUp
                            ? '¿Ya tienes cuenta? Entra'
                            : '¿Nuevo en Ordo? Crea una cuenta',
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

String authFailureMessage(AuthFailureReason reason) => switch (reason) {
  AuthFailureReason.invalidCredentials => 'Correo o contraseña incorrectos.',
  AuthFailureReason.emailInUse => 'Ya existe una cuenta con ese correo.',
  AuthFailureReason.weakPassword => 'Esa contraseña es muy débil.',
  AuthFailureReason.emailNotConfirmed => 'Confirma tu correo antes de entrar.',
  AuthFailureReason.rateLimited =>
    'Demasiados intentos. Espera un momento e intenta de nuevo.',
  AuthFailureReason.network => 'Sin conexión. Revisa tu internet.',
  AuthFailureReason.unknown => 'Algo salió mal. Intenta de nuevo.',
};
