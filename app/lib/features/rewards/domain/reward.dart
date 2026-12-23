import 'package:meta/meta.dart';

/// A treat the user promised themselves, with its price in XP.
@immutable
final class Reward {
  const Reward({
    required this.id,
    required this.name,
    required this.icon,
    required this.cost,
  });

  factory Reward.fromRow(Map<String, dynamic> r) => Reward(
    id: r['id'] as String,
    name: r['name'] as String,
    icon: r['icon'] as String,
    cost: (r['cost_xp'] as num).toInt(),
  );

  static const int maxName = 60;
  static const int maxCost = 1000000;

  final String id;
  final String name;
  final String icon;
  final int cost;
}

/// A reward already taken, as it was then.
@immutable
final class Redemption {
  const Redemption({
    required this.id,
    required this.name,
    required this.icon,
    required this.cost,
    required this.at,
  });

  factory Redemption.fromRow(Map<String, dynamic> r) => Redemption(
    id: r['id'] as String,
    name: r['name'] as String,
    icon: r['icon'] as String,
    cost: (r['cost_xp'] as num).toInt(),
    at: DateTime.parse(r['created_at'] as String).toLocal(),
  );

  final String id;
  final String name;
  final String icon;
  final int cost;
  final DateTime at;
}

enum RedeemOutcome { done, notEnoughXp, offline, failed }

abstract interface class RewardsRepository {
  /// The cheapest first.
  Stream<List<Reward>> watchRewards();

  /// The newest first.
  Stream<List<Redemption>> watchRedemptions();

  /// These two work offline.
  Future<void> save(Reward reward);
  Future<void> remove(Reward reward);

  /// Pays for [reward]. The server holds the balance, so it needs a
  /// connection. Repeating it with the same [redemptionId] charges once.
  Future<RedeemOutcome> redeem(Reward reward, String redemptionId);
}

/// Where XP comes from: the `kind`s of the server's ledger.
enum XpSource {
  habits('Hábitos marcados', {'habit_done'}),
  weeks('Metas semanales', {'habit_week'}),
  weight('Peso registrado', {'weight_week'}),
  checkin('Sueño y ánimo', {'checkin_day'}),
  finance('Control Monetario', {});

  const XpSource(this.label, this.kinds);

  final String label;
  final Set<String> kinds;

  static XpSource of(String kind) =>
      values.firstWhere((s) => s.kinds.contains(kind), orElse: () => finance);
}

/// [byKind] added up by source, the highest first; without those at zero.
List<(XpSource, int)> xpBySource(Map<String, int> byKind) {
  final totals = <XpSource, int>{};
  for (final MapEntry(key: kind, value: xp) in byKind.entries) {
    totals.update(XpSource.of(kind), (t) => t + xp, ifAbsent: () => xp);
  }
  return [for (final e in totals.entries) (e.key, e.value)]
    ..sort((a, b) => b.$2.compareTo(a.$2));
}
