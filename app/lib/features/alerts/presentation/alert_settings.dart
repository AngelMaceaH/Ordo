import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ordo/app/ui/glass.dart';
import 'package:ordo/features/alerts/presentation/alert_providers.dart';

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

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final enabled = ref.watch(alertsEnabledProvider);
    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(child: Text('Avisarme de movimientos nuevos')),
              Switch(
                key: const Key('alerts.enabled'),
                value: enabled,
                onChanged: (v) =>
                    ref.read(alertsEnabledProvider.notifier).set(enabled: v),
              ),
            ],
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
