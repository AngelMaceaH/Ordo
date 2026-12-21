import 'package:ordo/core/money/money.dart';
import 'package:ordo/features/finance/domain/entities/account.dart';
import 'package:ordo/features/finance/domain/entities/transaction.dart';

/// External ref prefix of the installments created for loan [loanId].
String loanInstallmentRefPrefix(String loanId) => 'loan:$loanId:';

/// Current balance of every account: the stated balance plus the confirmed
/// movements after it, in the account's currency. Without a stated balance
/// the account starts at zero and every movement counts.
/// Debts are negative. Loans go down with each confirmed installment (the
/// installment itself is recorded on the account it is paid from) and never
/// go above zero.
Map<String, Money> computeBalances(
  Iterable<Account> accounts,
  Iterable<Transaction> transactions,
) {
  final confirmed = transactions
      .where((t) => t.status == TransactionStatus.confirmed)
      .toList();
  final result = <String, Money>{};
  for (final a in accounts) {
    final at = a.balance == null ? null : a.balanceAt;
    var minor = at == null ? 0 : a.balance!.minorUnits;
    bool after(Transaction t) =>
        (at == null || t.occurredAt.isAfter(at)) &&
        t.amount.currency == a.currency;

    if (a.kind == AccountKind.loan) {
      final prefix = loanInstallmentRefPrefix(a.id);
      for (final t in confirmed) {
        if (after(t) && (t.externalRef?.startsWith(prefix) ?? false)) {
          minor += t.amount.minorUnits;
        }
      }
      if (minor > 0) minor = 0;
    } else {
      for (final t in confirmed) {
        if (t.accountId != a.id || !after(t)) continue;
        minor += t.direction == TransactionDirection.income
            ? t.amount.minorUnits
            : -t.amount.minorUnits;
      }
    }
    result[a.id] = Money(minor, a.currency);
  }
  return result;
}

/// What the user has and owes, per currency.
final class NetWorth {
  const NetWorth(this.assets, this.debts);

  /// Sum of non-negative balances.
  final Money assets;

  /// Sum of negative balances, as a positive amount (what is owed).
  final Money debts;

  Money get net => assets - debts;
}

Map<Currency, NetWorth> netWorth(Map<String, Money> balances) {
  final assets = <Currency, int>{};
  final debts = <Currency, int>{};
  for (final m in balances.values) {
    if (m.minorUnits >= 0) {
      assets[m.currency] = (assets[m.currency] ?? 0) + m.minorUnits;
    } else {
      debts[m.currency] = (debts[m.currency] ?? 0) - m.minorUnits;
    }
  }
  return {
    for (final c in {...assets.keys, ...debts.keys})
      c: NetWorth(Money(assets[c] ?? 0, c), Money(debts[c] ?? 0, c)),
  };
}
