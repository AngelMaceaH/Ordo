import 'package:meta/meta.dart';

enum WeightUnit {
  lb('lb', 'Libras', 453.59237),
  kg('kg', 'Kilos', 1000);

  const WeightUnit(this.code, this.label, this.grams);

  final String code;
  final String label;

  /// Grams in one.
  final double grams;

  /// "172.4"
  String number(int grams) => (grams / this.grams).toStringAsFixed(1);

  /// "172.4 lb"
  String format(int grams) => '${number(grams)} $code';

  /// Grams of what the user wrote ("172.4" or "172,4"). Null when it is not a
  /// weight a person can have.
  int? parse(String text) {
    final value = double.tryParse(text.trim().replaceAll(',', '.'));
    if (value == null || !value.isFinite) return null;
    final grams = (value * this.grams).round();
    return grams < minGrams || grams > maxGrams ? null : grams;
  }

  /// The limits of the server too.
  static const int minGrams = 20000;
  static const int maxGrams = 400000;
}

/// The weight of a day.
@immutable
final class WeightEntry {
  const WeightEntry({required this.day, required this.grams});

  factory WeightEntry.fromRow(Map<String, dynamic> r) => WeightEntry(
    day: DateTime.parse(r['day'] as String),
    grams: (r['grams'] as num).toInt(),
  );

  final DateTime day;
  final int grams;
}

@immutable
final class FitnessSettings {
  const FitnessSettings({this.unit = WeightUnit.lb, this.targetGrams});

  factory FitnessSettings.fromRow(Map<String, dynamic> r) => FitnessSettings(
    unit: r['weight_unit'] == 'kg' ? WeightUnit.kg : WeightUnit.lb,
    targetGrams: (r['target_grams'] as num?)?.toInt(),
  );

  final WeightUnit unit;

  /// Optional; only a line in the chart.
  final int? targetGrams;
}

/// Where the weight is heading, without the noise of each day: every value is
/// the average of itself and up to [window] - 1 before it. [entries] go from
/// the oldest to the newest.
List<double> weightTrend(List<WeightEntry> entries, {int window = 4}) => [
  for (var i = 0; i < entries.length; i++)
    () {
      final from = i < window - 1 ? 0 : i - window + 1;
      final part = entries.sublist(from, i + 1);
      return part.fold<int>(0, (sum, e) => sum + e.grams) / part.length;
    }(),
];
