import 'package:flutter/material.dart';
import 'package:ordo/app/shell.dart';
import 'package:ordo/app/theme.dart';

/// A name, its amount and a thin bar with its [share] (0-1).
class SpendRow extends StatelessWidget {
  const SpendRow({
    required this.label,
    required this.amount,
    required this.share,
    this.detail,
    this.detailLast = false,
    this.color,
    super.key,
  });

  final String label;
  final String amount;
  final double share;
  final String? detail;

  /// The detail goes after the amount ("L200 de L500") instead of before.
  final bool detailLast;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    // Phones: under the name, which needs the width.
    final below = !detailLast && MediaQuery.sizeOf(context).width < wideLayout;
    final parts = [
      if (detail != null && !below) Text(detail!, style: theme.bodySmall),
      Text(amount, style: sora(14, FontWeight.w600)),
    ];
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 9),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.titleSmall,
                    ),
                    if (below && (detail ?? '').isNotEmpty)
                      Text(detail!, style: theme.bodySmall),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Wrap(
                spacing: detailLast ? 5 : 10,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: detailLast ? parts.reversed.toList() : parts,
              ),
            ],
          ),
          const SizedBox(height: 7),
          ClipRRect(
            borderRadius: BorderRadius.circular(OrdoRadius.full),
            child: ExcludeSemantics(
              child: LinearProgressIndicator(
                value: share.clamp(0, 1),
                minHeight: 4,
                color: color,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
