import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:ordo/app/privacy.dart';
import 'package:ordo/app/theme.dart';
import 'package:ordo/app/ui/glass.dart';
import 'package:ordo/core/data/data_providers.dart';
import 'package:ordo/core/money/money.dart';
import 'package:ordo/features/auth/domain/session_status.dart';
import 'package:ordo/features/lock/presentation/lock_providers.dart';
import 'package:ordo/features/planning/domain/month_close.dart';
import 'package:ordo/features/planning/presentation/month_close_text.dart';
import 'package:ordo/features/planning/presentation/planning_providers.dart';
import 'package:ordo/features/planning/presentation/star_rating.dart';

/// Opens the close of the month as soon as its next salary is registered,
/// once.
class MonthCloseWatcher extends ConsumerStatefulWidget {
  const MonthCloseWatcher({required this.child, super.key});

  final Widget child;

  @override
  ConsumerState<MonthCloseWatcher> createState() => _MonthCloseWatcherState();
}

class _MonthCloseWatcherState extends ConsumerState<MonthCloseWatcher> {
  /// Lets the form that registered the salary close first.
  static const _wait = Duration(milliseconds: 900);

  Timer? _timer;
  bool _showing = false;

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _schedule(MonthClose? close) {
    _timer?.cancel();
    // It waits for the app to be unlocked, to be seen from its start.
    if (close == null || _showing || ref.read(appLockProvider).locked) return;
    _timer = Timer(_wait, () => unawaited(_show()));
  }

  Future<void> _show() async {
    // The figures may have changed while waiting.
    final close = ref.read(pendingCloseProvider);
    if (!mounted || close == null || _showing) return;
    if (ref.read(appLockProvider).locked) return;
    _showing = true;
    try {
      await ref
          .read(planningRepositoryProvider)
          .recordClose(
            CloseRecord(
              month: close.period.month,
              closedOn: close.period.to,
              limits: ref.read(budgetLimitsProvider),
            ),
          );
      // Now that its budgets are recorded, with its final rating.
      if (!mounted) return;
      await showMonthClose(context, close.period.month);
    } finally {
      _showing = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    ref
      ..listen(pendingCloseProvider, (_, close) => _schedule(close))
      ..listen(
        appLockProvider.select((lock) => lock.locked),
        (_, _) => _schedule(ref.read(pendingCloseProvider)),
      );
    return widget.child;
  }

  @override
  void initState() {
    super.initState();
    _schedule(ref.read(pendingCloseProvider));
  }
}

/// The animated summary of [month], full screen.
Future<void> showMonthClose(BuildContext context, DateTime month) async {
  final router = GoRouter.maybeOf(context);
  final detail = await showGeneralDialog<bool>(
    context: context,
    transitionDuration: const Duration(milliseconds: 350),
    transitionBuilder: (_, animation, _, child) =>
        FadeTransition(opacity: animation, child: child),
    pageBuilder: (_, _, _) => MonthCloseCelebration(month: month),
  );
  if (detail ?? false) router?.go(AppRoutes.monthClose);
}

class MonthCloseCelebration extends ConsumerStatefulWidget {
  const MonthCloseCelebration({required this.month, super.key});

  /// Day 1 of the month it is named after.
  final DateTime month;

