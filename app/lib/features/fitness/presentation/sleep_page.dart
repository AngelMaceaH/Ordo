import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:ordo/app/theme.dart';
import 'package:ordo/app/ui/glass.dart';
import 'package:ordo/app/ui/motion.dart';
import 'package:ordo/app/ui/page.dart';
import 'package:ordo/app/ui/segmented_tabs.dart';
import 'package:ordo/app/ui/stat_tile.dart';
import 'package:ordo/app/ui/states.dart';
import 'package:ordo/core/data/data_providers.dart';
import 'package:ordo/core/util/dates.dart';
import 'package:ordo/features/fitness/domain/checkin.dart';
import 'package:ordo/features/fitness/domain/habit.dart';
import 'package:ordo/features/fitness/presentation/bedtime_card.dart';
import 'package:ordo/features/fitness/presentation/checkin_card.dart';
import 'package:ordo/features/fitness/presentation/fitness_providers.dart';
import 'package:ordo/features/fitness/presentation/habit_card.dart';
import 'package:ordo/features/fitness/presentation/night_sky.dart';
import 'package:ordo/features/fitness/presentation/sleep_chart.dart';
import 'package:ordo/features/fitness/presentation/sleep_detection.dart';

/// Last night, the ones before and what helps to sleep.
class SleepPage extends ConsumerStatefulWidget {
  const SleepPage({super.key});

  @override
  ConsumerState<SleepPage> createState() => _SleepPageState();
}

class _SleepPageState extends ConsumerState<SleepPage> {
  static const int _days = 14;

  /// Null is today.
  DateTime? _selected;

  @override
  Widget build(BuildContext context) {
    final loaded = ref.watch(checkinsProvider);
    final today = ref.watch(todayProvider);
    final day = _selected ?? today;
    final all = loaded.value;
    final nights = [
      for (final c in all ?? const <Checkin>[])
        if (!c.day.isBefore(addDays(today, 1 - _days))) ?c.sleepMinutes,
    ];
    final log = loaded.hasError
        ? StateView.error(
            title: 'No se pudo cargar tu sueño',
            onRetry: () => ref.invalidate(checkinsProvider),
          )
        : all == null
        ? const GlassCard(child: SkeletonList(rows: 3))
        : _SleepLog(
            checkin:
                all.where((c) => c.day == day).firstOrNull ?? Checkin(day: day),
            today: today,
            onDay: (d) => setState(() => _selected = d),
          );
    final past = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (nights.isNotEmpty) ...[
          KpiGrid(
            maxPerRow: 3,
            tiles: [
              StatTile(
                label: 'Promedio',
                value: sleepText(
                  (nights.reduce((a, b) => a + b) / nights.length).round(),
                ),
                caption: 'por noche, en $_days días',
              ),
              StatTile(
                label: 'Mejor noche',
                value: sleepText(nights.reduce(math.max)),
                caption: 'en $_days días',
              ),
              StatTile(
                label: 'De 7 h o más',
                value:
                    '${nights.where((n) => n >= enoughSleep).length} de '
                    '${nights.length}',
                caption: 'noches anotadas',
              ),
            ],
          ),
          const SizedBox(height: OrdoSpace.sm),
        ],
        // The error is said once, above.
        if (!loaded.hasError)
          SleepCard(onDay: (d) => setState(() => _selected = d)),
      ],
    );
    final habits = AreaHabits(
      title: 'Hábitos para dormir mejor',
      icon: 'sleep',
      habits: ref.watch(areaHabitsProvider(HabitArea.sleep)),
      ideas: const [
        'Acostarme a la misma hora',
        'Sin pantallas antes de dormir',
        'Sin café en la tarde',
      ],
    );
    return ShellPage(
      title: 'Sueño',
      subtitle: 'Un adulto necesita 7 horas o más cada noche',
      children: [
        LayoutBuilder(
          builder: (_, c) => c.maxWidth >= 820
              ? Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          log,
                          SleepDetectionCard(day: day),
                          const SizedBox(height: OrdoSpace.sm),
                          const BedtimeCard(),
                          const SizedBox(height: OrdoSpace.lg),
                          habits,
                        ],
                      ),
                    ),
                    const SizedBox(width: OrdoSpace.lg),
                    Expanded(child: past),
                  ],
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    log,
                    SleepDetectionCard(day: day),
                    const SizedBox(height: OrdoSpace.sm),
                    const BedtimeCard(),
                    const SizedBox(height: OrdoSpace.sm),
                    past,
                    const SizedBox(height: OrdoSpace.lg),
                    habits,
                  ],
                ),
        ),
      ],
    );
  }
}

