import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:ordo/app/privacy.dart';
import 'package:ordo/app/theme.dart';
import 'package:ordo/app/ui/glass.dart';
import 'package:ordo/app/ui/motion.dart';
import 'package:ordo/core/money/money.dart';
import 'package:ordo/features/finance/domain/account_portfolio.dart';

List<Color> get _palette => [
  OrdoColors.mint,
  OrdoColors.indigoLight,
  OrdoColors.lavender,
  OrdoColors.peach,
  OrdoColors.warning,
  OrdoColors.sky,
  OrdoColors.expense,
];

String _money(BuildContext context, int minor, Currency c) =>
    moneyText(context, Money(minor, c));

String _percent(int part, int whole) =>
    whole == 0 ? '0%' : '${(part * 100 / whole).round()}%';

/// Donut of the assets per institution, with a legend.
class WhereYourMoneyCard extends StatelessWidget {
  const WhereYourMoneyCard({required this.portfolio, super.key});

  final Portfolio portfolio;

  @override
  Widget build(BuildContext context) {
    final p = portfolio;
    final rows = [
      for (final (i, (name, minor)) in p.assetsByInstitution.indexed)
        (
          name.isEmpty ? 'Efectivo' : name,
          minor,
          _palette[i % _palette.length],
        ),
    ];
    final donut = _Donut(
      segments: [for (final r in rows) (r.$2.toDouble(), r.$3)],
      center: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('Tienes', style: Theme.of(context).textTheme.bodySmall),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 22),
            child: FittedBox(
              child: Text(
                _money(context, p.assets, p.currency),
                style: sora(16, FontWeight.w700),
              ),
            ),
          ),
        ],
      ),
    );
    final legend = Column(
      children: [
        for (final (name, minor, color) in rows)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 5),
            child: _LegendRow(
              color: color,
              label: name,
              value: _money(context, minor, p.currency),
              share: _percent(minor, p.assets),
            ),
          ),
      ],
    );
    return GlassCard(
      key: const Key('accounts.where'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const CardHeader('Dónde está tu dinero'),
          const SizedBox(height: 16),
          if (rows.isEmpty)
            const Text('Agrega el saldo de tus cuentas para verlo aquí.')
          else
            LayoutBuilder(
              builder: (_, c) => c.maxWidth < 360
                  ? Column(
                      children: [donut, const SizedBox(height: 16), legend],
                    )
                  : Row(
                      children: [
                        donut,
                        const SizedBox(width: 20),
                        Expanded(child: legend),
                      ],
                    ),
            ),
        ],
      ),
    );
  }
}

/// What the user has (to spend, saved) against what they owe
/// (cards, loans), as two bars on the same scale.
class CompositionCard extends StatelessWidget {
  const CompositionCard({required this.portfolio, super.key});

  final Portfolio portfolio;

  static Map<Holding, Color> get _colors => {
    Holding.available: OrdoColors.mint,
    Holding.savings: OrdoColors.indigoLight,
    Holding.cards: OrdoColors.expense,
    Holding.loans: OrdoColors.peach,
  };

  static const Map<Holding, String> _labels = {
    Holding.available: 'Para gastar',
    Holding.savings: 'Ahorro',
    Holding.cards: 'Tarjetas',
    Holding.loans: 'Préstamos',
  };

