import 'package:meta/meta.dart';
import 'package:ordo/core/money/money.dart';
import 'package:ordo/features/finance/domain/entities/account.dart';
import 'package:ordo/features/finance/domain/entities/transaction.dart';

/// How much more can go on the credit card before it eats into the savings,
/// for who pays the card from the salary and saves the rest. In HNL minor
/// units.
@immutable
final class CardRoom {
  const CardRoom({
    required this.income,
    required this.saving,
    required this.loans,
    required this.offCard,
    required this.debt,
  });

  /// Monthly fixed income.
  final int income;

  /// What the budgets leave to save.
  final int saving;

  /// Loan installments paid from other accounts.
  final int loans;

  /// Usual spending with debit or cash.
  final int offCard;

  /// What the cards owe today.
  final int debt;

  /// The most the cards can owe when the salary arrives.
  int get limit {
    final left = income - saving - loans - offCard;
    return left < 0 ? 0 : left;
  }

  /// Negative when the cards already took from the savings.
  int get left => limit - debt;
}

/// Null when there is no card, fixed [income] or budget to work it out from.
///
/// [offCardByMonth] holds what each month spent off the cards (see
/// [offCardSpending]); the highest counts, so a month that just started
/// doesn't look cheap.
CardRoom? cardRoom({
  required int income,
  required int budgeted,
  required List<Account> accounts,
  required Map<String, Money> balances,
  required Iterable<int> offCardByMonth,
}) {
  final cards = _cards(accounts);
  if (income <= 0 || budgeted <= 0 || cards.isEmpty) return null;
  int owed(String id) {
    final minor = balances[id]?.minorUnits ?? 0;
    return minor < 0 ? -minor : 0;
  }

  var loans = 0;
  for (final a in accounts) {
    final installment = a.loanInstallment;
    if (a.kind != AccountKind.loan ||
        a.currency != Currency.hnl ||
        installment == null ||
        cards.contains(a.payFromAccountId)) {
      continue;
    }
    final debt = owed(a.id);
    final due = installment.minorUnits;
    loans += due < debt ? due : debt;
  }
  return CardRoom(
    income: income,
    saving: budgeted < income ? income - budgeted : 0,
    loans: loans,
    offCard: offCardByMonth.fold(0, (a, b) => a > b ? a : b),
    debt: cards.fold(0, (sum, id) => sum + owed(id)),
  );
}

/// What [month] spent in HNL without a credit card. Leaves out the
/// categories in [except]: loan installments, counted on their own, and
/// one-off emergencies.
int offCardSpending(
  Iterable<Transaction> month,
  List<Account> accounts, {
  Set<String> except = const {},
}) {
  final cards = _cards(accounts);
  return month
      .where(
        (t) =>
            t.direction == TransactionDirection.expense &&
            t.loan == null &&
            t.amount.currency == Currency.hnl &&
            !cards.contains(t.accountId) &&
            !except.contains(t.categoryId) &&
            !(t.externalRef?.startsWith('loan:') ?? false),
      )
      .fold(0, (sum, t) => sum + t.amount.minorUnits);
}

Set<String> _cards(List<Account> accounts) => {
  for (final a in accounts)
    if (a.kind == AccountKind.credit && a.currency == Currency.hnl) a.id,
};

/// The next day the salary arrives, after [today]. Short months use their
/// last day.
DateTime nextPayday(int dayOfMonth, DateTime today) {
  DateTime of(int month) {
    final last = DateTime(today.year, month + 1, 0).day;
    return DateTime(today.year, month, dayOfMonth > last ? last : dayOfMonth);
  }

  final now = DateTime(today.year, today.month, today.day);
  final here = of(today.month);
  return here.isAfter(now) ? here : of(today.month + 1);
}
