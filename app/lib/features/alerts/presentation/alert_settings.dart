import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ordo/app/ui/glass.dart';
import 'package:ordo/features/alerts/presentation/alert_providers.dart';
import 'package:ordo/features/alerts/presentation/window_providers.dart';

class AlertSettings extends ConsumerWidget {
  const AlertSettings({super.key});

  Future<void> _test(BuildContext context, WidgetRef ref) async {
    final messenger = ScaffoldMessenger.of(context);
    var shown = false;
    try {
      shown =
          await ref.read(systemAlertsProvider)?.show((
            title: 'Así te avisará Ordo',
            body: 'Haz clic para volver a la app.',
            movementId: null,
          )) ??
          false;
    } on PlatformException {
      // Same advice as when they are turned off.
    }
    if (shown) return;
    messenger.showSnackBar(
      const SnackBar(
        content: Text(
          'Windows no mostró el aviso. Revisa Configuración de Windows > '
          'Sistema > Notificaciones > Ordo.',
        ),
      ),
    );
  }

  Future<void> _startWithWindows(
    BuildContext context,
    WidgetRef ref, {
    required bool enabled,
  }) async {
    final messenger = ScaffoldMessenger.of(context);
    final done = await ref
        .read(windowPresenceProvider)
        ?.setStartWithWindows(enabled: enabled);
    ref.invalidate(startsWithWindowsProvider);
    if (done ?? false) return;
    messenger.showSnackBar(
      const SnackBar(content: Text('Windows no aceptó el cambio.')),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final enabled = ref.watch(alertsEnabledProvider);
    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _Choice(
            key: const Key('alerts.enabled'),
            label: 'Avisarme de movimientos nuevos',
            value: enabled,
            onChanged: (v) =>
                ref.read(alertsEnabledProvider.notifier).set(enabled: v),
          ),
          _Choice(
            key: const Key('alerts.keepOpen'),
            label: 'Seguir junto al reloj al cerrar la ventana',
            value: ref.watch(keepOpenProvider),
            onChanged: (v) =>
                ref.read(keepOpenProvider.notifier).set(enabled: v),
          ),
          _Choice(
            key: const Key('alerts.startWithWindows'),
            label: 'Abrir Ordo al iniciar Windows',
            value: ref.watch(startsWithWindowsProvider).value ?? false,
            onChanged: (v) => _startWithWindows(context, ref, enabled: v),
          ),
          const SizedBox(height: 8),
          TextButton.icon(
            key: const Key('alerts.test'),
            onPressed: enabled ? () => _test(context, ref) : null,
            icon: const Icon(Icons.notifications_outlined, size: 18),
            label: const Text('Enviar aviso de prueba'),
          ),
        ],
      ),
    );
  }
}

class _Choice extends StatelessWidget {
  const _Choice({
    required this.label,
    required this.value,
    required this.onChanged,
    super.key,
  });

  final String label;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(child: Text(label)),
      Switch(value: value, onChanged: onChanged),
    ],
  );
}