  @override
  Widget build(BuildContext context) {
    final p = portfolio;
    final scale = math.max(p.assets, p.debts);
    final assets = [
      for (final h in Holding.values)
        if (!h.isDebt && !h.isLocked) h,
    ];
    final debts = [
      for (final h in Holding.values)
        if (h.isDebt) h,
    ];
    Widget bar(String title, int total, List<Holding> parts, Color color) =>
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(title, style: sora(13, FontWeight.w600)),
                ),
                Text(
                  _money(context, total, p.currency),
                  style: sora(13, FontWeight.w700).copyWith(color: color),
                ),
              ],
            ),
            const SizedBox(height: 8),
            _StackedBar(
              fraction: scale == 0 ? 0 : total / scale,
              segments: [
                for (final h in parts)
                  if (p.of(h) > 0) (p.of(h).toDouble(), _colors[h]!),
              ],
            ),
          ],
        );

    return GlassCard(
      key: const Key('accounts.composition'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const CardHeader('Tienes vs. debes'),
          const SizedBox(height: 16),
          bar('Tienes', p.assets, assets, OrdoColors.income),
          const SizedBox(height: 14),
          bar('Debes', p.debts, debts, OrdoColors.expense),
          const SizedBox(height: 14),
          for (final h in Holding.values)
            if (!h.isLocked && p.of(h) > 0)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: _LegendRow(
                  color: _colors[h]!,
                  label: _labels[h]!,
                  value: _money(context, p.of(h), p.currency),
                  share: _percent(p.of(h), h.isDebt ? p.debts : p.assets),
                ),
              ),
          if (p.of(Holding.contributions) > 0) ...[
            const Divider(height: 24),
            Row(
              children: [
                Icon(
                  Icons.lock_outline,
                  size: 16,
                  color: OrdoColors.textMuted,
                ),
                const SizedBox(width: OrdoSpace.xs),
                Expanded(
                  child: Text(
                    'Aportaciones bloqueadas, no se suman',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
                const SizedBox(width: OrdoSpace.xs),
                Text(
                  _money(context, p.of(Holding.contributions), p.currency),
                  style: sora(13, FontWeight.w700),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _LegendRow extends StatelessWidget {
  const _LegendRow({
    required this.color,
    required this.label,
    required this.value,
    required this.share,
  });

  final Color color;
  final String label;
  final String value;
  final String share;

  @override
  Widget build(BuildContext context) {
    final small = Theme.of(context).textTheme.bodySmall;
    return Row(
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: sora(13, FontWeight.w600),
          ),
        ),
        RowEnd(child: Text(value, style: sora(13, FontWeight.w700))),
        SizedBox(
          width: 44,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerRight,
            child: Text(share, style: small),
          ),
        ),
      ],
    );
  }
}

/// A horizontal bar [fraction] of the available width, split in [segments]
/// proportional to their values. Grows in on first show.
class _StackedBar extends StatelessWidget {
  const _StackedBar({required this.fraction, required this.segments});

  final double fraction;
  final List<(double, Color)> segments;

  @override
  Widget build(BuildContext context) => Container(
    height: 14,
    decoration: BoxDecoration(
      color: OrdoColors.glass,
      borderRadius: BorderRadius.circular(7),
    ),
    alignment: Alignment.centerLeft,
    child: TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: fraction.clamp(0, 1)),
      duration: motion(context, 700),
      curve: Curves.easeOutCubic,
      builder: (_, f, _) => FractionallySizedBox(
        widthFactor: f,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(7),
          child: Row(
            // Boxes without content would have no height.
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (i, (v, color)) in segments.indexed) ...[
                if (i > 0) const SizedBox(width: 2),
                Expanded(
                  // Flex needs whole numbers; per-mille keeps small parts.
                  flex: math.max(1, (v * 1000 / _total).round()),
                  child: ColoredBox(color: color),
                ),
              ],
            ],
          ),
        ),
      ),
    ),
  );

  double get _total => segments.fold(0, (sum, s) => sum + s.$1);
}

/// A ring split in [segments] proportional to their values, drawn in from
/// the top on first show, with [center] inside.
class _Donut extends StatelessWidget {
  const _Donut({
    required this.segments,
    required this.center,
  });

  final List<(double, Color)> segments;
  final Widget center;
  static const size = 150.0;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: 0, end: 1),
    duration: motion(context, 700),
    curve: Curves.easeOutCubic,
    builder: (_, t, child) => CustomPaint(
      painter: _DonutPainter(segments: segments, progress: t),
      child: SizedBox.square(
        dimension: size,
        child: Center(child: child),
      ),
    ),
    child: center,
  );
}

class _DonutPainter extends CustomPainter {
  const _DonutPainter({required this.segments, required this.progress});

  final List<(double, Color)> segments;
  final double progress;

  static const _stroke = 16.0;
  static const _gap = 0.05; // radians between segments

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final r = (size.shortestSide - _stroke) / 2;
    final rect = Rect.fromCircle(center: center, radius: r);
    canvas.drawCircle(
      center,
      r,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = _stroke
        ..color = OrdoColors.glass,
    );
    final total = segments.fold<double>(0, (sum, s) => sum + s.$1);
    if (total <= 0) return;
    final gap = segments.length > 1 ? _gap : 0.0;
    var start = -math.pi / 2;
    for (final (v, color) in segments) {
      final sweep = 2 * math.pi * v / total * progress;
      final drawn = sweep - gap;
      if (drawn > 0.001) {
        canvas.drawArc(
          rect,
          start + gap / 2,
          drawn,
          false,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = _stroke
            ..strokeCap = StrokeCap.butt
            ..color = color,
        );
      }
      start += sweep;
    }
  }

  @override
  bool shouldRepaint(_DonutPainter old) =>
      old.progress != progress || old.segments != segments;
}
