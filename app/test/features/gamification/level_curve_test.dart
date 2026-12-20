import 'package:flutter_test/flutter_test.dart';
import 'package:ordo/features/gamification/domain/level_curve.dart';

void main() {
  test('xpToReach follows 50 * n * (n - 1)', () {
    expect(LevelCurve.xpToReach(1), 0);
    expect(LevelCurve.xpToReach(2), 100);
    expect(LevelCurve.xpToReach(3), 300);
    expect(LevelCurve.xpToReach(5), 1000);
  });

  test('progressFor handles boundaries', () {
    expect(
      LevelCurve.progressFor(0),
      const LevelProgress(level: 1, xpIntoLevel: 0, xpForLevel: 100),
    );
    expect(
      LevelCurve.progressFor(99),
      const LevelProgress(level: 1, xpIntoLevel: 99, xpForLevel: 100),
    );
    expect(
      LevelCurve.progressFor(100),
      const LevelProgress(level: 2, xpIntoLevel: 0, xpForLevel: 200),
    );
    expect(
      LevelCurve.progressFor(350),
      const LevelProgress(level: 3, xpIntoLevel: 50, xpForLevel: 300),
    );
  });

  test('rejects negative XP', () {
    expect(() => LevelCurve.progressFor(-1), throwsArgumentError);
  });
}
