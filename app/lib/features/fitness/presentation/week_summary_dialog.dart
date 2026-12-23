import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:ordo/app/privacy.dart';
import 'package:ordo/app/theme.dart';
import 'package:ordo/app/ui/confetti.dart';
import 'package:ordo/app/ui/glass.dart';
import 'package:ordo/app/ui/motion.dart';
import 'package:ordo/core/util/dates.dart';
import 'package:ordo/features/fitness/domain/checkin.dart';
import 'package:ordo/features/fitness/domain/week_summary.dart';
import 'package:ordo/features/fitness/domain/weight.dart';
import 'package:ordo/features/fitness/presentation/checkin_card.dart';
import 'package:ordo/features/fitness/presentation/fitness_providers.dart';
import 'package:ordo/features/lock/presentation/lock_providers.dart';
import 'package:ordo/features/planning/presentation/planning_providers.dart';
import 'package:ordo/features/planning/presentation/star_rating.dart';

/// Shows the summary of the week that ended, once, on entering the module.
class WeekSummaryWatcher extends ConsumerStatefulWidget {
  const WeekSummaryWatcher({required this.child, super.key});

  final Widget child;

  @override
  ConsumerState<WeekSummaryWatcher> createState() => _WeekSummaryWatcherState();
}

class _WeekSummaryWatcherState extends ConsumerState<WeekSummaryWatcher> {
  /// Lets the page be seen first.
  static const _wait = Duration(milliseconds: 600);

  Timer? _timer;
  bool _showing = false;

