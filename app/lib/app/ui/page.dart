import 'package:flutter/material.dart';
import 'package:ordo/app/shell.dart';
import 'package:ordo/app/theme.dart';
import 'package:ordo/app/ui/motion.dart';

/// Main action of a page: a button next to the title (smaller on phones,
/// where the bottom bar's "+" already floats).
class PageAction {
  const PageAction({
    required this.label,
    required this.icon,
    required this.onPressed,
    this.key,
  });

  final String label;
  final IconData icon;
  final VoidCallback onPressed;
  final Key? key;
}

/// Layout of a signed-in screen: big title, optional subtitle and action,
/// then [children] entering with a stagger.
class ShellPage extends StatelessWidget {
  const ShellPage({
    required this.title,
    required this.children,
    this.subtitle,
    this.action,
    super.key,
  });

  final String title;
  final String? subtitle;
  final PageAction? action;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final wide = MediaQuery.sizeOf(context).width >= wideLayout;
    final action = this.action;
    final header = Row(
      crossAxisAlignment: wide
          ? CrossAxisAlignment.end
          : CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: wide
                    ? theme.textTheme.displaySmall
                    : theme.textTheme.headlineLarge,
              ),
              if (subtitle != null) ...[
                const SizedBox(height: 6),
                Text(
                  subtitle!,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: OrdoColors.textMuted,
                  ),
                ),
              ],
            ],
          ),
        ),
        if (action != null && wide) ...[
          const SizedBox(width: 16),
          FilledButton.icon(
            key: action.key,
            onPressed: action.onPressed,
            icon: Icon(action.icon, size: 18),
            label: Text(action.label),
          ),
        ] else if (action != null) ...[
          const SizedBox(width: 12),
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: FilledButton.tonalIcon(
              key: action.key,
              onPressed: action.onPressed,
              style: FilledButton.styleFrom(
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.symmetric(horizontal: 12),
              ),
              icon: Icon(action.icon, size: 16),
              label: Text(action.label),
            ),
          ),
        ],
      ],
    );
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: EdgeInsets.fromLTRB(
            wide ? 28 : 16,
            wide ? 28 : 12,
            wide ? 28 : 16,
            wide ? 32 : 120,
          ),
          children: [
            FadeSlideIn(child: header),
            const SizedBox(height: 24),
            for (final (i, c) in children.indexed)
              FadeSlideIn.nth(i + 1, child: c),
          ],
        ),
      ),
    );
  }
}

/// Lays [items] out in as many columns as fit [minWidth], filling columns
/// in turn (cards of different heights stay compact). With [weights] (an
/// estimate of each item's height, in any unit) each item goes to the
/// shortest column instead, so the columns end close to level.
class ResponsiveColumns extends StatelessWidget {
  const ResponsiveColumns({
    required this.items,
    this.weights,
    this.minWidth = 340,
    this.gap = 16,
    super.key,
  }) : assert(
         weights == null || weights.length == items.length,
         'one weight per item',
       );

  final List<Widget> items;
  final List<double>? weights;
  final double minWidth;
  final double gap;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (_, c) {
      final n = (c.maxWidth / minWidth).floor().clamp(1, 3);
      final columns = List.generate(n, (_) => <Widget>[]);
      final heights = List<double>.filled(n, 0);
      for (final (i, w) in items.indexed) {
        var c = i % n;
        if (weights case final ws?) {
          // Shortest column; ties go left to right.
          c = heights.indexOf(heights.reduce((a, b) => a < b ? a : b));
          heights[c] += ws[i];
        }
        final col = columns[c];
        if (col.isNotEmpty) col.add(SizedBox(height: gap));
        col.add(FadeSlideIn.nth(i, child: w));
      }
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final (i, col) in columns.indexed) ...[
            if (i > 0) SizedBox(width: gap),
            Expanded(child: Column(children: col)),
          ],
        ],
      );
    },
  );
}
