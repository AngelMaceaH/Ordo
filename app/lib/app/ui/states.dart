import 'dart:async';

import 'package:flutter/material.dart';
import 'package:ordo/app/theme.dart';
import 'package:ordo/app/ui/glass.dart';

/// Placeholder block in the shape of what is loading.
class Skeleton extends StatelessWidget {
  const Skeleton({this.width, this.height = 14, this.radius, super.key});

  const Skeleton.circle(double size, {super.key})
    : width = size,
      height = size,
      radius = size;

  final double? width;
  final double height;
  final double? radius;

  @override
  Widget build(BuildContext context) => Container(
    width: width,
    height: height,
    decoration: BoxDecoration(
      color: OrdoColors.skeleton,
      borderRadius: BorderRadius.circular(radius ?? OrdoRadius.sm),
    ),
  );
}

/// Soft pulse over the [Skeleton]s in [child]; still when the system asks
/// for less motion. Screen readers hear "Cargando" once.
class SkeletonPulse extends StatefulWidget {
  const SkeletonPulse({required this.child, super.key});

  final Widget child;

  @override
  State<SkeletonPulse> createState() => _SkeletonPulseState();
}

class _SkeletonPulseState extends State<SkeletonPulse>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _c.stop();
    } else {
      unawaited(_c.repeat(reverse: true));
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Cargando',
    child: ExcludeSemantics(
      child: FadeTransition(
        opacity: Tween<double>(begin: 1, end: 0.45).animate(_c),
        child: widget.child,
      ),
    ),
  );
}

/// Rows loading: a circle, two lines and an amount each.
class SkeletonList extends StatelessWidget {
  const SkeletonList({this.rows = 4, super.key});

  final int rows;

  @override
  Widget build(BuildContext context) => SkeletonPulse(
    child: Column(
      children: [
        for (var i = 0; i < rows; i++)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 12),
            child: Row(
              children: [
                Skeleton.circle(38),
                SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Skeleton(width: 140),
                      SizedBox(height: 8),
                      Skeleton(width: 90, height: 10),
                    ],
                  ),
                ),
                Skeleton(width: 72),
              ],
            ),
          ),
      ],
    ),
  );
}

/// What a list or a page shows when there is nothing in it or it failed.
class StateView extends StatelessWidget {
  const StateView.empty({
    required this.title,
    this.detail,
    this.icon = Icons.inbox_outlined,
    this.actionLabel,
    this.onAction,
    super.key,
  }) : _failed = false;

  /// Failure with a way to try again.
  const StateView.error({
    required this.title,
    required VoidCallback onRetry,
    this.detail,
    super.key,
  }) : _failed = true,
       icon = Icons.error_outline,
       actionLabel = 'Reintentar',
       onAction = onRetry;

  final bool _failed;
  final String title;
  final String? detail;
  final IconData icon;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: OrdoSpace.lg),
        child: Column(
          children: [
            IconTile(icon, color: _failed ? OrdoColors.expense : null),
            const SizedBox(height: 12),
            Text(title, textAlign: TextAlign.center, style: theme.titleSmall),
            if (detail != null) ...[
              const SizedBox(height: 4),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 360),
                child: Text(
                  detail!,
                  textAlign: TextAlign.center,
                  style: theme.bodySmall,
                ),
              ),
            ],
            if (onAction != null) ...[
              const SizedBox(height: 8),
              TextButton(onPressed: onAction, child: Text(actionLabel!)),
            ],
          ],
        ),
      ),
    );
  }
}
