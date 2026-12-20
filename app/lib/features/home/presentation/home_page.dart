import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ordo/features/auth/presentation/session_providers.dart';
import 'package:ordo/features/gamification/domain/level_curve.dart';

/// Placeholder shell until the finance and gamification features land.
class HomePage extends ConsumerWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(profileProvider).value;
    final progress = LevelCurve.progressFor(0);
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Ordo'),
        actions: [
          IconButton(
            tooltip: 'Cerrar sesión',
            icon: const Icon(Icons.logout),
            onPressed: () => ref.read(authRepositoryProvider).signOut(),
          ),
        ],
      ),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (profile != null)
                Text(
                  'Hola, ${profile.displayName}',
                  style: theme.textTheme.titleLarge,
                ),
              const SizedBox(height: 16),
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
