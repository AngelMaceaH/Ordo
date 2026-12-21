import 'package:meta/meta.dart';
import 'package:ordo/core/money/money.dart';

/// Mirrors `account_kind` in Postgres.
enum AccountKind {
  cash,
  debit,
  credit,
  savings,

  /// Aportaciones: money only goes in.
  contribution,
  loan,
}

@immutable
final class Account {
  const Account({
    required this.id,
    required this.name,
    required this.kind,
    required this.currency,
    this.institution,
    this.matchLast4 = const [],
    this.loanInstallment,
    this.paymentDay,
    this.payFromAccountId,
    this.balance,
    this.balanceAt,
  });

  final String id;
  final String name;
  final AccountKind kind;
  final Currency currency;

  /// Bank or cooperative, e.g. "BAC". Null for cash.
  final String? institution;

  /// Last 4 digits of the account number and/or cards, used to match bank
  /// emails to this account.
  final List<String> matchLast4;

  /// Loans only: monthly installment and day of the month it is charged.
  final Money? loanInstallment;
  final int? paymentDay;

  /// Loans only: account the installment is paid from.
  final String? payFromAccountId;

  /// Balance the user stated (debts negative) and when; movements after
  /// [balanceAt] are added on top. Null when never set.
  final Money? balance;
  final DateTime? balanceAt;

  /// Money owed rather than held: shown as a debt.
  bool get isDebt => kind == AccountKind.credit || kind == AccountKind.loan;
}
