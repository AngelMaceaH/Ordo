import 'package:meta/meta.dart';
import 'package:ordo/core/util/dates.dart';
import 'package:ordo/features/finance/domain/money_month.dart';
import 'package:ordo/features/planning/domain/planning_logic.dart';

export 'package:ordo/core/util/dates.dart';

/// How long a report covers.
enum ReportSpan {
  week('Semana'),
  month('Mes'),
  quarter('Trimestre'),
  year('Año');

  const ReportSpan(this.label);

  final String label;
}

/// A calendar week, or one or more of the user's months: `[from, to)` in
/// local time.
@immutable
final class ReportPeriod {
  const ReportPeriod._(
    this.span,
    this.from,
    this.to,
    this.months,
    this._calendar,
  );

  /// The one that contains [day]. Months are the calendar's unless
  /// [calendar] knows when each one was paid.
  factory ReportPeriod.of(
    ReportSpan span,
    DateTime day, {
    MoneyMonths? calendar,
  }) {
    final cal = calendar ?? MoneyMonths.calendar(day);
    if (span == ReportSpan.week) {
      final from = weekStart(day);
      final to = DateTime(from.year, from.month, from.day + 7);
      return ReportPeriod._(span, from, to, [
        for (final m in _calendarMonths(from, to)) MoneyMonth.calendar(m),
      ], cal);
    }
    final name = cal.at(day).month;
    final (first, count) = switch (span) {
      ReportSpan.quarter => ((name.month - 1) ~/ 3 * 3 + 1, 3),
      ReportSpan.year => (1, 12),
      _ => (name.month, 1),
    };
    final months = [
      for (var i = 0; i < count; i++) cal.named(DateTime(name.year, first + i)),
    ];
    return ReportPeriod._(span, months.first.from, months.last.to, months, cal);
  }

  final ReportSpan span;
  final DateTime from;
  final DateTime to;

  /// The user's months it is made of; for a week, the calendar's it touches.
  final List<MoneyMonth> months;
  final MoneyMonths _calendar;

  int get days => daysBetween(from, to);

  /// A day of the first month, or week, it is named after.
  DateTime get name => span == ReportSpan.week ? from : months.first.month;

  bool contains(DateTime day) => !day.isBefore(from) && day.isBefore(to);

  ReportPeriod get previous => ReportPeriod.of(
    span,
    DateTime(from.year, from.month, from.day - 1),
    calendar: _calendar,
  );

  ReportPeriod get next => ReportPeriod.of(span, to, calendar: _calendar);

  /// The calendar's months it touches, first to last.
  List<DateTime> get calendarMonths => _calendarMonths(from, to);

  static List<DateTime> _calendarMonths(DateTime from, DateTime to) => [
    for (
      var m = DateTime(from.year, from.month);
      m.isBefore(to);
      m = DateTime(m.year, m.month + 1)
    )
      m,
  ];

  @override
  bool operator ==(Object other) =>
      other is ReportPeriod &&
      other.span == span &&
      other.from == from &&
      other.to == to &&
      other._calendar == _calendar;

  @override
  int get hashCode => Object.hash(span, from, to);
}
