import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:ordo/app/shell.dart';
import 'package:ordo/app/theme.dart';
import 'package:ordo/app/ui/motion.dart';
import 'package:ordo/app/ui/segmented_tabs.dart';
import 'package:ordo/features/auth/domain/session_status.dart';

/// Main action of a page: a button next to the title (smaller on phones,
/// where the bottom bar's "+" already floats).
class PageAction {
  const PageAction({
    required this.label,
    required this.icon,
    required this.onPressed,
    this.key,
    this.onPhone = true,
  });

  /// False when the bottom bar's "+" already does it.
  final bool onPhone;
  final String label;
  final IconData icon;
  final VoidCallback onPressed;
  final Key? key;
}

/// Opens the chat from a phone's page; bigger screens have it in the side bar.
class ChatButton extends StatelessWidget {
  const ChatButton({super.key});

  @override
  Widget build(BuildContext context) => IconButton(
    key: const Key('page.chat'),
    tooltip: 'Chat',
    icon: const Icon(Icons.chat_bubble_outline),
    onPressed: () => context.go(AppRoutes.advisor),
  );
}

/// Layout of a signed-in screen: title, optional subtitle, action and the
/// section's tabs, then [children] entering with a stagger.
class ShellPage extends StatelessWidget {
  const ShellPage({
    required this.title,
    required this.children,
    this.subtitle,
    this.action,
    this.tabs,
    this.current,
    super.key,
  });

  final String title;
  final String? subtitle;
  final PageAction? action;

  /// Views of the section, as (route, label), and which one this is.
  final List<(String, String)>? tabs;
  final String? current;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final wide = MediaQuery.sizeOf(context).width >= wideLayout;
    final action = wide || (this.action?.onPhone ?? false) ? this.action : null;
    final header = Row(
      crossAxisAlignment: wide
          ? CrossAxisAlignment.center
          : CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Semantics(
                header: true,
                // Next to a button, smaller rather than cut in two.
                child: action == null
                    ? Text(title, style: theme.textTheme.headlineMedium)
                    : FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          title,
                          style: theme.textTheme.headlineMedium,
                        ),
                      ),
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
            padding: EdgeInsets.zero,
            child: FilledButton.icon(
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
        if (!wide) const ChatButton(),
      ],
    );
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: EdgeInsets.fromLTRB(
            wide ? OrdoSpace.lg : 20,
            wide ? OrdoSpace.lg : OrdoSpace.sm,
            wide ? OrdoSpace.lg : 20,
            OrdoSpace.lg,
          ),
          children: [
            FadeSlideIn(child: header),
            if (tabs != null) ...[
              const SizedBox(height: OrdoSpace.sm),
              SectionTabs(tabs: tabs!, current: current!),
            ],
            const SizedBox(height: OrdoSpace.md),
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
    this.maxColumns = 3,
    this.gap = 16,
    super.key,
  }) : assert(
         weights == null || weights.length == items.length,
         'one weight per item',
       );

  final List<Widget> items;
  final List<double>? weights;
  final double minWidth;
  final int maxColumns;
  final double gap;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (_, c) {
      // Two cards fill the width instead of leaving a third column empty; one
      // alone keeps the size of a column.
      final most = items.length == 2 ? 2 : maxColumns;
      final n = (c.maxWidth / minWidth).floor().clamp(1, most);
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
