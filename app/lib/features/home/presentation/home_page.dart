import 'package:flutter/material.dart';
import 'package:ordo/features/gamification/domain/level_curve.dart';

/// Placeholder shell until the finance and gamification features land.
class HomePage extends StatelessWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context) {
    final progress = LevelCurve.progressFor(0);
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Ordo')),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Nivel ${progress.level}',
                style: theme.textTheme.headlineMedium,
              ),
              const SizedBox(height: 12),
              LinearProgressIndicator(value: progress.fraction),
              const SizedBox(height: 8),
              Text('${progress.xpIntoLevel} / ${progress.xpForLevel} XP'),
            ],
          ),
        ),
      ),
    );
  }
}
