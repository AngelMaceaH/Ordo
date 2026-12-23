import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ordo/app/theme.dart';
import 'package:ordo/app/ui/glass.dart';
import 'package:ordo/features/fitness/domain/mood_pattern.dart';
import 'package:ordo/features/fitness/presentation/fitness_providers.dart';
import 'package:ordo/features/planning/presentation/planning_providers.dart';

/// What goes with the user's better days. Worked out on the device; nothing
/// until there are enough days to tell.
class MoodPatternsCard extends ConsumerWidget {
  const MoodPatternsCard({super.key});

  static const int _most = 3;

  static String _oneDecimal(double v) => v.toStringAsFixed(1);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final patterns = moodPatterns(
      ref.watch(habitProgressProvider).value ?? const [],
      ref.watch(checkinsProvider).value ?? const [],
    );
    if (patterns.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: OrdoSpace.lg),
      child: GlassCard(
        key: const Key('progress.moodPatterns'),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const CardHeader('Qué va con tus mejores días'),
            const SizedBox(height: 8),
            RowGroup(
              children: [
                for (final p in patterns.take(_most))
                  ListRow(
                    leading: IconTile(
                      p.habit == null
                          ? Icons.bedtime_outlined
                          : categoryIcon(p.habit!.icon),
                    ),
                    title: p.habit == null
                        ? 'Te sientes mejor si duermes 7 h o más'
                        : 'Te sientes mejor los días con ${p.habit!.name}',
                    subtitle:
                        'Tu ánimo: ${_oneDecimal(p.withIt)} de 5, y '
                        '${_oneDecimal(p.without)} los demás días',
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
