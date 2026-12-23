import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ordo/app/theme.dart';
import 'package:ordo/app/ui/glass.dart';
import 'package:ordo/features/fitness/data/channel_bedtime_reminder.dart';
import 'package:ordo/features/fitness/domain/bedtime.dart';
import 'package:ordo/features/fitness/domain/checkin.dart';

/// Null off Android, the only place that notifies.
final bedtimeReminderProvider = Provider<BedtimeReminder?>(
  (ref) => !kIsWeb && defaultTargetPlatform == TargetPlatform.android
      ? const ChannelBedtimeReminder()
      : null,
);

/// Its times; null when it is off.
final bedtimeProvider = FutureProvider<Bedtime?>(
  (ref) async => ref.watch(bedtimeReminderProvider)?.times(),
);

/// Turns the notices to sleep on and picks their times. On the computer it
/// only says that they come on the phone.
class BedtimeCard extends ConsumerWidget {
  const BedtimeCard({super.key});

  /// Getting up at six, until the user says otherwise.
  static final Bedtime _usual = Bedtime.forWaking(6 * 60);

  Future<void> _set(
    BuildContext context,
    WidgetRef ref,
    Bedtime? times,
  ) async {
    final reminder = ref.read(bedtimeReminderProvider);
    if (reminder == null) return;
    final messenger = ScaffoldMessenger.of(context);
    void say(String text) =>
        messenger.showSnackBar(SnackBar(content: Text(text)));
    if (times != null && !times.isValid) {
      say(
        'Esa hora no cuadra. Apaga las pantallas antes de dormir y deja al '
        'menos 4 horas de sueño.',
      );
      return;
    }
    try {
      if (times == null) {
        await reminder.turnOff();
      } else if (!await reminder.set(times)) {
        say(
          'Permite las notificaciones de Ordo en los ajustes del teléfono '
          'para recibir los avisos.',
        );
      }
    } on PlatformException {
      say('No se pudieron cambiar los avisos. Intenta de nuevo.');
    }
    ref.invalidate(bedtimeProvider);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final phone = ref.watch(bedtimeReminderProvider) != null;
    final times = ref.watch(bedtimeProvider).value;
    final theme = Theme.of(context).textTheme;

    Widget row(
      String key,
      IconData icon,
      String title,
      int minutes,
      Bedtime Function(int) change,
    ) {
      final clock = TimeOfDay(hour: minutes ~/ 60, minute: minutes % 60);
      return ListRow(
        key: Key('bedtime.$key'),
        leading: Icon(icon, size: 20, color: OrdoColors.accent),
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
          await _set(context, ref, change(picked.hour * 60 + picked.minute));
        },
      );
    }

    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Avisos para dormir', style: theme.titleSmall),
                    const SizedBox(height: 2),
                    Text(
                      phone
                          ? 'Te digo cuándo apagar las pantallas y cuándo '
                                'dormir. Si sigues en el teléfono, insisto.'
                          : 'Actívalos en Ordo desde tu teléfono: ahí te '
                                'llegan.',
                      style: theme.bodySmall,
                    ),
                  ],
                ),
              ),
              if (phone) ...[
                const SizedBox(width: 12),
                Semantics(
                  label: 'Avisos para dormir',
                  child: Switch(
                    key: const Key('bedtime.on'),
                    value: times != null,
                    onChanged: (on) => _set(context, ref, on ? _usual : null),
                  ),
                ),
              ],
            ],
          ),
          if (times != null) ...[
            const SizedBox(height: 8),
            RowGroup(
              children: [
                // First: the other two follow from it.
                row(
                  'wake',
                  Icons.wb_sunny_outlined,
                  'Me levanto',
                  times.wake,
                  Bedtime.forWaking,
                ),
                row(
                  'screens',
                  Icons.phonelink_erase,
                  'Apagar pantallas',
                  times.screens,
                  times.screensOffAt,
                ),
                row(
                  'bed',
                  Icons.bedtime_outlined,
                  'A dormir',
                  times.bed,
                  times.sleepingAt,
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              times.night < enoughSleep
                  ? 'Son ${sleepText(times.night)} en la cama. Un adulto '
                        'necesita dormir 7 horas o más.'
                  : 'Son ${sleepText(times.night)} en la cama.',
              key: const Key('bedtime.night'),
              style: theme.bodySmall?.copyWith(
                color: times.night < enoughSleep ? OrdoColors.warning : null,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
