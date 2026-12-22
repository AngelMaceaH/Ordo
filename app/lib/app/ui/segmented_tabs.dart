import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:ordo/app/theme.dart';

/// A few options side by side, one selected. They share the width evenly and
/// the labels shrink before they get cut.
class SegmentedTabs<T> extends StatelessWidget {
  const SegmentedTabs({
    required this.options,
    required this.selected,
    required this.onSelected,
    this.maxWidth = 460,
    super.key,
  });

  final List<(T, String)> options;
  final T selected;
  final ValueChanged<T> onSelected;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    final inner = BorderRadius.circular(OrdoRadius.sm);
    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: maxWidth),
      child: Material(
        color: OrdoColors.glass,
        borderRadius: BorderRadius.circular(OrdoRadius.md),
        child: Padding(
          padding: const EdgeInsets.all(4),
          child: Row(
            children: [
              for (final (value, label) in options)
                Expanded(
                  // Long rows give each label the room it needs.
                  flex: options.length > 3 ? label.length + 3 : 1,
                  child: Semantics(
                    button: true,
                    selected: value == selected,
                    child: Material(
                      color: value == selected
                          ? OrdoColors.segment
                          : Colors.transparent,
                      borderRadius: inner,
                      child: InkWell(
                        borderRadius: inner,
                        onTap: () => onSelected(value),
                        child: Container(
                          height: 38,
                          alignment: Alignment.center,
                          padding: const EdgeInsets.symmetric(horizontal: 6),
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              label,
                              style: sora(13, FontWeight.w600).copyWith(
                                color: value == selected
                                    ? OrdoColors.text
                                    : OrdoColors.textMuted,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The views of a section (each one a route), under its title.
class SectionTabs extends StatelessWidget {
  const SectionTabs({required this.tabs, required this.current, super.key});

  /// (route, label)
  final List<(String, String)> tabs;
  final String current;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.centerLeft,
    child: SegmentedTabs<String>(
      options: tabs,
      selected: current,
      onSelected: (path) {
        if (path != current) context.go(path);
      },
    ),
  );
}
