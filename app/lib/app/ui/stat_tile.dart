import 'package:flutter/material.dart';
import 'package:ordo/app/theme.dart';
import 'package:ordo/app/ui/glass.dart';

/// A figure with its label and a caption. Goes inside a [KpiGrid].
class StatTile extends StatelessWidget {
  const StatTile({
    required this.label,
    required this.value,
    required this.caption,
    this.valueColor,
    this.captionColor,
    super.key,
  });

  final String label;
  final String value;
  final String caption;
  final Color? valueColor;
  final Color? captionColor;

  @override
  Widget build(BuildContext context) {
    final small = Theme.of(context).textTheme.bodySmall;
    return MergeSemantics(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: small),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: sora(20, FontWeight.w600, ls: -0.4).copyWith(
                color: valueColor,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
          const SizedBox(height: 2),
          Text(caption, style: small?.copyWith(color: captionColor)),
        ],
      ),
    );
  }
}

/// Figures in one card: up to [maxPerRow] per row, two on phones.
class KpiGrid extends StatelessWidget {
  const KpiGrid({required this.tiles, this.maxPerRow = 4, super.key});

  final List<Widget> tiles;
  final int maxPerRow;

  @override
  Widget build(BuildContext context) => GlassCard(
    child: LayoutBuilder(
      builder: (_, c) {
        final fit = c.maxWidth >= 1800 && maxPerRow >= 8
            ? 8
            : c.maxWidth >= 860
            ? 4
            : (c.maxWidth >= 560 ? 3 : 2);
        // Four figures in rows of three would leave one alone.
        final perRow = fit == 3 && tiles.length == 4
            ? 2
            : fit == 3 && tiles.length == 8
            ? 4
            : (fit < maxPerRow ? fit : maxPerRow);
        const gap = OrdoSpace.sm;
        final width = (c.maxWidth - gap * (perRow - 1)) / perRow;
        return Wrap(
          spacing: gap,
          runSpacing: OrdoSpace.md,
          children: [for (final t in tiles) SizedBox(width: width, child: t)],
        );
      },
    ),
  );
}
