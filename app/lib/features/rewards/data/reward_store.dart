import 'package:ordo/core/data/local/doc_store.dart';
import 'package:ordo/features/rewards/domain/reward.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

final class RewardStore implements RewardsRepository {
  RewardStore(this._docs, this._client, this._userId, {required this.refresh});

  final DocStore _docs;
  final SupabaseClient _client;
  final String _userId;

  /// Pushes what waits here and pulls the server's changes.
  final Future<void> Function() refresh;

  @override
  Stream<List<Reward>> watchRewards() => _docs
      .watch('rewards', Reward.fromRow)
      .map((r) => r..sort((a, b) => a.cost.compareTo(b.cost)));

  @override
  Stream<List<Redemption>> watchRedemptions() => _docs
      .watch('reward_redemptions', Redemption.fromRow)
      .map((r) => r..sort((a, b) => b.at.compareTo(a.at)));

  Map<String, Object?> _row(Reward r) => {
    'id': r.id,
    'user_id': _userId,
    'name': r.name,
    'icon': r.icon,
    'cost_xp': r.cost,
  };

  @override
  Future<void> save(Reward reward) => _docs.put('rewards', _row(reward));

  @override
  Future<void> remove(Reward reward) => _docs.remove('rewards', _row(reward));

  @override
  Future<RedeemOutcome> redeem(Reward reward, String redemptionId) async {
    // The server must know the reward, and its last price, before charging.
    await refresh();
    try {
      await _client.rpc<dynamic>(
        'redeem_reward',
        params: {'p_reward': reward.id, 'p_id': redemptionId},
      );
    } on PostgrestException catch (e) {
      return switch (e.code) {
        'P0001' => RedeemOutcome.notEnoughXp,
        _ => RedeemOutcome.failed,
      };
    } on Exception {
      return RedeemOutcome.offline;
    }
    await refresh();
    return RedeemOutcome.done;
  }
}
