import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:ordo/app/theme.dart';
import 'package:ordo/app/ui/glass.dart';
import 'package:ordo/app/ui/page.dart';
import 'package:ordo/app/ui/progress_ring.dart';
import 'package:ordo/app/ui/states.dart';
import 'package:ordo/core/data/data_providers.dart';
import 'package:ordo/core/util/uuid.dart';
import 'package:ordo/features/finance/presentation/finance_providers.dart';
import 'package:ordo/features/gamification/domain/user_stats.dart';
import 'package:ordo/features/planning/presentation/planning_providers.dart';
import 'package:ordo/features/rewards/domain/reward.dart';
import 'package:ordo/features/rewards/presentation/reward_providers.dart';
import 'package:ordo/features/rewards/presentation/reward_sheet.dart';

/// "1,250 XP"
String xpText(int xp) =>
    '${NumberFormat.decimalPattern('es_419').format(xp)} XP';

/// What the user can exchange their XP for.
class RewardsPage extends ConsumerWidget {
  const RewardsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final loaded = ref.watch(rewardsProvider);
    final rewards = loaded.value ?? const <Reward>[];
    final taken = ref.watch(redemptionsProvider).value ?? const <Redemption>[];
    final stats = ref.watch(userStatsProvider).value ?? UserStats.empty;
    return ShellPage(
      title: 'Canjear',
      action: PageAction(
        key: const Key('rewards.add'),
        label: 'Nueva recompensa',
        icon: Icons.add,
        onPhone: false,
        onPressed: () => unawaited(showRewardSheet(context)),
      ),
      children: [
        _Balance(stats: stats),
        const SizedBox(height: OrdoSpace.md),
        if (loaded.hasError)
          StateView.error(
            title: 'No se pudieron cargar tus recompensas',
            onRetry: () => ref.invalidate(rewardsProvider),
          )
        else if (!loaded.hasValue)
          const SkeletonList(rows: 3)
        else if (rewards.isEmpty)
          StateView.empty(
            icon: Icons.redeem,
            title: 'Crea tu primera recompensa',
            detail:
                'Un gusto que te darás al juntar suficiente XP. Tú decides '
                'cuánto cuesta.',
            actionLabel: 'Nueva recompensa',
            onAction: () => unawaited(showRewardSheet(context)),
          )
        else
          ResponsiveColumns(
            items: [
              for (final r in rewards)
                _RewardCard(reward: r, balance: stats.balance),
            ],
          ),
        if (taken.isNotEmpty) ...[
          const SizedBox(height: OrdoSpace.md),
          const CardHeader('Ya canjeadas'),
          const SizedBox(height: 4),
          RowGroup(
            children: [
              for (final t in taken.take(20))
                ListRow(
                  leading: IconTile(categoryIcon(t.icon)),
                  title: t.name,
                  subtitle: DateFormat("d 'de' MMMM 'de' y", 'es').format(t.at),
                  trailing: Text(
                    '−${xpText(t.cost)}',
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                ),
            ],
          ),
        ],
      ],
    );
  }
}

class _Balance extends StatelessWidget {
  const _Balance({required this.stats});

  final UserStats stats;

  @override
  Widget build(BuildContext context) {
    final small = Theme.of(context).textTheme.bodySmall;
    return GlassCard(
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Tienes para canjear', style: small),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    xpText(stats.balance),
                    key: const Key('rewards.balance'),
                    style: sora(
                      40,
                      FontWeight.w600,
                      ls: -1.2,
                    ).copyWith(color: OrdoColors.accent),
                  ),
                ),
                Text('Canjear no te baja de nivel.', style: small),
              ],
            ),
          ),
          const SizedBox(width: 16),
          ProgressRing(
            value: stats.progress.fraction,
            size: 72,
            stroke: 6,
            child: Semantics(
              label: 'Nivel ${stats.progress.level}',
              excludeSemantics: true,
              child: Text(
                '${stats.progress.level}',
                style: sora(24, FontWeight.w600),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _RewardCard extends ConsumerStatefulWidget {
  const _RewardCard({required this.reward, required this.balance});

  final Reward reward;
  final int balance;

  @override
  ConsumerState<_RewardCard> createState() => _RewardCardState();
}

class _RewardCardState extends ConsumerState<_RewardCard> {
  bool _busy = false;

  /// Kept when the answer was lost, so trying again does not charge twice.
  String? _attempt;

  Future<void> _redeem() async {
    final reward = widget.reward;
    final messenger = ScaffoldMessenger.of(context);
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('¿Canjear "${reward.name}"?'),
        content: Text(
          'Usarás ${xpText(reward.cost)} y te quedarán '
          '${xpText(widget.balance - reward.cost)}.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            key: const Key('reward.redeem.confirm'),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Canjear'),
          ),
        ],
      ),
    );
    if (sure != true || !mounted) return;
    setState(() => _busy = true);
    final outcome = await ref
        .read(rewardsRepositoryProvider)
        .redeem(reward, _attempt ??= uuidV4());
    if (outcome != RedeemOutcome.offline) _attempt = null;
    messenger.showSnackBar(
      SnackBar(
        content: Text(switch (outcome) {
          RedeemOutcome.done => '¡Disfrútalo! Te lo ganaste: ${reward.name}',
          RedeemOutcome.notEnoughXp => 'Aún no te alcanza el XP',
          RedeemOutcome.offline =>
            'Sin conexión: no se pudo confirmar. Intenta de nuevo.',
          RedeemOutcome.failed => 'No se pudo canjear. Intenta de nuevo.',
        }),
      ),
    );
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.reward;
    final missing = r.cost - widget.balance;
    final ready = missing <= 0;
    final theme = Theme.of(context).textTheme;
    return GlassCard(
      key: Key('reward.${r.name}'),
      onTap: () => unawaited(showRewardSheet(context, reward: r)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              IconTile(categoryIcon(r.icon)),
              const SizedBox(width: 12),
              Expanded(child: Text(r.name, style: theme.titleSmall)),
              const SizedBox(width: 8),
              Text(
                xpText(r.cost),
                style: theme.titleSmall?.copyWith(color: OrdoColors.accent),
              ),
            ],
          ),
          const SizedBox(height: 14),
          if (ready)
            FilledButton(
              key: Key('reward.redeem.${r.name}'),
              onPressed: _busy ? null : () => unawaited(_redeem()),
              child: Text(_busy ? 'Canjeando…' : 'Canjear'),
            )
          else ...[
            ClipRRect(
              borderRadius: BorderRadius.circular(OrdoRadius.full),
              child: LinearProgressIndicator(
                value: (widget.balance / r.cost).clamp(0, 1),
                minHeight: 6,
              ),
            ),
            const SizedBox(height: 6),
            Text('Te faltan ${xpText(missing)}', style: theme.bodySmall),
          ],
        ],
      ),
    );
  }
}
