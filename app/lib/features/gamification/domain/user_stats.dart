import 'package:meta/meta.dart';
import 'package:ordo/features/gamification/domain/level_curve.dart';

@immutable
final class UserStats {
  const UserStats({
    required this.totalXp,
    required this.currentStreak,
    required this.longestStreak,
  });

  static const UserStats empty = UserStats(
    totalXp: 0,
    currentStreak: 0,
    longestStreak: 0,
  );

  final int totalXp;
  final int currentStreak;
  final int longestStreak;

  LevelProgress get progress => LevelCurve.progressFor(totalXp);
}

abstract interface class UserStatsRepository {
  /// Server-computed stats as last synced. Emits [UserStats.empty] before the
  /// first sync.
  Stream<UserStats> watch();
}
