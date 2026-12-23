import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:ordo/app/privacy.dart';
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
    this.amounts = false,
    super.key,
  });

  final String title;
  final String? subtitle;
  final PageAction? action;

  /// Views of the section, as (route, label), and which one this is.
  final List<(String, String)>? tabs;
  final String? current;

  /// Whether it shows money, and so the eye that hides it.
  final bool amounts;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final wide = MediaQuery.sizeOf(context).width >= wideLayout;
    final action = wide || (this.action?.onPhone ?? false) ? this.action : null;
    final subtitle = this.subtitle == null
        ? null
        : Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              this.subtitle!,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: OrdoColors.textMuted,
              ),
            ),
          );
    final header = wide
        ? Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [_Title(title), ?subtitle],
                ),
              ),
              if (amounts) const HideAmountsButton(),
              if (action != null) ...[
                const SizedBox(width: 16),
                FilledButton.icon(
                  key: action.key,
                  onPressed: action.onPressed,
                  icon: Icon(action.icon, size: 18),
                  label: Text(action.label),
                ),
              ],
            ],
          )
        : Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: _Title(title, shrinks: action != null || amounts),
                  ),
                  if (action != null) ...[
                    const SizedBox(width: 12),
                    _PhoneAction(action, title: title, amounts: amounts),
                  ],
                  if (amounts) const HideAmountsButton(),
                  const ChatButton(),
                ],
              ),
              // Under the buttons too, with the whole width.
              ?subtitle,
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

class _Title extends StatelessWidget {
  const _Title(this.title, {this.shrinks = false});

  final String title;

  /// Next to a button, a little smaller rather than cut in two.
  final bool shrinks;

  @override
  Widget build(BuildContext context) {
    final text = Text(title, style: Theme.of(context).textTheme.headlineMedium);
    return Semantics(
      header: true,
      child: shrinks
          ? FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: text,
            )
          : text,
    );
  }
}

/// The action beside the title on a phone; only its icon when the name would
/// not leave room for the title.
class _PhoneAction extends StatelessWidget {
  const _PhoneAction(
    this.action, {
    required this.title,
    required this.amounts,
  });

  final PageAction action;
  final String title;

  /// Whether the eye is there too.
  final bool amounts;

  /// What the button adds to its name (icon and paddings), the button of the
  /// chat, the gap and the margins of the page.
  static const double _button = 50;
  static const double _around = 48 + 12 + 40;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    final scaler = MediaQuery.textScalerOf(context);
    double width(String text, TextStyle? style) {
      final painter = TextPainter(
        text: TextSpan(text: text, style: style),
        textDirection: TextDirection.ltr,
        textScaler: scaler,
      )..layout();
      final width = painter.width;
      painter.dispose();
      return width;
    }

    final fits =
        width(title, theme.headlineMedium) * 0.85 +
            width(action.label, theme.labelLarge) +
            _button +
            _around +
            (amounts ? 48 : 0) <=
        MediaQuery.sizeOf(context).width;
    return fits
        ? FilledButton.icon(
            key: action.key,
            onPressed: action.onPressed,
            style: FilledButton.styleFrom(
              visualDensity: VisualDensity.compact,
              padding: const EdgeInsets.symmetric(horizontal: 12),
            ),
            icon: Icon(action.icon, size: 16),
            label: Text(action.label),
          )
        : IconButton.filled(
            key: action.key,
            tooltip: action.label,
            onPressed: action.onPressed,
            style: IconButton.styleFrom(
              backgroundColor: OrdoColors.accent,
              foregroundColor: OrdoColors.onAccent,
            ),
            icon: Icon(action.icon, size: 20),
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
