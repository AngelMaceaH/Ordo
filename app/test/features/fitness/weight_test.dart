import 'package:flutter_test/flutter_test.dart';
import 'package:ordo/features/fitness/domain/weight.dart';

void main() {
  test('what is written comes back the same in both units', () {
    for (final unit in WeightUnit.values) {
      for (final text in ['172.4', '99.9', '60.0']) {
        expect(unit.number(unit.parse(text)!), text, reason: unit.code);
      }
    }
    expect(WeightUnit.kg.parse('80,5'), 80500);
    expect(WeightUnit.lb.format(80000), '176.4 lb');
  });

  test('impossible weights are refused', () {
    for (final text in ['', 'abc', '0', '-80', '5', '5000', 'NaN']) {
      expect(WeightUnit.kg.parse(text), isNull, reason: text);
    }
  });

  test('the trend smooths the jumps of a day', () {
    final entries = [
      for (final (i, g) in [80000, 82000, 80000, 82000, 80000].indexed)
        WeightEntry(day: DateTime(2026, 12, i + 1), grams: g),
    ];
    expect(weightTrend(entries), [80000, 81000, 242000 / 3, 81000, 81000]);
    expect(weightTrend(const []), isEmpty);
  });
}