/// The night before a day, written down with a tap on its hours.
class _SleepLog extends ConsumerWidget {
  const _SleepLog({
    required this.checkin,
    required this.today,
    required this.onDay,
  });

  final Checkin checkin;
  final DateTime today;
  final ValueChanged<DateTime> onDay;

  static const _hours = [5, 6, 7, 8, 9];

  /// What the small buttons add to the hours.
  static const _step = 15;

  void _save(WidgetRef ref, int minutes) {
    unawaited(HapticFeedback.lightImpact());
    unawaited(
      ref
          .read(fitnessRepositoryProvider)
          .saveCheckin(checkin.copyWith(sleepMinutes: minutes)),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sleep = checkin.sleepMinutes;
    final day = checkin.day;
    final yesterday = addDays(today, -1);
    final small = Theme.of(context).textTheme.bodySmall;
    return ClipRRect(
      borderRadius: BorderRadius.circular(OrdoRadius.lg),
      child: GlassCard(
        key: const Key('sleep.log'),
        padding: EdgeInsets.zero,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            NightSky(
              sleepMinutes: sleep,
              moon: 84,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 210),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 120, 20, 18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // Counts up to the hours of the night.
                      TweenAnimationBuilder<double>(
                        tween: Tween(end: (sleep ?? 0).toDouble()),
                        duration: motion(context, 700),
                        curve: Curves.easeOutCubic,
                        builder: (_, v, _) => Text(
                          sleep == null
                              ? '¿Cuánto dormiste?'
                              : 'Dormiste ${sleepText(v.round())}',
                          key: const Key('checkin.sleep'),
                          style: sora(
                            24,
                            FontWeight.w700,
                            ls: -0.5,
                          ).copyWith(color: Colors.white),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        sleep == null
                            ? 'La noche antes del ${_name(day)}'
                            : sleepVerdict(sleep),
                        style: small?.copyWith(color: const Color(0xFFD9D5F5)),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: SegmentedTabs<DateTime>(
                          options: [
                            (yesterday, 'Ayer'),
                            (today, 'Hoy'),
                            // Chosen in the chart.
                            if (day != today && day != yesterday)
                              (day, DateFormat('d MMM', 'es').format(day)),
                          ],
                          selected: day,
                          onSelected: onDay,
                        ),
                      ),
                      const SizedBox(width: 8),
                      IconButton(
                        key: const Key('sleep.less'),
                        tooltip: '$_step minutos menos',
                        icon: const Icon(Icons.remove_circle_outline),
                        onPressed: sleep == null || sleep < _step
                            ? null
                            : () => _save(ref, sleep - _step),
                      ),
                      IconButton(
                        key: const Key('sleep.more'),
                        tooltip: '$_step minutos más',
                        icon: const Icon(Icons.add_circle_outline),
                        onPressed:
                            sleep == null || sleep + _step > Checkin.maxSleep
                            ? null
                            : () => _save(ref, sleep + _step),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      for (final h in _hours)
                        Expanded(
                          child: TapChoice(
                            key: Key('sleep.$h'),
                            label: '$h horas',
                            selected: sleep != null && sleep ~/ 60 == h,
                            onTap: () => _save(ref, h * 60),
                            child: Text(
                              '$h h',
                              style: sora(14, FontWeight.w600),
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  static String _name(DateTime day) =>
      DateFormat("EEEE d 'de' MMMM", 'es').format(day);
}
