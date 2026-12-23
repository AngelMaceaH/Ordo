import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:ordo/app/module.dart';
import 'package:ordo/app/theme.dart';

/// How the modules are laid out in the menu.
enum SwitcherShape {
  /// Side by side, each with its icon over the name (phones).
  strip,

  /// One under the other, with icon and name (side bar).
  rows,

  /// Only icons, one under the other (narrow side bar).
  icons,
}

/// Goes from one module to another. Always in sight, each in its color.
class ModuleSwitcher extends StatelessWidget {
  const ModuleSwitcher({required this.current, required this.shape, super.key});

  final AppModule current;
  final SwitcherShape shape;

  @override
  Widget build(BuildContext context) {
    final items = [
      for (final m in AppModule.values)
        _Item(module: m, selected: m == current, shape: shape),
    ];
    if (shape != SwitcherShape.strip) {
      return Column(
        children: [
          for (final i in items)
            Padding(padding: const EdgeInsets.only(bottom: 4), child: i),
        ],
      );
    }
    return Row(
      children: [
        for (final (n, i) in items.indexed) ...[
          if (n > 0) const SizedBox(width: 6),
          Expanded(child: i),
        ],
      ],
    );
  }
}

class _Item extends StatelessWidget {
  const _Item({
    required this.module,
    required this.selected,
    required this.shape,
  });

  final AppModule module;
  final bool selected;
  final SwitcherShape shape;

  @override
  Widget build(BuildContext context) {
    final color = OrdoColors.palette.of(module).indigoLight;
    final radius = BorderRadius.circular(OrdoRadius.md);
    final icon = Icon(module.icon, size: 19, color: color);
    final label = Flexible(
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          // A name of two words takes two lines where it is narrow.
          shape == SwitcherShape.strip
              ? module.label.replaceAll(' ', '\n')
              : module.label,
          textAlign: TextAlign.center,
          semanticsLabel: module.label,
          style: sora(
            shape == SwitcherShape.strip ? 12 : 13,
            selected ? FontWeight.w700 : FontWeight.w500,
          ).copyWith(color: selected ? color : OrdoColors.textMuted),
        ),
      ),
    );
    final item = Semantics(
      button: true,
      selected: selected,
      label: shape == SwitcherShape.icons ? module.label : null,
      child: Material(
        color: selected
            ? Color.alphaBlend(color.withValues(alpha: 0.14), OrdoColors.card)
            : OrdoColors.card,
        shape: RoundedRectangleBorder(
          borderRadius: radius,
          side: BorderSide(
            color: selected
                ? color.withValues(alpha: 0.55)
                : OrdoColors.glassBorder,
          ),
        ),
        child: InkWell(
          key: Key('module.${module.name}'),
          borderRadius: radius,
          onTap: () => context.go(module.home),
          child: Container(
            height: shape == SwitcherShape.strip ? 66 : 44,
            padding: EdgeInsets.symmetric(
              horizontal: shape == SwitcherShape.rows ? 12 : 6,
            ),
            alignment: Alignment.center,
            child: switch (shape) {
              SwitcherShape.icons => icon,
              SwitcherShape.rows => Row(
                children: [icon, const SizedBox(width: 10), label],
              ),
              SwitcherShape.strip => Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [icon, const SizedBox(height: 2), label],
              ),
            },
          ),
        ),
      ),
    );
    return shape == SwitcherShape.icons
        ? Tooltip(
            message: module.label,
            excludeFromSemantics: true,
            child: item,
          )
        : item;
  }
}
