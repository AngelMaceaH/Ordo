import 'package:meta/meta.dart';
import 'package:ordo/features/gamification/domain/level_curve.dart';

@immutable
final class UserStats {
  const UserStats({
    required this.totalXp,
    required this.currentStreak,
    required this.longestStreak,
    this.spentXp = 0,
    this.lastActivity,
  });

  static const UserStats empty = UserStats(
    totalXp: 0,
    currentStreak: 0,
    longestStreak: 0,
  );

  final int totalXp;
  final int currentStreak;
  final int longestStreak;

  /// XP already exchanged for rewards. The level does not go down with it.
  final int spentXp;

  /// The last day with XP, which the streak counts up to.
  final DateTime? lastActivity;

  /// XP left to exchange.
  int get balance => totalXp - spentXp;

  LevelProgress get progress => LevelCurve.progressFor(totalXp);
}

abstract interface class UserStatsRepository {
  /// Server-computed stats as last synced. Emits [UserStats.empty] before the
  /// first sync.
  Stream<UserStats> watch();
}
