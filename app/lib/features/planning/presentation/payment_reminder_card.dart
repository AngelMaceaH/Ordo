import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ordo/app/ui/glass.dart';
import 'package:ordo/features/auth/domain/session_status.dart';
import 'package:ordo/features/auth/presentation/session_providers.dart';
import 'package:ordo/features/finance/presentation/finance_providers.dart';
import 'package:ordo/features/planning/data/channel_payment_reminder.dart';
import 'package:ordo/features/planning/domain/payment_reminder.dart';
import 'package:ordo/features/planning/presentation/planning_providers.dart';

/// Null where the phone's notices do not exist.
final paymentReminderProvider = Provider<PaymentReminder?>(
  (_) => !kIsWeb && defaultTargetPlatform == TargetPlatform.android
      ? const ChannelPaymentReminder()
      : null,
);

final paymentReminderOnProvider = FutureProvider<bool>(
  (ref) async => await ref.watch(paymentReminderProvider)?.isOn() ?? false,
);

/// What to tell the phone; null while it is loading.
final paymentNoticesProvider = Provider<List<PaymentNotice>?>((ref) {
  switch (ref.watch(sessionStatusProvider)) {
    case SessionStatus.signedOut:
      return const [];
    case SessionStatus.ready:
      break;
    case _:
      return null;
  }
  if (!ref.watch(accountsProvider).hasValue ||
      !ref.watch(recurringProvider).hasValue ||
      !ref.watch(recentMovementsProvider).hasValue) {
    return null;
  }
  return paymentNotices(ref.watch(dueSoonProvider), DateTime.now());
});

/// Keeps the phone's notices up to date with what is still to pay. Kept alive
/// by the root widget.
final paymentRemindersProvider = Provider<void>((ref) {
  final reminder = ref.watch(paymentReminderProvider);
  if (reminder == null) return;
  List<PaymentNotice>? told;
  ref.listen(paymentNoticesProvider, (_, notices) {
    if (notices == null || listEquals(notices, told)) return;
    told = notices;
    unawaited(_tell(reminder, notices));
  }, fireImmediately: true);
});

Future<void> _tell(PaymentReminder reminder, List<PaymentNotice> all) async {
  try {
    await reminder.tell(all);
  } on Exception catch (e) {
    // The payments are still in Pendientes.
    debugPrint('Payment reminder: ${e.runtimeType}');
  }
}

/// Turns the notices of payments of this phone on.
class PaymentReminderCard extends ConsumerWidget {
  const PaymentReminderCard({super.key});

  Future<void> _set(
    BuildContext context,
    WidgetRef ref, {
    required bool on,
  }) async {
    final reminder = ref.read(paymentReminderProvider);
    if (reminder == null) return;
    final messenger = ScaffoldMessenger.of(context);
    void say(String text) =>
        messenger.showSnackBar(SnackBar(content: Text(text)));
    try {
      if (!on) {
        await reminder.turnOff();
      } else if (!await reminder.turnOn()) {
        say(
          'Permite las notificaciones de Ordo en los ajustes del teléfono '
          'para recibir los avisos.',
        );
      }
    } on PlatformException {
      say('No se pudieron cambiar los avisos. Intenta de nuevo.');
    }
    ref.invalidate(paymentReminderOnProvider);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context).textTheme;
    return GlassCard(
      key: const Key('payments.reminder'),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Avisarme de mis pagos', style: theme.titleSmall),
                const SizedBox(height: 2),
                Text(
                  'Tarjeta, préstamos y pagos fijos, '
                  '${paymentNoticeDays.first} días antes y el mismo día, a '
                  'las 9 de la mañana. También con Ordo cerrado.',
                  style: theme.bodySmall,
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Semantics(
            label: 'Avisarme de mis pagos',
            child: Switch(
              key: const Key('payments.on'),
              value: ref.watch(paymentReminderOnProvider).value ?? false,
              onChanged: (on) => _set(context, ref, on: on),
            ),
          ),
        ],
      ),
    );
  }
}
