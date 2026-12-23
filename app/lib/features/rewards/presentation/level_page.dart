import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ordo/app/module.dart';
import 'package:ordo/app/theme.dart';
import 'package:ordo/app/ui/glass.dart';
import 'package:ordo/app/ui/page.dart';
import 'package:ordo/app/ui/stat_tile.dart';
import 'package:ordo/app/ui/states.dart';
import 'package:ordo/features/finance/presentation/finance_providers.dart';
import 'package:ordo/features/gamification/domain/user_stats.dart';
import 'package:ordo/features/gamification/presentation/level_avatar.dart';
import 'package:ordo/features/rewards/domain/reward.dart';
import 'package:ordo/features/rewards/presentation/reward_providers.dart';
import 'package:ordo/features/rewards/presentation/rewards_page.dart';

/// The level and where the XP comes from.
class LevelPage extends ConsumerWidget {
  const LevelPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final stats = ref.watch(userStatsProvider).value ?? UserStats.empty;
    return ShellPage(
      title: 'Nivel',
      children: [
        const LevelCard(),
        const SizedBox(height: OrdoSpace.sm),
        KpiGrid(
          maxPerRow: 3,
          tiles: [
            StatTile(
              label: 'XP ganado',
              value: xpText(stats.totalXp),
              caption: 'desde que empezaste',
            ),
            StatTile(
              label: 'XP canjeado',
              value: xpText(stats.spentXp),
              caption: 'en recompensas',
            ),
            StatTile(
              label: 'Para canjear',
              value: xpText(stats.balance),
              caption: 'disponible',
            ),
          ],
        ),
        const SizedBox(height: OrdoSpace.md),
        const ResponsiveColumns(
          minWidth: 420,
          maxColumns: 2,
          items: [_ThisMonth(), _Rules()],
        ),
      ],
    );
  }
}

AppModule _moduleOf(XpSource source) =>
    source == XpSource.finance ? AppModule.finance : AppModule.fitness;

class _ThisMonth extends ConsumerWidget {
  const _ThisMonth();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final loaded = ref.watch(xpThisMonthProvider);
    final sources = loaded.value;
    final theme = Theme.of(context).textTheme;
    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const CardHeader('XP de este mes'),
          const SizedBox(height: 12),
          if (loaded.hasError)
            StateView.error(
              title: 'Sin conexión',
              detail: 'Este detalle se consulta en línea.',
              onRetry: () => ref.invalidate(xpThisMonthProvider),
            )
          else if (sources == null)
            const SkeletonList(rows: 2)
          else if (sources.isEmpty)
            const StateView.empty(
              icon: Icons.emoji_events_outlined,
              title: 'Aún no ganas XP este mes',
            )
          else
            for (final (source, xp) in sources) ...[
              Row(
                children: [
                  Expanded(child: Text(source.label, style: theme.bodyMedium)),
                  Text(xpText(xp), style: theme.titleSmall),
                ],
              ),
              const SizedBox(height: 6),
              ClipRRect(
                borderRadius: BorderRadius.circular(OrdoRadius.full),
                child: LinearProgressIndicator(
                  value: xp / sources.first.$2,
                  minHeight: 6,
                  color: OrdoColors.palette.of(_moduleOf(source)).indigoLight,
                ),
              ),
              const SizedBox(height: 14),
            ],
        ],
      ),
    );
  }
}

/// The rules, as the server applies them.
class _Rules extends StatelessWidget {
  const _Rules();

  static const Map<AppModule, List<(String, String)>> _rules = {
    AppModule.finance: [
      ('Registrar un ingreso', '10'),
      ('Depositar en ahorros', '20'),
      ('Depositar en aportaciones', '200'),
      ('Metas de ahorro y retos', '25 a 200'),
    ],
    AppModule.fitness: [
      ('Marcar un hábito, hasta 3 al día', '5'),
      ('Cumplir la meta semanal, hasta 3', '10'),
      ('Registrar tu peso, una vez por semana', '10'),
      ('Anotar tu sueño o tu ánimo, una vez al día', '5'),
    ],
  };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const CardHeader('Cómo ganar XP'),
          for (final MapEntry(key: module, value: rules) in _rules.entries) ...[
            const SizedBox(height: 14),
            Row(
              children: [
                Icon(
                  module.icon,
                  size: 18,
                  color: OrdoColors.palette.of(module).indigoLight,
                ),
                const SizedBox(width: 8),
                Flexible(child: Text(module.label, style: theme.titleSmall)),
              ],
            ),
            for (final (what, xp) in rules)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Row(
                  children: [
                    Expanded(child: Text(what, style: theme.bodySmall)),
                    const SizedBox(width: 12),
                    Text('+$xp XP', style: theme.labelMedium),
                  ],
                ),
              ),
          ],
        ],
      ),
    );
  }
}
