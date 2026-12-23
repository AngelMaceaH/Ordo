import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ordo/app/theme.dart';
import 'package:ordo/app/ui/app_footer.dart';
import 'package:ordo/app/ui/glass.dart';
import 'package:ordo/app/ui/motion.dart';
import 'package:ordo/app/ui/ordo_logo.dart';
import 'package:ordo/features/auth/domain/auth_repository.dart';
import 'package:ordo/features/auth/domain/credentials_validator.dart';
import 'package:ordo/features/auth/presentation/session_providers.dart';
import 'package:ordo/features/lock/presentation/lock_providers.dart';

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
    final lock = ref.read(appLockProvider.notifier);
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
        if (outcome == SignUpOutcome.signedIn) lock.passwordAccepted();
      } else {
        await repo.signIn(email: _email.text, password: _password.text);
        lock.passwordAccepted();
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
    final wide = MediaQuery.sizeOf(context).width >= 900;
    final form = FadeSlideIn(
      delay: const Duration(milliseconds: 250),
      child: GlassCard(
        padding: const EdgeInsets.all(28),
        child: Form(
          key: _formKey,
          child: AutofillGroup(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 300),
                  child: Text(
                    _isSignUp ? 'Crea tu cuenta' : 'Bienvenido de vuelta',
                    key: ValueKey(_isSignUp),
                    style: theme.textTheme.headlineMedium,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  _isSignUp
                      ? 'Empieza a subir de nivel hoy.'
                      : 'Entra para seguir con tu racha.',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: OrdoColors.textMuted,
                  ),
                ),
                const SizedBox(height: 28),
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
    );

    final hero = Column(
      crossAxisAlignment: wide
          ? CrossAxisAlignment.start
          : CrossAxisAlignment.center,
      mainAxisSize: MainAxisSize.min,
      children: [
        const OrdoLockup(size: 52, animate: true),
        const SizedBox(height: 28),
        FadeSlideIn(
          delay: const Duration(milliseconds: 120),
          child: Text(
            'Ordena tu vida.\nSube de nivel.',
            textAlign: wide ? TextAlign.start : TextAlign.center,
            style: wide
                ? theme.textTheme.displayMedium
                : theme.textTheme.headlineLarge,
          ),
        ),
        if (wide) ...[
          const SizedBox(height: 28),
          for (final (i, (icon, text)) in const [
            (
              Icons.forward_to_inbox_outlined,
              'Tus gastos llegan solos desde el correo del banco',
            ),
            (
              Icons.account_balance_outlined,
              'Todas tus cuentas, ordenadas por banco',
            ),
            (
              Icons.local_fire_department_outlined,
              'Gana XP y mantén tu racha cada día',
            ),
          ].indexed)
            FadeSlideIn(
              delay: Duration(milliseconds: 300 + 120 * i),
              child: Padding(
                padding: const EdgeInsets.only(bottom: 14),
                child: Row(
                  children: [
                    IconTile(icon, color: OrdoColors.mint),
                    const SizedBox(width: 14),
                    Flexible(
                      child: Text(text, style: theme.textTheme.bodyLarge),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ],
    );

    return Scaffold(
      bottomNavigationBar: const AppFooter(),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: wide ? 1040 : 440),
              child: wide
                  ? Row(
                      children: [
                        Expanded(child: hero),
                        const SizedBox(width: 56),
                        SizedBox(width: 420, child: form),
                      ],
                    )
                  : Column(
                      children: [hero, const SizedBox(height: 32), form],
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
