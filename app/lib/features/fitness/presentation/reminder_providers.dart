import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ordo/app/ui/glass.dart';
import 'package:ordo/features/fitness/data/channel_habit_reminder.dart';
import 'package:ordo/features/fitness/domain/habit.dart';
import 'package:ordo/features/fitness/domain/habit_reminder.dart';
import 'package:ordo/features/fitness/presentation/fitness_providers.dart';

/// Null off Android, the only place with a daily reminder.
final habitReminderProvider = Provider<HabitReminder?>(
  (ref) => !kIsWeb && defaultTargetPlatform == TargetPlatform.android
      ? const ChannelHabitReminder()
      : null,
);

/// The reminder's time; null when it is off.
final reminderTimeProvider = FutureProvider<ReminderTime?>(
  (ref) async => ref.watch(habitReminderProvider)?.time(),
);

/// Tells the phone when nothing is left to mark, so it does not insist.
class ReminderWatcher extends ConsumerWidget {
  const ReminderWatcher({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final reminder = ref.watch(habitReminderProvider);
    if (reminder != null) {
      final habits = ref.watch(habitProgressProvider).value;
      final today = ref.watch(todayProvider);
      if (habits != null) {
        unawaited(_tell(reminder, quietThrough(habits, today)));
      }
    }
    return child;
  }

  static Future<void> _tell(HabitReminder reminder, DateTime? day) async {
    try {
      await reminder.setQuietThrough(day);
    } on PlatformException {
      // One reminder too many at worst.
    }
  }
}

/// Turns the daily reminder on and picks its time.
class ReminderCard extends ConsumerWidget {
  const ReminderCard({super.key});

  static const ReminderTime _usual = (hour: 20, minute: 0);

  Future<void> _set(
    BuildContext context,
    WidgetRef ref,
    ReminderTime? time,
  ) async {
    final reminder = ref.read(habitReminderProvider);
    if (reminder == null) return;
    final messenger = ScaffoldMessenger.of(context);
    var done = true;
    try {
      if (time == null) {
        await reminder.turnOff();
      } else {
        done = await reminder.set(time);
      }
    } on PlatformException {
      done = false;
    }
    ref.invalidate(reminderTimeProvider);
    if (done) return;
    messenger.showSnackBar(
      const SnackBar(
        content: Text(
          'Permite las notificaciones de Ordo en los ajustes del teléfono '
          'para recibir el recordatorio.',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final time = ref.watch(reminderTimeProvider).value;
    final shown = time ?? _usual;
    final clock = TimeOfDay(hour: shown.hour, minute: shown.minute);
    return GlassCard(
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Recordatorio diario',
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                Text(
                  'Solo si te falta algo por marcar.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                if (time != null)
                  TextButton.icon(
                    key: const Key('reminder.time'),
                    style: TextButton.styleFrom(padding: EdgeInsets.zero),
                    icon: const Icon(Icons.schedule, size: 18),
                    label: Text(clock.format(context)),
                    onPressed: () async {
                      final picked = await showTimePicker(
                        context: context,
                        initialTime: clock,
                      );
                      if (picked == null || !context.mounted) return;
                      await _set(context, ref, (
                        hour: picked.hour,
                        minute: picked.minute,
                      ));
                    },
                  ),
              ],
            ),
          ),
          Semantics(
            label: 'Recordatorio diario',
            child: Switch(
              key: const Key('reminder.on'),
              value: time != null,
              onChanged: (on) => _set(context, ref, on ? _usual : null),
            ),
          ),
        ],
      ),
    );
  }
}
