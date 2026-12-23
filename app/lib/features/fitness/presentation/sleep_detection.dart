import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ordo/app/theme.dart';
import 'package:ordo/app/ui/glass.dart';
import 'package:ordo/core/data/data_providers.dart';
import 'package:ordo/core/util/dates.dart';
import 'package:ordo/features/fitness/data/channel_phone_activity.dart';
import 'package:ordo/features/fitness/domain/checkin.dart';
import 'package:ordo/features/fitness/domain/sleep_night.dart';
import 'package:ordo/features/fitness/presentation/bedtime_card.dart';
import 'package:ordo/features/fitness/presentation/fitness_providers.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Null off Android, the only one that tells when it was used.
final phoneActivityProvider = Provider<PhoneActivity?>(
  (ref) => !kIsWeb && defaultTargetPlatform == TargetPlatform.android
      ? const ChannelPhoneActivity()
      : null,
);

/// Whether the user lets Ordo know; null when the phone cannot tell.
final phoneActivityAllowedProvider = FutureProvider<bool?>(
  (ref) async => ref.watch(phoneActivityProvider)?.allowed(),
);

/// What comes before writing something of a day down on its own: a sync, so
/// that it does not go over what another device wrote.
final syncFirstProvider = Provider<Future<void> Function()>(
  (ref) => ref.watch(syncControllerProvider).syncNow,
);

/// Nights the phone may still remember.
const int _nights = 5;

/// The last nights by the day they end on, as the phone tells them. Read
/// again each time the app comes back.
final sleepNightsProvider = FutureProvider<Map<DateTime, SleepNight>>((
  ref,
) async {
  final phone = ref.watch(phoneActivityProvider);
  if (phone == null) return const {};
  if (await ref.watch(phoneActivityAllowedProvider.future) != true) {
    return const {};
  }
  final times = await ref.watch(bedtimeProvider.future);
  final today = ref.watch(todayProvider);
  final now = DateTime.now();
  final uses = await phone.uses(addDays(today, -_nights), now);
  final out = <DateTime, SleepNight>{};
  for (var i = 0; i < _nights; i++) {
    final day = addDays(today, -i);
    final night = times == null
        ? sleepNight(day, uses, now: now)
        : sleepNight(day, uses, now: now, bed: times.bed, wake: times.wake);
    if (night != null) out[day] = night;
  }
  return out;
});

/// The nights Ordo wrote down on its own, so that it corrects those and never
/// what the user wrote. On this device.
abstract final class _Written {
  static const _key = 'ordo.sleep.written';

  static String _entry(DateTime day, int minutes) => '${dayKey(day)}:$minutes';

  static Future<Set<String>> read() async => {
    ...?(await SharedPreferences.getInstance()).getStringList(_key),
  };

  static Future<void> save(Set<String> all) async {
    final kept = all.skip(all.length > 30 ? all.length - 30 : 0).toList();
    await (await SharedPreferences.getInstance()).setStringList(_key, kept);
  }
}

/// Writes down the nights the phone tells about, when the app opens and each
/// time it comes back.
class SleepWatcher extends ConsumerStatefulWidget {
  const SleepWatcher({required this.child, super.key});

  final Widget child;

  @override
  ConsumerState<SleepWatcher> createState() => _SleepWatcherState();
}

class _SleepWatcherState extends ConsumerState<SleepWatcher> {
  AppLifecycleListener? _lifecycle;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    if (ref.read(phoneActivityProvider) == null) return;
    _lifecycle = AppLifecycleListener(
      onResume: () => ref
        ..invalidate(phoneActivityAllowedProvider)
        ..invalidate(sleepNightsProvider),
    );
  }

  @override
  void dispose() {
    _lifecycle?.dispose();
    super.dispose();
  }

  Future<void> _write(Map<DateTime, SleepNight> nights) async {
    if (_busy || nights.isEmpty) return;
    _busy = true;
    try {
      await ref.read(syncFirstProvider)();
      if (!mounted) return;
      final repo = ref.read(fitnessRepositoryProvider);
      final checkins = {
        for (final c in await repo.watchCheckins().first) c.day: c,
      };
      final written = await _Written.read();
      for (final MapEntry(key: day, value: night) in nights.entries) {
        final checkin = checkins[day] ?? Checkin(day: day);
        final minutes = night.minutes;
        final now = checkin.sleepMinutes;
        if (now == minutes ||
            now != null && !written.contains(_Written._entry(day, now))) {
          continue;
        }
        await repo.saveCheckin(checkin.copyWith(sleepMinutes: minutes));
        written.add(_Written._entry(day, minutes));
      }
      await _Written.save(written);
    } on Exception catch (e) {
      // It is tried again the next time; by hand it always works.
      debugPrint('Sleep not written: $e');
    } finally {
      _busy = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (ref.watch(phoneActivityProvider) != null) {
      ref.listen(sleepNightsProvider, (_, nights) {
        if (nights case AsyncData(:final value) when !nights.isLoading) {
          unawaited(_write(value));
        }
      });
    }
    return widget.child;
  }
}

