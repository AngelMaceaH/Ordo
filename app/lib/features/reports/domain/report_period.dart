import 'package:meta/meta.dart';
import 'package:ordo/features/planning/domain/planning_logic.dart';

/// Midnight of the day of [d], in local time.
DateTime dayOf(DateTime d) {
  final l = d.toLocal();
  return DateTime(l.year, l.month, l.day);
}

/// Calendar days from [a] to [b], whatever the clock changes in between.
int daysBetween(DateTime a, DateTime b) => DateTime.utc(
  b.year,
  b.month,
  b.day,
).difference(DateTime.utc(a.year, a.month, a.day)).inDays;

/// How long a report covers.
enum ReportSpan {
  week('Semana'),
  month('Mes'),
  quarter('Trimestre'),
  year('Año');

  const ReportSpan(this.label);

  final String label;
}

/// A calendar week, month, quarter or year: `[from, to)` in local time.
@immutable
final class ReportPeriod {
  const ReportPeriod._(this.span, this.from, this.to);

  /// The one that contains [day].
  factory ReportPeriod.of(ReportSpan span, DateTime day) {
    switch (span) {
      case ReportSpan.week:
        final from = weekStart(day);
        return ReportPeriod._(
          span,
          from,
          DateTime(from.year, from.month, from.day + 7),
        );
      case ReportSpan.month:
        return ReportPeriod._(
          span,
          DateTime(day.year, day.month),
          DateTime(day.year, day.month + 1),
        );
      case ReportSpan.quarter:
        final first = (day.month - 1) ~/ 3 * 3 + 1;
        return ReportPeriod._(
          span,
          DateTime(day.year, first),
          DateTime(day.year, first + 3),
        );
      case ReportSpan.year:
        return ReportPeriod._(span, DateTime(day.year), DateTime(day.year + 1));
    }
  }

  final ReportSpan span;
  final DateTime from;
  final DateTime to;

  int get days => daysBetween(from, to);

  bool contains(DateTime day) => !day.isBefore(from) && day.isBefore(to);

  ReportPeriod get previous =>
      ReportPeriod.of(span, DateTime(from.year, from.month, from.day - 1));

  ReportPeriod get next => ReportPeriod.of(span, to);

  /// The months it touches, first to last.
  List<DateTime> get months => [
    for (
      var m = DateTime(from.year, from.month);
      m.isBefore(to);
      m = DateTime(m.year, m.month + 1)
    )
      m,
  ];

  @override
  bool operator ==(Object other) =>
      other is ReportPeriod && other.span == span && other.from == from;

  @override
  int get hashCode => Object.hash(span, from);
}