  @override
  void initState() {
    super.initState();
    _schedule();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _schedule() {
    _timer?.cancel();
    if (_showing || ref.read(pendingWeekProvider) == null) return;
    _timer = Timer(_wait, () => unawaited(_show()));
  }

  Future<void> _show() async {
    final monday = ref.read(pendingWeekProvider);
    if (!mounted || _showing || monday == null) return;
    // It waits for the unlock, and never covers another dialog.
    if (ref.read(appLockProvider).locked) return;
    if (!(ModalRoute.of(context)?.isCurrent ?? true)) return;
    _showing = true;
    try {
      await ref.read(seenWeekProvider.notifier).see(monday);
      if (mounted) await showWeekSummary(context, monday);
    } finally {
      _showing = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    ref
      ..listen(pendingWeekProvider, (_, _) => _schedule())
      ..listen(appLockProvider.select((l) => l.locked), (_, _) => _schedule());
    return widget.child;
  }
}

/// The animated summary of the week starting on [monday], full screen.
Future<void> showWeekSummary(BuildContext context, DateTime monday) {
  // The dialog lives over the shell: it takes the module's colors with it.
  final theme = Theme.of(context);
  return showGeneralDialog<void>(
    context: context,
    transitionDuration: motion(context, 350),
    transitionBuilder: (_, animation, _, child) =>
        FadeTransition(opacity: animation, child: child),
    pageBuilder: (_, _, _) => Theme(
      data: theme,
      child: _WeekSummaryView(monday: monday),
    ),
  );
}

class _WeekSummaryView extends ConsumerStatefulWidget {
  const _WeekSummaryView({required this.monday});

  final DateTime monday;

  @override
  ConsumerState<_WeekSummaryView> createState() => _WeekSummaryViewState();
}

class _WeekSummaryViewState extends ConsumerState<_WeekSummaryView>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 3600),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _c.value = 1;
    } else if (_c.isDismissed) {
      unawaited(_c.forward());
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  double _at(double begin, double end) =>
      Interval(begin, end).transform(_c.value);

  @override
  Widget build(BuildContext context) {
    final week = ref.watch(weekSummaryProvider(widget.monday));
    if (week == null) return const SizedBox.shrink();
    final stars = week.stars;
    return Material(
      key: const Key('week.summary'),
      color: OrdoColors.night,
      child: Stack(
        fit: StackFit.expand,
        children: [
          SafeArea(
            child: Column(
              children: [
                Expanded(
                  child: Center(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.all(OrdoSpace.md),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 520),
                        child: Column(
                          children: [
                            for (final (i, w) in _content(
                              context,
                              week,
                            ).indexed)
                              FadeSlideIn.nth(i, child: w),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 8, 24, 20),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 520),
                    child: SizedBox(
                      width: double.infinity,
                      child: FilledButton(
                        key: const Key('week.done'),
                        onPressed: () => Navigator.of(context).pop(),
                        child: const Text('Listo'),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          if ((stars ?? 0) >= 4)
            IgnorePointer(
              child: AnimatedBuilder(
                animation: _c,
                builder: (_, _) => CustomPaint(
                  painter: ConfettiPainter(
                    progress: _at(0.3, 1),
                    colors: [
                      OrdoColors.accent,
                      OrdoColors.mint,
                      StarRating.gold,
                      OrdoColors.sky,
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  List<Widget> _content(BuildContext context, WeekSummary week) {
    final theme = Theme.of(context).textTheme;
    final unit =
        (ref.watch(fitnessSettingsProvider).value ?? const FitnessSettings())
            .unit;
    final hidden = ref.watch(hideAmountsProvider);
    final sunday = addDays(week.monday, 6);
    final date = DateFormat("d 'de' MMMM", 'es');
    final running = !sunday.isBefore(ref.watch(todayProvider));
    final best = week.bestStreak;
    final facts = <(IconData, String)>[
      if (best != null && best.streakWeeks > 1)
        (
          Icons.local_fire_department_outlined,
          '${best.habit.name} lleva ${best.streakWeeks} semanas seguidas.',
        ),
      if (week.sleep case final s?)
        (
          Icons.bedtime_outlined,
          'Dormiste ${sleepText(s)} por noche'
              '${_sleepChange(s, week.sleepBefore)}.',
        ),
      if (week.mood case final m?)
        (moodIcon(m), 'Tu ánimo promedio: ${m.label.toLowerCase()}.'),
      if (week.weightChange case final g? when !hidden)
        (
          Icons.monitor_weight_outlined,
          g == 0
              ? 'Tu peso se mantuvo igual.'
              : 'Tu peso cambió ${g < 0 ? '−' : '+'}${unit.format(g.abs())}.',
        ),
      (
        Icons.lightbulb_outline,
        running ? 'La semana aún no termina.' : weekSuggestion(week),
      ),
    ];
    return [
      Text(
        running ? 'Así va tu semana' : 'Tu semana',
        textAlign: TextAlign.center,
        style: sora(30, FontWeight.w700, ls: -0.6),
      ),
      Padding(
        padding: const EdgeInsets.only(top: 4, bottom: 20),
        child: Text(
          'Del ${date.format(week.monday)} al ${date.format(sunday)}',
          textAlign: TextAlign.center,
          style: theme.bodyMedium?.copyWith(color: OrdoColors.textMuted),
        ),
      ),
      if (week.stars case final stars?) ...[
        AnimatedBuilder(
          animation: _c,
          builder: (_, _) =>
              StarRating(stars, size: 46, progress: _at(0.05, 0.4)),
        ),
        Padding(
          padding: const EdgeInsets.only(top: 10, bottom: 20),
          child: Text(
            week.met == week.habits.length
                ? '¡Cumpliste todas tus metas!'
                : 'Cumpliste ${week.met} de ${week.habits.length} metas',
            key: const Key('week.met'),
            textAlign: TextAlign.center,
            style: sora(17, FontWeight.w600),
          ),
        ),
        GlassCard(
          child: Column(
            spacing: 12,
            children: [
              for (final h in week.habits)
                Row(
                  children: [
                    Icon(
                      h.weekDone
                          ? Icons.check_circle
                          : categoryIcon(h.habit.icon),
                      size: 20,
                      color: h.weekDone
                          ? OrdoColors.accent
                          : OrdoColors.textMuted,
                    ),
                    const SizedBox(width: 12),
                    Expanded(child: Text(h.habit.name)),
                    const SizedBox(width: 8),
                    Text(
                      '${h.thisWeek} de ${h.habit.weeklyTarget} días',
                      style: theme.bodySmall,
                    ),
                  ],
                ),
            ],
          ),
        ),
        const SizedBox(height: 16),
      ],
      for (final (icon, text) in facts)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, size: 20, color: OrdoColors.accent),
              const SizedBox(width: 12),
              Expanded(child: Text(text, style: theme.bodyMedium)),
            ],
          ),
        ),
    ];
  }

  static String _sleepChange(int now, int? before) {
    if (before == null || (now - before).abs() < 10) return '';
    return ', ${sleepText((now - before).abs())} '
        '${now > before ? 'más' : 'menos'} que la semana anterior';
  }
}
