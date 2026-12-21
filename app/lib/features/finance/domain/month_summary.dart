import 'package:meta/meta.dart';
import 'package:ordo/core/money/money.dart';
import 'package:ordo/features/finance/domain/entities/transaction.dart';

@immutable
final class CurrencyTotals {
  const CurrencyTotals({required this.expense, required this.income});

  factory CurrencyTotals.zero(Currency c) =>
      CurrencyTotals(expense: Money.zero(c), income: Money.zero(c));

  final Money expense;
  final Money income;

  Money get net => income - expense;
}

/// Totals per currency. Amounts in different currencies are never mixed.
/// Only confirmed transactions count; pending captures await review.
Map<Currency, CurrencyTotals> summarize(Iterable<Transaction> transactions) {
  final totals = <Currency, CurrencyTotals>{};
  for (final tx in transactions) {
    if (tx.status != TransactionStatus.confirmed) continue;
    final c = tx.amount.currency;
    final t = totals[c] ?? CurrencyTotals.zero(c);
    totals[c] = tx.direction == TransactionDirection.expense
        ? CurrencyTotals(expense: t.expense + tx.amount, income: t.income)
        : CurrencyTotals(expense: t.expense, income: t.income + tx.amount);
  }
  return totals;
}

/// Distinct months (day 1, local time) of [dates], newest first.
List<DateTime> monthsWithData(Iterable<DateTime> dates) {
  final months = {
    for (final d in dates.map((d) => d.toLocal())) DateTime(d.year, d.month),
  }.toList()..sort((a, b) => b.compareTo(a));
  return months;
}

/// `[start of month, start of next month)` in local time.
({DateTime from, DateTime to}) monthRange(DateTime now) => (
  from: DateTime(now.year, now.month),
  to: DateTime(now.year, now.month + 1),
);
