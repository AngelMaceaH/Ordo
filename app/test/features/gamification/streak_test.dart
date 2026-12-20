import 'package:flutter_test/flutter_test.dart';
import 'package:ordo/features/gamification/domain/streak.dart';

void main() {
  final today = DateTime(2026, 3, 10, 21, 30);

  test('no activity means no streak', () {
    expect(Streak.current([], today: today), 0);
  });

  test('counts consecutive days ending today', () {
    final dates = [
      DateTime(2026, 3, 10, 8),
      DateTime(2026, 3, 9),
      DateTime(2026, 3, 8),
      DateTime(2026, 3, 6),
    ];
    expect(Streak.current(dates, today: today), 3);
  });

  test('stays alive when last activity was yesterday', () {
    final dates = [DateTime(2026, 3, 9), DateTime(2026, 3, 8)];
    expect(Streak.current(dates, today: today), 2);
  });

  test('breaks after a missed day', () {
    expect(Streak.current([DateTime(2026, 3, 8)], today: today), 0);
  });

  test('crosses month boundaries', () {
    final dates = [DateTime(2026, 3), DateTime(2026, 2, 28)];
    expect(Streak.current(dates, today: DateTime(2026, 3)), 2);
  });
}
