import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ordo/app/theme.dart';
import 'package:ordo/app/ui/glass.dart';
import 'package:ordo/app/ui/segmented_tabs.dart';
import 'package:ordo/core/data/data_providers.dart';
import 'package:ordo/core/util/dates.dart';
import 'package:ordo/features/alerts/presentation/alert_providers.dart';
import 'package:ordo/features/auth/domain/session_status.dart';
import 'package:ordo/features/auth/presentation/session_providers.dart';
import 'package:ordo/features/fitness/data/channel_water_reminder.dart';
import 'package:ordo/features/fitness/data/desktop_water_reminder.dart';
import 'package:ordo/features/fitness/domain/habit.dart';
import 'package:ordo/features/fitness/domain/water_reminder.dart';
import 'package:ordo/features/fitness/presentation/fitness_providers.dart';
import 'package:ordo/features/fitness/presentation/sleep_detection.dart';

/// On Android the phone reminds; on Windows, the app. Null elsewhere.
final waterReminderProvider = Provider<WaterReminder?>((ref) {
  if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
    return const ChannelWaterReminder();
  }
  final alerts = ref.watch(systemAlertsProvider);
  return alerts == null ? null : DesktopWaterReminder(alerts);
});

/// Its times; null when it is off.
final waterTimesProvider = FutureProvider<WaterTimes?>(
  (ref) async => ref.watch(waterReminderProvider)?.times(),
);

/// Writes down more taps of the water of each day. After a sync, so that
/// they add to what another device wrote.
final drinkWaterProvider = Provider<Future<void> Function(Map<DateTime, int>)>(
  (ref) => (taps) async {
    await ref.read(syncFirstProvider)();
    final repo = ref.read(fitnessRepositoryProvider);
    final habit = (await repo.watchHabits().first).where(isWater).firstOrNull;
    if (habit == null) return;
    final days = (await repo.watchLogs().first)[habit.id] ?? const {};
    for (final MapEntry(key: day, value: count) in taps.entries) {
      final amount = days[day]?.amount ?? 0;
      await repo.setAmount(habit, day, amount + count * habit.step);
    }
  },
);

/// Keeps the reminders up to date with the water of the day. Kept alive by
/// the root widget.
final waterRemindersProvider = Provider<void>((ref) {
  final reminder = ref.watch(waterReminderProvider);
  final status = ref.watch(sessionStatusProvider);
  if (reminder == null) return;
  if (status == SessionStatus.signedOut) {
    unawaited(_quietly(() => reminder.tell(null)));
    return;
  }
  if (status != SessionStatus.ready) return;

  var telling = false;
  var again = false;
  Future<void> tell() async {
    final habits = ref.read(habitProgressProvider).value;
    if (habits == null) return;
    if (telling) {
      again = true;
      return;
    }
    telling = true;
    final day = dayOf(DateTime.now());
    final water = habits.where((h) => isWater(h.habit)).firstOrNull;
    await _quietly(
      () => reminder.tell(
        water == null
            ? null
            : (
                day: day,
                amount: water.amountOn(day),
                goal: water.habit.dailyAmount,
                step: water.habit.step,
                unit: water.habit.unit,
              ),
      ),
    );
    telling = false;
    if (again && ref.mounted) {
      again = false;
      await tell();
    }
  }

  var writing = false;
  Future<void> writeAnswers() async {
    if (writing) return;
    writing = true;
    await _quietly(() async {
      final taps = await reminder.answered();
      if (taps.isEmpty) return;
      await ref.read(drinkWaterProvider)(taps);
      await reminder.forget(taps);
    });
    writing = false;
  }

  ref.listen(
    habitProgressProvider,
    (_, _) => unawaited(tell()),
    fireImmediately: true,
  );
  unawaited(writeAnswers());
  final lifecycle = AppLifecycleListener(
    onResume: () => unawaited(writeAnswers()),
  );
  ref.onDispose(lifecycle.dispose);
  if (reminder is DesktopWaterReminder) {
    // A hidden window draws no frames, and nothing else would look at the
    // time.
    final timer = Timer.periodic(
      const Duration(seconds: 30),
      (_) => unawaited(tell()),
    );
    ref.onDispose(timer.cancel);
  }
});

Future<void> _quietly(Future<void> Function() action) async {
  try {
    await action();
  } on Exception catch (e) {
    // One reminder more or less; the water itself is marked in the app.
    debugPrint('Water reminder: $e');
  }
}

