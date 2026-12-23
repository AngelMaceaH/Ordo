import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ordo/core/data/data_providers.dart';
import 'package:ordo/features/finance/presentation/finance_providers.dart';
import 'package:ordo/features/fitness/presentation/fitness_providers.dart';
import 'package:ordo/features/rewards/domain/reward.dart';

final rewardsProvider = StreamProvider<List<Reward>>(
  (ref) => ref.watch(rewardsRepositoryProvider).watchRewards(),
);

final redemptionsProvider = StreamProvider<List<Redemption>>(
  (ref) => ref.watch(rewardsRepositoryProvider).watchRedemptions(),
);

/// XP of this calendar month by source. Needs a connection; asked again when
/// more is earned.
// The type is long and says nothing new.
// ignore: specify_nonobvious_property_types
final xpThisMonthProvider = FutureProvider.autoDispose<List<(XpSource, int)>>((
  ref,
) async {
  ref.watch(userStatsProvider.select((s) => s.value?.totalXp));
  final today = ref.watch(todayProvider);
  final byKind = await ref
      .watch(planningRepositoryProvider)
      .xpEarned(
        DateTime(today.year, today.month),
        DateTime(today.year, today.month + 1),
      );
  return xpBySource(byKind);
}, retry: (_, _) => null);
