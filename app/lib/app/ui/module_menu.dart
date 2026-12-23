import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:ordo/app/module.dart';
import 'package:ordo/app/theme.dart';
import 'package:ordo/app/ui/motion.dart';
import 'package:ordo/app/ui/ordo_logo.dart';
import 'package:ordo/features/auth/domain/session_status.dart';

/// Says which module is open on a phone; opens the menu to change it.
class ModuleMenuButton extends StatelessWidget {
  const ModuleMenuButton({required this.current, super.key});

  final AppModule current;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: 'Abrir el menú. Estás en ${current.label}',
    excludeSemantics: true,
    child: InkWell(
      key: const Key('shell.menu'),
      borderRadius: BorderRadius.circular(OrdoRadius.md),
      onTap: () => unawaited(showModuleMenu(context, current)),
      child: SizedBox(
        height: 48,
        child: Row(
          children: [
            Icon(Icons.menu, size: 24, color: OrdoColors.text),
            const SizedBox(width: 14),
            Icon(current.icon, size: 18, color: OrdoColors.accent),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                current.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: sora(
                  14,
                  FontWeight.w600,
                ).copyWith(color: OrdoColors.accent),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// The menu over the whole screen. It hides on choosing, with its button or
/// with the system's back.
Future<void> showModuleMenu(BuildContext context, AppModule current) {
  final theme = Theme.of(context);
  final router = GoRouter.of(context);
  return showGeneralDialog<void>(
    context: context,
    barrierColor: Colors.transparent,
    transitionDuration: motion(context, 380),
    pageBuilder: (_, _, _) => Theme(
      data: theme,
      child: _ModuleMenu(current: current, onGo: router.go),
    ),
    transitionBuilder: (_, animation, _, child) => ClipPath(
      clipper: _Reveal(
        CurvedAnimation(
          parent: animation,
          curve: Curves.easeOutCubic,
          reverseCurve: Curves.easeInCubic,
        ),
      ),
      child: child,
    ),
  );
}

/// A circle that grows from the button to the whole screen.
class _Reveal extends CustomClipper<Path> {
  _Reveal(this.animation) : super(reclip: animation);

  final Animation<double> animation;

  @override
  Path getClip(Size size) => Path()
    ..addOval(
      Rect.fromCircle(
        center: const Offset(32, 48),
        radius:
            math.sqrt(size.width * size.width + size.height * size.height) *
            animation.value,
      ),
    );

  @override
  bool shouldReclip(_Reveal old) => old.animation != animation;
}

class _ModuleMenu extends StatelessWidget {
  const _ModuleMenu({required this.current, required this.onGo});

  final AppModule current;
  final ValueChanged<String> onGo;

  @override
  Widget build(BuildContext context) {
    void go(String route) {
      Navigator.of(context).pop();
      onGo(route);
    }

    return Material(
      key: const Key('module.menu'),
      color: OrdoColors.night,
      child: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 8, 8),
              child: Row(
                children: [
                  const OrdoLockup(size: 28),
                  const Spacer(),
                  IconButton(
                    key: const Key('module.menu.close'),
                    tooltip: 'Cerrar el menú',
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),
            // Scrolls: there will be more modules.
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
                children: [
                  for (final (i, m) in AppModule.values.indexed)
                    FadeSlideIn.nth(
                      i + 2,
                      child: Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: _ModuleCard(
                          module: m,
                          selected: m == current,
                          onTap: () => go(m.home),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            Divider(height: 1, color: OrdoColors.glassBorder),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: Row(
                children: [
                  Expanded(
                    child: TextButton.icon(
                      key: const Key('module.menu.chat'),
                      onPressed: () => go(AppRoutes.advisor),
                      icon: const Icon(Icons.chat_bubble_outline, size: 20),
                      label: const Text('Chat'),
                    ),
                  ),
                  Expanded(
                    child: TextButton.icon(
                      key: const Key('module.menu.settings'),
                      onPressed: () => go(AppRoutes.settings),
                      icon: const Icon(Icons.settings_outlined, size: 20),
                      label: const FittedBox(child: Text('Configuración')),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A module in its own color.
class _ModuleCard extends StatelessWidget {
  const _ModuleCard({
    required this.module,
    required this.selected,
    required this.onTap,
  });

  final AppModule module;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = OrdoColors.palette.of(module).indigoLight;
    final radius = BorderRadius.circular(OrdoRadius.lg);
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: Color.alphaBlend(
          color.withValues(alpha: selected ? 0.16 : 0.05),
          OrdoColors.card,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: radius,
          side: BorderSide(
            color: selected
                ? color.withValues(alpha: 0.6)
                : OrdoColors.glassBorder,
          ),
        ),
        child: InkWell(
          key: Key('module.${module.name}'),
          borderRadius: radius,
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Row(
              children: [
                Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(OrdoRadius.md),
                  ),
                  child: Icon(module.icon, size: 26, color: color),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        module.label,
                        style: sora(17, FontWeight.w700, ls: -0.3),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        module.about,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                if (selected) ...[
                  const SizedBox(width: 8),
                  Icon(Icons.check_circle, size: 22, color: color),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
