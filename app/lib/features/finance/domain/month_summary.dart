import 'package:meta/meta.dart';
import 'package:ordo/core/money/money.dart';
import 'package:ordo/features/finance/domain/entities/transaction.dart';
import 'package:ordo/features/finance/domain/money_month.dart';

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
/// Transfers between the user's own accounts and personal loans are neither.
Map<Currency, CurrencyTotals> summarize(Iterable<Transaction> transactions) {
  final totals = <Currency, CurrencyTotals>{};
  for (final tx in transactions) {
    if (tx.status != TransactionStatus.confirmed || !tx.countsInTotals) {
      continue;
    }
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

/// How far back a purchase in installments can still have a share in a
/// month (installments are at most 60).
const int installmentLookbackMonths = 60;

/// The movements that count in the month starting at [month]: those that
/// happened in it, plus, for each purchase in installments, its share for
/// that month. Shares start the month after the purchase; the first one
/// takes the cents that don't divide evenly. A share keeps the purchase's
/// day (capped at the month's last day) and is named "… (cuota 2/6)".
///
/// With [period], the month runs between its salaries instead of the
/// calendar's days; it still gets one share of each purchase.
List<Transaction> spreadInstallments(
  Iterable<Transaction> transactions,
  DateTime month, {
  MoneyMonth? period,
}) {
  final named = monthRange(month).from;
  final range = period ?? MoneyMonth.calendar(month);
  final lastDay = DateTime(named.year, named.month + 1, 0).day;
  final result = <Transaction>[];
  for (final t in transactions) {
    final n = t.installments;
    final at = t.occurredAt.toLocal();
    if (n == null) {
      if (!at.isBefore(range.from) && at.isBefore(range.to)) result.add(t);
      continue;
    }
    // Index of [month] among the installments, 1-based.
    final k = (named.year - at.year) * 12 + named.month - at.month;
    if (k < 1 || k > n) continue;
    final minor = t.amount.minorUnits;
    final share = minor ~/ n + (k == 1 ? minor % n : 0);
    if (share <= 0) continue;
    final name = t.merchant ?? 'Compra a cuotas';
    var day = DateTime(
      named.year,
      named.month,
      at.day > lastDay ? lastDay : at.day,
    );
    if (day.isBefore(range.from)) day = range.from;
    if (!day.isBefore(range.to)) day = range.lastDay;
    result.add(
      Transaction(
        id: '${t.id}#$k',
        userId: t.userId,
        direction: t.direction,
        amount: Money(share, t.amount.currency),
        occurredAt: DateTime(
          day.year,
          day.month,
          day.day,
          at.hour,
          at.minute,
        ),
        source: t.source,
        status: t.status,
        accountId: t.accountId,
        categoryId: t.categoryId,
        merchant: '$name (cuota $k/$n)',
        note: t.note,
      ),
    );
  }
  return result;
}