/// Turns the reminders of this device on and picks their times.
class WaterReminderCard extends ConsumerWidget {
  const WaterReminderCard({super.key});

  static const _every = [60, 90, 120, 180];

  static String _everyText(int minutes) => switch (minutes) {
    60 => '1 h',
    90 => '1 h 30',
    _ => '${minutes ~/ 60} h',
  };

  Future<void> _set(
    BuildContext context,
    WidgetRef ref,
    WaterTimes? times, {
    required bool desktop,
  }) async {
    final reminder = ref.read(waterReminderProvider);
    if (reminder == null) return;
    final messenger = ScaffoldMessenger.of(context);
    void say(String text) =>
        messenger.showSnackBar(SnackBar(content: Text(text)));
    if (times != null && !times.isValid) {
      say('La hora de terminar tiene que ser después de la de empezar.');
      return;
    }
    try {
      if (times == null) {
        await reminder.turnOff();
      } else if (!await reminder.set(times)) {
        say(
          desktop
              ? 'Windows no mostró el aviso. Revisa Configuración de Windows > '
                    'Sistema > Notificaciones > Ordo.'
              : 'Permite las notificaciones de Ordo en los ajustes del '
                    'teléfono para recibir los recordatorios.',
        );
      }
    } on PlatformException {
      say('No se pudieron cambiar los recordatorios. Intenta de nuevo.');
    }
    ref.invalidate(waterTimesProvider);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final reminder = ref.watch(waterReminderProvider);
    if (reminder == null) return const SizedBox.shrink();
    final desktop = ref.watch(systemAlertsProvider) != null;
    final times = ref.watch(waterTimesProvider).value;
    final theme = Theme.of(context).textTheme;

    Widget row(
      String key,
      String title,
      int minutes,
      WaterTimes Function(int) change,
    ) {
      final clock = TimeOfDay(hour: minutes ~/ 60, minute: minutes % 60);
      return ListRow(
        key: Key('water.$key'),
        title: title,
        trailing: Text(
          clock.format(context),
          style: sora(14, FontWeight.w600).copyWith(color: OrdoColors.accent),
        ),
        onTap: () async {
          final picked = await showTimePicker(
            context: context,
            initialTime: clock,
          );
          if (picked == null || !context.mounted) return;
          await _set(
            context,
            ref,
            change(picked.hour * 60 + picked.minute),
            desktop: desktop,
          );
        },
      );
    }

    return GlassCard(
      key: const Key('water.reminder'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Recordarme tomar agua', style: theme.titleSmall),
                    const SizedBox(height: 2),
                    Text(
                      desktop
                          ? 'En esta computadora, mientras Ordo esté abierto o '
                                'junto al reloj.'
                          : 'En este teléfono, también con Ordo cerrado.',
                      style: theme.bodySmall,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Semantics(
                label: 'Recordarme tomar agua',
                child: Switch(
                  key: const Key('water.on'),
                  value: times != null,
                  onChanged: (on) => _set(
                    context,
                    ref,
                    on ? WaterTimes.usual : null,
                    desktop: desktop,
                  ),
                ),
              ),
            ],
          ),
          if (times != null) ...[
            const SizedBox(height: 12),
            Text('Cada', style: theme.bodySmall),
            const SizedBox(height: 6),
            SegmentedTabs<int>(
              options: [for (final m in _every) (m, _everyText(m))],
              selected: times.every,
              onSelected: (m) => _set(
                context,
                ref,
                WaterTimes(from: times.from, to: times.to, every: m),
                desktop: desktop,
              ),
            ),
            const SizedBox(height: 8),
            RowGroup(
              children: [
                row(
                  'from',
                  'Desde',
                  times.from,
                  (m) => WaterTimes(from: m, to: times.to, every: times.every),
                ),
                row(
                  'to',
                  'Hasta',
                  times.to,
                  (m) =>
                      WaterTimes(from: times.from, to: m, every: times.every),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              '${times.most == 1 ? 'Un aviso' : 'Hasta ${times.most} avisos'} '
              'al día. Si acabas de tomar agua, espera; si ya cumpliste tu '
              'meta, no avisa.',
              style: theme.bodySmall,
            ),
          ],
        ],
      ),
    );
  }
}