/// How the phone worked out the night before [day], or how to let it.
class SleepDetectionCard extends ConsumerWidget {
  const SleepDetectionCard({required this.day, super.key});

  final DateTime day;

  Future<void> _open(BuildContext context, WidgetRef ref) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(phoneActivityProvider)?.openSettings();
    } on PlatformException {
      messenger.showSnackBar(
        const SnackBar(
          content: Text(
            'Ábrelo tú: Ajustes > Seguridad y privacidad > Acceso a datos de '
            'uso > Ordo.',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final allowed = ref.watch(phoneActivityAllowedProvider).value;
    if (allowed == null) return const SizedBox.shrink();
    final theme = Theme.of(context).textTheme;
    final nights = ref.watch(sleepNightsProvider);
    final night = nights.value?[day];
    final Widget content;
    if (!allowed) {
      content = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Calcular mi sueño solo', style: theme.titleSmall),
          const SizedBox(height: 2),
          Text(
            'Ordo mira cuándo dejaste el teléfono y cuándo lo volviste a usar. '
            'No ve qué apps abres, y esas horas no salen del teléfono.',
            style: theme.bodySmall,
          ),
          const SizedBox(height: 8),
          Text(
            'Activa "Ordo" en la lista. Si Android dice que es un ajuste '
            'restringido: Información de la app > ⋮ > Permitir ajustes '
            'restringidos, y vuelve aquí.',
            style: theme.bodySmall,
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              key: const Key('sleep.allow'),
              icon: const Icon(Icons.phonelink_setup, size: 18),
              label: const Text('Dar acceso'),
              onPressed: () => unawaited(_open(context, ref)),
            ),
          ),
        ],
      );
    } else if (night == null) {
      if (nights.isLoading) return const SizedBox.shrink();
      content = Text(
        nights.hasError
            ? 'El teléfono no pudo decir cuándo lo usaste. Anota la noche '
                  'arriba.'
            : 'El teléfono no tiene datos de esta noche. Anótala arriba.',
        key: const Key('sleep.unknown'),
        style: theme.bodySmall,
      );
    } else {
      content = _Night(day: day, night: night);
    }
    return Padding(
      padding: const EdgeInsets.only(top: OrdoSpace.sm),
      child: GlassCard(key: const Key('sleep.detected'), child: content),
    );
  }
}

class _Night extends ConsumerWidget {
  const _Night({required this.day, required this.night});

  final DateTime day;
  final SleepNight night;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context).textTheme;
    String clock(DateTime d) => TimeOfDay.fromDateTime(d).format(context);
    final checkin =
        ref
            .watch(checkinsProvider)
            .value
            ?.where((c) => c.day == day)
            .firstOrNull ??
        Checkin(day: day);
    Widget row(IconData icon, String title, String value, [String? detail]) =>
        ListRow(
          leading: Icon(icon, size: 20, color: OrdoColors.accent),
          title: title,
          subtitle: detail,
          trailing: Text(value, style: sora(14, FontWeight.w600)),
        );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Según tu teléfono', style: theme.titleSmall),
        const SizedBox(height: 4),
        RowGroup(
          children: [
            row(Icons.bedtime_outlined, 'Lo dejaste', clock(night.asleep)),
            for (final b in night.breaks)
              row(
                Icons.visibility_outlined,
                'Te despertaste',
                clock(b.from),
                switch (b.to.difference(b.from).inMinutes) {
                  0 => 'Menos de un minuto',
                  final minutes => sleepText(minutes),
                },
              ),
            row(
              Icons.wb_sunny_outlined,
              'Lo volviste a usar',
              clock(night.awake),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          'Es una estimación: ${sleepText(night.minutes)}. Si leíste o viste '
          'tele antes de dormir, corrígela arriba.',
          key: const Key('sleep.estimate'),
          style: theme.bodySmall,
        ),
        if (checkin.sleepMinutes != night.minutes)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              key: const Key('sleep.use'),
              onPressed: () => unawaited(
                ref
                    .read(fitnessRepositoryProvider)
                    .saveCheckin(checkin.copyWith(sleepMinutes: night.minutes)),
              ),
              child: Text('Usar ${sleepText(night.minutes)}'),
            ),
          ),
      ],
    );
  }
}
