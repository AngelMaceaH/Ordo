import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ordo/app/ui/glass.dart';
import 'package:ordo/features/lock/domain/device_auth.dart';
import 'package:ordo/features/lock/presentation/lock_providers.dart';

class LockSettings extends ConsumerWidget {
  const LockSettings({super.key});

  Future<void> _set(
    BuildContext context,
    WidgetRef ref, {
    required bool enabled,
  }) async {
    final messenger = ScaffoldMessenger.of(context);
    final outcome = await ref
        .read(appLockProvider.notifier)
        .setEnabled(enabled: enabled);
    final problem = switch (outcome) {
      AuthOutcome.noScreenLock =>
        'Primero ponle un PIN, un patrón o tu huella a tu teléfono.',
      AuthOutcome.lockedOut =>
        'Fueron demasiados intentos. Espera un momento e intenta de nuevo.',
      AuthOutcome.failed =>
        'No pudimos comprobar que eres tú. Intenta de nuevo.',
      _ => null,
    };
    if (problem == null) return;
    messenger.showSnackBar(SnackBar(content: Text(problem)));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) => GlassCard(
    child: MergeSemantics(
      child: Row(
        children: [
          const Expanded(child: Text('Pedir huella o PIN al entrar')),
          Switch(
            key: const Key('lock.enabled'),
            value: ref.watch(appLockProvider).enabled,
            onChanged: (v) => _set(context, ref, enabled: v),
          ),
        ],
      ),
    ),
  );
}
