import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ordo/features/finance/presentation/finance_providers.dart';
import 'package:ordo/features/gamification/domain/user_stats.dart';

/// Tells the XP just earned, on any page.
class XpWatcher extends ConsumerWidget {
  const XpWatcher({required this.child, super.key});

  final Widget child;

  static void _celebrate(
    BuildContext context,
    UserStats? previous,
    UserStats next,
  ) {
    if (previous == null || next.totalXp <= previous.totalXp) return;
    final gained = next.totalXp - previous.totalXp;
    final levelUp = next.progress.level > previous.progress.level;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          levelUp
              ? '¡Subiste a nivel ${next.progress.level}! +$gained XP'
              : '+$gained XP',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.listen(
      userStatsProvider,
      (prev, next) => next.whenData((s) => _celebrate(context, prev?.value, s)),
    );
    return child;
  }
}
