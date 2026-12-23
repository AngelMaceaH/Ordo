import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:ordo/app/module.dart';
import 'package:ordo/app/theme.dart';

/// Goes from one module to another in the side bar, each in its color.
/// Phones have a menu instead.
class ModuleSwitcher extends StatelessWidget {
  const ModuleSwitcher({required this.current, required this.full, super.key});

  final AppModule current;

  /// With names; otherwise only icons.
  final bool full;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      for (final m in AppModule.values)
        Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: _Item(module: m, selected: m == current, full: full),
        ),
    ],
  );
}

class _Item extends StatelessWidget {
  const _Item({
    required this.module,
    required this.selected,
    required this.full,
  });

  final AppModule module;
  final bool selected;
  final bool full;

  @override
  Widget build(BuildContext context) {
    final color = OrdoColors.palette.of(module).indigoLight;
    final radius = BorderRadius.circular(OrdoRadius.md);
    final icon = Icon(module.icon, size: 19, color: color);
    final item = Semantics(
      button: true,
      selected: selected,
      label: full ? null : module.label,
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
            height: 44,
            padding: EdgeInsets.symmetric(horizontal: full ? 12 : 6),
            alignment: Alignment.center,
            child: full
                ? Row(
                    children: [
                      icon,
                      const SizedBox(width: 10),
                      Flexible(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            module.label,
                            style:
                                sora(
                                  13,
                                  selected ? FontWeight.w700 : FontWeight.w500,
                                ).copyWith(
                                  color: selected
                                      ? color
                                      : OrdoColors.textMuted,
                                ),
                          ),
                        ),
                      ),
                    ],
                  )
                : icon,
          ),
        ),
      ),
    );
    return full
        ? item
        : Tooltip(
            message: module.label,
            excludeFromSemantics: true,
            child: item,
          );
  }
}
