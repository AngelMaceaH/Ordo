import 'package:meta/meta.dart';
import 'package:ordo/core/util/dates.dart';
import 'package:ordo/features/finance/domain/entities/transaction.dart';

/// A month as the user lives it: from the day the salary arrives to the day
/// before the next one. `[from, to)` in local time.
@immutable
final class MoneyMonth {
  const MoneyMonth({
    required this.month,
    required this.from,
    required this.to,
    this.paid = false,
  });

  /// The calendar month that contains [day].
  factory MoneyMonth.calendar(DateTime day) => MoneyMonth(
    month: DateTime(day.year, day.month),
    from: DateTime(day.year, day.month),
    to: DateTime(day.year, day.month + 1),
  );

  /// Day 1 of the calendar month it is named after, the one its salary is
  /// lived on.
  final DateTime month;
  final DateTime from;

  /// Only expected while the month is running.
  final DateTime to;

  /// Whether a salary opened it, and not the calendar.
  final bool paid;

  int get days => daysBetween(from, to);
  DateTime get lastDay => DateTime(to.year, to.month, to.day - 1);

  bool contains(DateTime day) => !day.isBefore(from) && day.isBefore(to);

  @override
  bool operator ==(Object other) =>
      other is MoneyMonth &&
      other.month == month &&
      other.from == from &&
      other.to == to &&
      other.paid == paid;

  @override
  int get hashCode => Object.hash(month, from, to, paid);
}

/// From this day on, a salary is for the next calendar month.
const int _nextMonthDay = 16;

/// Salaries closer than this belong to the same month (fortnightly pay).
const int _minDays = 20;

final RegExp _salaryName = RegExp(
  r'\b(salario|sueldo|planilla|n[oó]mina)\b',
  caseSensitive: false,
);

/// The two extra salaries of the year.
final RegExp _extraSalaryName = RegExp(
  '(aguinaldo|d[eé]cimo|treceav|catorceav)',
  caseSensitive: false,
);

/// Whether income called [name] is the user's monthly salary, as the server
/// tells it (`public.is_salary_name`).
bool isSalaryName(String name) =>
    _salaryName.hasMatch(name) && !_extraSalaryName.hasMatch(name);

/// Whether [t] is the user's salary, told by its name.
bool isSalary(Transaction t) =>
    t.status == TransactionStatus.confirmed &&
    t.direction == TransactionDirection.income &&
    t.loan == null &&
    isSalaryName(t.merchant ?? '');

/// Every day falls in exactly one [MoneyMonth]. Where no salary says
/// otherwise, months are the calendar's. The server follows the same rules
/// (`public.money_month`): change both.
@immutable
final class MoneyMonths {
  const MoneyMonths._(this._known, this.today);

  /// Months of the calendar only.
  MoneyMonths.calendar(DateTime now) : this._(const [], dayOf(now));

  /// Splits the time at each salary in [transactions] up to [now].
  factory MoneyMonths.of(Iterable<Transaction> transactions, DateTime now) {
    final today = dayOf(now);
    final paydays = {
      for (final t in transactions)
        if (isSalary(t)) dayOf(t.occurredAt),
    }.where((d) => !d.isAfter(today)).toList()..sort();

    final starts = <({DateTime month, DateTime from})>[];
    for (final day in paydays) {
      var month = DateTime(
        day.year,
        day.month + (day.day >= _nextMonthDay ? 1 : 0),
      );
      if (starts.lastOrNull case final last? when !month.isAfter(last.month)) {
        if (month != last.month || daysBetween(last.from, day) < _minDays) {
          continue;
        }
        month = _next(month);
      }
      starts.add((month: month, from: day));
    }

    final known = <MoneyMonth>[];
    for (final (i, start) in starts.indexed) {
      final following = i + 1 < starts.length ? starts[i + 1] : null;
      var month = start.month;
      var from = start.from;
      while (true) {
        final next = _next(month);
        final DateTime to;
        var last = false;
        if (following != null) {
          last = next == following.month;
          to = last ? following.from : next;
        } else {
          // Runs until its salary comes; one that never does stops counting
          // when it would already be the following month's.
          last = today.isBefore(DateTime(next.year, next.month, _nextMonthDay));
          final tomorrow = DateTime(today.year, today.month, today.day + 1);
          to = last && tomorrow.isAfter(next) ? tomorrow : next;
        }
        known.add(
          MoneyMonth(
            month: month,
            from: from,
            to: to,
            paid: from == start.from,
          ),
        );
        if (last) break;
        month = next;
        from = to;
      }
    }
    return MoneyMonths._(known, today);
  }

  /// Consecutive, oldest first; from the first salary to the running month.
  final List<MoneyMonth> _known;
  final DateTime today;

  /// The one running today.
  MoneyMonth get current => at(today);

  MoneyMonth previous(MoneyMonth m) =>
      named(DateTime(m.month.year, m.month.month - 1));

  /// The one that contains [day].
  MoneyMonth at(DateTime day) {
    final d = dayOf(day);
    for (final m in _known.reversed) {
      if (m.contains(d)) return m;
    }
    final calendar = DateTime(d.year, d.month);
    if (_known.isEmpty) return named(calendar);
    final first = _known.first.month;
    if (d.isBefore(_known.first.from)) {
      return named(
        calendar.isBefore(first)
            ? calendar
            : DateTime(first.year, first.month - 1),
      );
    }
    final after = _next(_known.last.month);
    return named(calendar.isBefore(after) ? after : calendar);
  }

  /// The one named after the calendar month of [month].
  MoneyMonth named(DateTime month) {
    final m = MoneyMonth.calendar(month);
    if (_known.isEmpty) return m;
    for (final k in _known) {
      if (k.month == m.month) return k;
    }
    // Next to the known ones, they meet at the salary.
    return MoneyMonth(
      month: m.month,
      from: m.month == _next(_known.last.month) ? _known.last.to : m.from,
      to: _next(m.month) == _known.first.month ? _known.first.from : m.to,
    );
  }

  static DateTime _next(DateTime month) =>
      DateTime(month.year, month.month + 1);

  @override
  bool operator ==(Object other) {
    if (other is! MoneyMonths ||
        other.today != today ||
        other._known.length != _known.length) {
      return false;
    }
    for (final (i, m) in _known.indexed) {
      if (other._known[i] != m) return false;
    }
    return true;
  }

  @override
  int get hashCode => Object.hash(today, Object.hashAll(_known));
}
