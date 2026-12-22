import 'package:ordo/core/money/money.dart';
import 'package:ordo/features/finance/domain/entities/account.dart';
import 'package:ordo/features/finance/domain/entities/transaction.dart';

/// What a balance is, for the breakdown of what the user has and owes.
enum Holding {
  /// Debit accounts and cash: money to spend today.
  available,

  /// Savings accounts.
  savings,

  /// Cooperative contributions: owned, but locked. They only back a loan, so
  /// they don't count as what the user has.
  contributions,

  /// Credit card debt.
  cards,

  /// Loan debt.
  loans;

  bool get isDebt => this == cards || this == loans;
  bool get isLocked => this == contributions;

  static Holding of(AccountKind kind) => switch (kind) {
    AccountKind.debit || AccountKind.cash => available,
    AccountKind.savings => savings,
    AccountKind.contribution => contributions,
    AccountKind.credit => cards,
    AccountKind.loan => loans,
  };
}

/// What the cooperative lends against the contributions, as a percent.
const int contributionLoanPercent = 95;

/// The most that can be borrowed against [contributions], without rounding up.
Money loanAgainst(Money contributions) => Money(
  contributions.minorUnits * contributionLoanPercent ~/ 100,
  contributions.currency,
);

/// Balances of one currency broken down by [Holding] and by institution.
/// Amounts are positive minor units; debts are what is owed.
final class Portfolio {
  const Portfolio({
    required this.currency,
    required this.byHolding,
    required this.assetsByInstitution,
  });

  final Currency currency;
  final Map<Holding, int> byHolding;

  /// Positive balances per institution, largest first, without what is
  /// locked. Accounts without an institution are grouped under an empty name.
  final List<(String, int)> assetsByInstitution;

  int of(Holding h) => byHolding[h] ?? 0;

  /// What the user has: what is locked is left out.
  int get assets => Holding.values
      .where((h) => !h.isDebt && !h.isLocked)
      .fold(0, (sum, h) => sum + of(h));

  int get debts =>
      Holding.values.where((h) => h.isDebt).fold(0, (sum, h) => sum + of(h));

  /// Money that can be used without breaking a commitment: available plus
  /// savings.
  int get liquid => of(Holding.available) + of(Holding.savings);

  /// Debts over assets, or null with no assets.
  double? get debtRatio => assets == 0 ? null : debts / assets;
}

/// Breaks down the [balances] of the [accounts] in [currency].
Portfolio portfolio(
  Iterable<Account> accounts,
  Map<String, Money> balances,
  Currency currency,
) {
  final byHolding = <Holding, int>{};
  final byInstitution = <String, int>{};
  for (final a in accounts) {
    final b = balances[a.id];
    if (b == null || b.currency != currency) continue;
    final h = Holding.of(a.kind);
    // A debt account in credit, or an asset account overdrawn, still counts
    // on the side its sign says.
    final amount = h.isDebt ? -b.minorUnits : b.minorUnits;
    if (amount > 0) byHolding[h] = (byHolding[h] ?? 0) + amount;
    if (!h.isDebt && !h.isLocked && b.minorUnits > 0) {
      final key = a.institution ?? '';
      byInstitution[key] = (byInstitution[key] ?? 0) + b.minorUnits;
    }
  }
  final institutions = [
    for (final e in byInstitution.entries) (e.key, e.value),
  ]..sort((a, b) => b.$2.compareTo(a.$2));
  return Portfolio(
    currency: currency,
    byHolding: byHolding,
    assetsByInstitution: institutions,
  );
}

/// Average spent per 30 days in [currency], from the first confirmed expense
/// in [transactions] up to [now] (never less than 30 days, so a young history
/// isn't stretched into a bigger monthly figure). Null with no expenses.
Money? monthlySpend(
  Iterable<Transaction> transactions,
  Currency currency,
  DateTime now,
) {
  var total = 0;
  DateTime? first;
  for (final t in transactions) {
    if (t.status != TransactionStatus.confirmed ||
        t.direction != TransactionDirection.expense ||
        !t.countsInTotals ||
        t.amount.currency != currency ||
        t.occurredAt.isAfter(now)) {
      continue;
    }
    total += t.amount.minorUnits;
    if (first == null || t.occurredAt.isBefore(first)) first = t.occurredAt;
  }
  if (first == null || total == 0) return null;
  final days = now.difference(first).inDays + 1;
  return Money(total * 30 ~/ (days < 30 ? 30 : days), currency);
}
