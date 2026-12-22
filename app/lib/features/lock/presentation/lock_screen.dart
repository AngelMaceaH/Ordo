import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ordo/app/theme.dart';
import 'package:ordo/app/ui/ordo_logo.dart';
import 'package:ordo/features/auth/domain/auth_repository.dart';
import 'package:ordo/features/auth/presentation/session_providers.dart';
import 'package:ordo/features/lock/domain/device_auth.dart';
import 'package:ordo/features/lock/presentation/lock_providers.dart';

/// Covers the app. Only the logo unless [locked]. It lives outside the
/// navigator, so it opens no dialogs.
class LockScreen extends ConsumerStatefulWidget {
  const LockScreen({required this.locked, super.key});

  final bool locked;

  @override
  ConsumerState<LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends ConsumerState<LockScreen> {
  /// Showing what using the password means, before doing it.
  bool _password = false;

  Future<void> _signOut() async {
    try {
      await ref.read(authRepositoryProvider).signOut();
    } on AuthFailure {
      if (mounted) setState(() => _password = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final lock = ref.watch(appLockProvider);
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(OrdoSpace.lg),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 360),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Center(child: OrdoMark(size: 88)),
                  if (widget.locked && lock.loaded) ...[
                    const SizedBox(height: OrdoSpace.lg),
                    if (_password)
                      ..._passwordStep(context)
                    else
                      ..._unlockStep(context, lock.problem),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _unlockStep(BuildContext context, AuthOutcome? problem) {
    final open = problem == AuthOutcome.noScreenLock;
    final lock = ref.read(appLockProvider.notifier);
    return [
      ..._texts(
        context,
        open ? 'Tu teléfono no tiene bloqueo' : 'Ordo está bloqueado',
        switch (problem) {
          AuthOutcome.noScreenLock =>
            'Ponle un PIN, un patrón o tu huella en los ajustes del teléfono '
                'y Ordo los pedirá al entrar.',
          AuthOutcome.lockedOut =>
            'Fueron demasiados intentos. Espera un momento o usa el PIN de '
                'tu teléfono.',
          AuthOutcome.failed =>
            'No pudimos comprobar que eres tú. Intenta de nuevo.',
          _ => 'Usa tu huella o el PIN de tu teléfono.',
        },
      ),
      if (open)
        FilledButton(
          key: const Key('lock.enter'),
          onPressed: lock.enterWithoutScreenLock,
          child: const Text('Entrar sin bloqueo'),
        )
      else
        FilledButton.icon(
          key: const Key('lock.unlock'),
          onPressed: () => unawaited(lock.unlock()),
          icon: const Icon(Icons.fingerprint),
          label: const Text('Desbloquear'),
        ),
      if (problem != null && !open) ...[
        const SizedBox(height: OrdoSpace.sm),
        TextButton(
          key: const Key('lock.password'),
          onPressed: () => setState(() => _password = true),
          child: const Text('Entrar con mi contraseña'),
        ),
      ],
    ];
  }

  List<Widget> _passwordStep(BuildContext context) => [
    ..._texts(
      context,
      'Entrar con tu contraseña',
      'Cerraremos tu sesión para que entres con tu correo y tu contraseña de '
          'Ordo. Necesitas internet.',
    ),
    FilledButton(
      key: const Key('lock.signOut'),
      onPressed: _signOut,
      child: const Text('Cerrar sesión'),
    ),
    const SizedBox(height: OrdoSpace.sm),
    TextButton(
      onPressed: () => setState(() => _password = false),
      child: const Text('Volver'),
    ),
  ];

  List<Widget> _texts(BuildContext context, String title, String detail) {
    final theme = Theme.of(context).textTheme;
    return [
      Semantics(
        header: true,
        child: Text(
          title,
          textAlign: TextAlign.center,
          style: theme.headlineSmall,
        ),
      ),
      const SizedBox(height: OrdoSpace.sm),
      Text(
        detail,
        textAlign: TextAlign.center,
        style: theme.bodyMedium?.copyWith(color: OrdoColors.textMuted),
      ),
      const SizedBox(height: OrdoSpace.lg),
    ];
  }
}
