import 'package:meta/meta.dart';

/// Level progression derived from total XP.
///
/// Cumulative XP to reach level `n` is `50 * n * (n - 1)`:
/// L1 = 0, L2 = 100, L3 = 300, L4 = 600, L5 = 1000...
/// Each level costs 100 XP more than the previous one.
abstract final class LevelCurve {
  static const int _step = 50;

  static int xpToReach(int level) {
    if (level < 1) throw ArgumentError.value(level, 'level', 'Must be >= 1');
    return _step * level * (level - 1);
  }

  static LevelProgress progressFor(int totalXp) {
    if (totalXp < 0) {
      throw ArgumentError.value(totalXp, 'totalXp', 'Must be >= 0');
    }
    var level = 1;
    while (xpToReach(level + 1) <= totalXp) {
      level++;
    }
    final floor = xpToReach(level);
    final ceiling = xpToReach(level + 1);
    return LevelProgress(
      level: level,
      xpIntoLevel: totalXp - floor,
      xpForLevel: ceiling - floor,
    );
  }
}

@immutable
final class LevelProgress {
  const LevelProgress({
    required this.level,
    required this.xpIntoLevel,
    required this.xpForLevel,
  });

  final int level;
  final int xpIntoLevel;
  final int xpForLevel;

  double get fraction => xpIntoLevel / xpForLevel;

  @override
  bool operator ==(Object other) =>
      other is LevelProgress &&
      other.level == level &&
      other.xpIntoLevel == xpIntoLevel &&
      other.xpForLevel == xpForLevel;

  @override
  int get hashCode => Object.hash(level, xpIntoLevel, xpForLevel);
}