  @override
  ConsumerState<MonthCloseCelebration> createState() =>
      _MonthCloseCelebrationState();
}

class _MonthCloseCelebrationState extends ConsumerState<MonthCloseCelebration>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 4600),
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

  /// How far the stretch from [begin] to [end] of the animation is.
  double _at(double begin, double end, [Curve curve = Curves.easeOutCubic]) =>
      Interval(begin, end, curve: curve).transform(_c.value);

  Widget _in(double begin, Widget child) {
    final t = _at(begin, math.min(1, begin + 0.12));
    return Opacity(
      opacity: t,
      child: Transform.translate(offset: Offset(0, 18 * (1 - t)), child: child),
    );
  }

  @override
  Widget build(BuildContext context) {
    final closes = ref.watch(monthClosesProvider);
    final close = closes
        .where((c) => c.period.month == widget.month)
        .firstOrNull;
    if (close == null) return const SizedBox.shrink();
    final hidden = ref.watch(hideAmountsProvider);
    final next = close.running
        ? null
        : closes
              .where((c) => c.running && c.period.from == close.period.to)
              .firstOrNull;
    return Material(
      key: const Key('close.celebration'),
      color: OrdoColors.night,
      child: AnimatedBuilder(
        animation: _c,
        builder: (context, _) => Stack(
          fit: StackFit.expand,
          children: [
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  center: const Alignment(0, -0.75),
                  radius: 1.1,
                  colors: [
                    OrdoColors.accent.withValues(alpha: 0.28 * _at(0, 0.2)),
                    OrdoColors.accent.withValues(alpha: 0),
                  ],
                ),
              ),
            ),
            SafeArea(
              child: Column(
                children: [
                  Expanded(
                    child: Center(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.all(OrdoSpace.md),
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 520),
                          child: _summary(context, close, hidden: hidden),
                        ),
                      ),
                    ),
                  ),
                  _in(0.8, _actions(context, close, next, hidden: hidden)),
                ],
              ),
            ),
            if ((close.stars ?? 0) >= 3)
              IgnorePointer(
                child: CustomPaint(
                  painter: _ConfettiPainter(
                    // From the last star on.
                    progress: _at(0.38, 1, Curves.linear),
                    colors: [
                      OrdoColors.accent,
                      OrdoColors.mint,
                      StarRating.gold,
                      OrdoColors.sky,
                      OrdoColors.peach,
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _summary(
    BuildContext context,
    MonthClose close, {
    required bool hidden,
  }) {
    final theme = Theme.of(context);
    final name = closeMonthName(close.period.month);
    final counted = (_at(0.4, 0.62) * 1000).round();
    String money(int minor) {
      final shown = minor * counted ~/ 1000;
      final text = Money(shown.abs(), Currency.hnl).format(locale: 'es_419');
      return masked(shown < 0 ? '-$text' : text, hidden: hidden);
    }

    Widget figure(String label, int minor, Color color) => Expanded(
      child: Column(
        children: [
          Text(label, style: theme.textTheme.bodySmall),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              money(minor),
              style: sora(18, FontWeight.w700).copyWith(
                color: color,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ],
      ),
    );

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _in(
          0.02,
          Text(
            close.running ? 'Así vas en $name' : 'Cierre de $name',
            textAlign: TextAlign.center,
            style: sora(30, FontWeight.w700, ls: -0.6),
          ),
        ),
        const SizedBox(height: 4),
        _in(
          0.06,
          Text(
            closeDates(close.period),
            style: theme.textTheme.bodyMedium?.copyWith(
              color: OrdoColors.textMuted,
            ),
          ),
        ),
        const SizedBox(height: 20),
        if (close.stars case final stars?)
          StarRating(
            stars,
            size: 46,
            progress: _at(0.12, 0.42, Curves.linear),
          ),
        const SizedBox(height: 10),
        _in(
          0.34,
          Text(
            closeVerdict(close),
            key: const Key('close.verdict'),
            textAlign: TextAlign.center,
            style: sora(17, FontWeight.w600),
          ),
        ),
        const SizedBox(height: 20),
        _in(
          0.4,
          GlassCard(
            child: Row(
              spacing: 12,
              children: [
                figure('Ingresó', close.income.minorUnits, OrdoColors.income),
                figure('Gastaste', close.expense.minorUnits, OrdoColors.text),
                figure(
                  close.saved.isNegative ? 'Faltó' : 'Guardaste',
                  close.saved.minorUnits,
                  close.saved.isNegative
                      ? OrdoColors.expense
                      : OrdoColors.accent,
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        for (final (i, (icon, text)) in closeConclusions(
          close,
          hidden: hidden,
        ).take(5).indexed)
          _in(
            0.54 + i * 0.05,
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(icon, size: 20, color: OrdoColors.accent),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(text, style: theme.textTheme.bodyMedium),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _actions(
    BuildContext context,
    MonthClose close,
    MonthClose? next, {
    required bool hidden,
  }) {
    final starts = next == null ? null : closeMonthName(next.period.month);
    final money = masked(
      next?.income.format(locale: 'es_419') ?? '',
      hidden: hidden,
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 8, 24, 20),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (next != null && !next.income.isZero) ...[
              Text(
                'Tienes $money para vivir $starts.',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyMedium,
              ),
              const SizedBox(height: 12),
            ],
            FilledButton(
              key: const Key('close.start'),
              onPressed: () => Navigator.of(context).pop(false),
              child: Text(starts == null ? 'Listo' : 'Empezar $starts'),
            ),
            const SizedBox(height: 4),
            TextButton(
              key: const Key('close.detail'),
              onPressed: () {
                ref.read(shownCloseProvider.notifier).show(close.period.month);
                Navigator.of(context).pop(true);
              },
              child: const Text('Ver el detalle'),
            ),
          ],
        ),
      ),
    );
  }
}

/// Bits of paper thrown up from both sides that fall and fade out.
class _ConfettiPainter extends CustomPainter {
  _ConfettiPainter({required this.progress, required this.colors});

  static const _count = 110;

  final double progress;
  final List<Color> colors;

  @override
  void paint(Canvas canvas, Size size) {
    if (progress <= 0 || progress >= 1) return;
    // The same bits on every frame.
    final random = math.Random(11);
    final fade = progress < 0.7 ? 1.0 : (1 - progress) / 0.3;
    for (var i = 0; i < _count; i++) {
      final left = i.isEven;
      final speedX = (0.15 + random.nextDouble() * 0.75) * size.width;
      final speedY = (0.9 + random.nextDouble() * 1.1) * size.height;
      final spin = (random.nextDouble() - 0.5) * 24;
      final width = 6 + random.nextDouble() * 5;
      final height = 4 + random.nextDouble() * 9;
      final color = colors[random.nextInt(colors.length)];
      final x = left ? speedX * progress : size.width - speedX * progress;
      final y =
          size.height * 0.75 -
          speedY * progress +
          size.height * 1.9 * progress * progress;
      canvas
        ..save()
        ..translate(x, y)
        ..rotate(spin * progress)
        // Turns over as it falls.
        ..scale(1, math.cos(spin * progress * 1.7))
        ..drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(
              center: Offset.zero,
              width: width,
              height: height,
            ),
            const Radius.circular(2),
          ),
          Paint()..color = color.withValues(alpha: fade),
        )
        ..restore();
    }
  }

  @override
  bool shouldRepaint(_ConfettiPainter old) => old.progress != progress;
}
