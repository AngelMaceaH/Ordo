import 'package:meta/meta.dart';
import 'package:ordo/core/money/money.dart';
import 'package:ordo/features/finance/domain/account_balances.dart';
import 'package:ordo/features/finance/domain/entities/account.dart';
import 'package:ordo/features/finance/domain/entities/transaction.dart';
import 'package:ordo/features/finance/domain/month_insights.dart';
import 'package:ordo/features/planning/domain/planning.dart';

/// What a card owed at a moment and what was paid to it since, in minor
/// units.
typedef CardDebt = ({int owed, int paid});

/// Works back from what [card] owes now ([owedNow], minor units): what was
/// charged from [charges] on is not of then, and what was paid from
/// [payments] on was.
CardDebt cardDebtAt(
  String card,
  int owedNow,
  Iterable<Transaction> transactions, {
  required DateTime charges,
  required DateTime payments,
}) {
  var paid = 0;
  var charged = 0;
  for (final t in transactions) {
    if (t.status != TransactionStatus.confirmed) continue;
    final effect = t.effectOn(card).minorUnits;
    if (effect > 0 && !t.occurredAt.isBefore(payments)) paid += effect;
    if (effect < 0 && !t.occurredAt.isBefore(charges)) charged -= effect;
  }
  final owed = owedNow + paid - charged;
  return (owed: owed < 0 ? 0 : owed, paid: paid);
}

/// A card to pay with the salary.
@immutable
final class PaydayCard {
  const PaydayCard({
    required this.account,
    required this.owed,
    required this.paid,
  });

  final Account account;

  /// When the salary came, in minor units.
  final int owed;

  /// Since then.
  final int paid;

  int get left => paid >= owed ? 0 : owed - paid;
}

/// A loan installment or a fixed payment due before the next salary, not
/// charged to a card.
@immutable
final class PaydayBill {
  const PaydayBill({
    required this.name,
    required this.due,
    required this.amount,
    required this.paid,
  });

  final String name;
  final DateTime due;
  final int amount;
  final bool paid;
}

/// How to share out a salary, for who pays the card with it and saves the
/// rest. In HNL minor units.
@immutable
final class PaydayPlan {
  const PaydayPlan({
    required this.payday,
    required this.expected,
    required this.salary,
    required this.cards,
    required this.bills,
    required this.offCard,
    required this.saved,
    this.savings,
  });

  final DateTime payday;

  /// The salary has not come yet: these are the figures of today.
  final bool expected;
  final int salary;
  final List<PaydayCard> cards;
  final List<PaydayBill> bills;

  /// Usual spending with debit or cash.
  final int offCard;

  /// Put into the savings since the payday.
  final int saved;

  /// Where to save; null without a savings account other than the one the
  /// salary comes to.
  final Account? savings;

  int get cardsOwed => cards.fold(0, (sum, c) => sum + c.owed);
  int get cardsLeft => cards.fold(0, (sum, c) => sum + c.left);
  int get billsTotal => bills.fold(0, (sum, b) => sum + b.amount);

  /// Negative when the salary does not reach for the rest.
  int get toSave => salary - cardsOwed - billsTotal - offCard;

  int get saveLeft => toSave > saved ? toSave - saved : 0;

  bool get cardsDone => cardsLeft == 0;

  /// A rounder amount than the one worked out counts too.
  bool get savingDone => toSave <= 0 || saved * 10 >= toSave * 9;

  /// What is left to do: paying and saving. The rest is only set aside.
  int get stepsLeft =>
      (cardsDone ? 0 : 1) + (savingDone || savings == null ? 0 : 1);
}

/// The plan for the salary of [payday], until the day of the [next] one.
/// [salaryAt] is when it was registered; null when it has not come. What stays
/// in [salaryAccount] is not saved yet, even when it is a savings account.
PaydayPlan paydayPlan({
  required DateTime payday,
  required DateTime next,
  required DateTime? salaryAt,
  required int salary,
  required List<Account> accounts,
  required Map<String, Money> balances,
  required Iterable<Transaction> transactions,
  required Iterable<RecurringPayment> recurring,
  required int offCard,
  String? salaryAccount,
  Account? savings,
}) {
  int owed(Account a) => -(balances[a.id]?.minorUnits ?? 0);
  final hnl = [
    for (final a in accounts)
      if (a.currency == Currency.hnl) a,
  ];
  final cards = [
    for (final a in hnl)
      if (a.kind == AccountKind.credit) a,
  ];
  final cardIds = {for (final c in cards) c.id};
  final confirmed = [
    for (final t in transactions)
      if (t.status == TransactionStatus.confirmed &&
          t.amount.currency == Currency.hnl)
        t,
  ];
  final refs = {for (final t in confirmed) ?t.externalRef};

  final bills = <PaydayBill>[];
  for (final p in upcomingPayments(hnl, payday)) {
    final a = p.account;
    if (a.kind != AccountKind.loan ||
        cardIds.contains(a.payFromAccountId) ||
        !p.due.isBefore(next)) {
      continue;
    }
    final month = '${p.due.year}-${p.due.month.toString().padLeft(2, '0')}';
    final paid = refs.contains('${loanInstallmentRefPrefix(a.id)}$month');
    final debt = owed(a);
    if (!paid && debt <= 0) continue;
    final amount = p.amount.minorUnits;
    bills.add(
      PaydayBill(
        name: a.name,
        due: p.due,
        amount: paid || amount < debt ? amount : debt,
        paid: paid,
      ),
    );
  }
  for (final r in recurring) {
    if (!r.active ||
        r.isIncome ||
        r.amount.currency != Currency.hnl ||
        cardIds.contains(r.accountId)) {
      continue;
    }
    final due = r.nextDue(payday);
    if (!due.isBefore(next)) continue;
    bills.add(
      PaydayBill(
        name: r.name,
        due: due,
        amount: r.amount.minorUnits,
        paid: refs.contains(r.refFor(due)),
      ),
    );
  }
  bills.sort((a, b) => a.due.compareTo(b.due));

  final savingIds = {
    for (final a in hnl)
      if (a.id != salaryAccount &&
          (a.kind == AccountKind.savings || a.kind == AccountKind.contribution))
        a.id,
  };
  return PaydayPlan(
    payday: payday,
    expected: salaryAt == null,
    salary: salary,
    cards: [
      for (final c in cards)
        if (salaryAt == null
                ? (owed: owed(c), paid: 0)
                : cardDebtAt(
                    c.id,
                    owed(c),
                    confirmed,
                    charges: salaryAt,
                    payments: payday,
                  )
            case final debt when debt.owed > 0)
          PaydayCard(account: c, owed: debt.owed, paid: debt.paid),
    ],
    bills: bills,
    offCard: offCard,
    saved: salaryAt == null
        ? 0
        : confirmed
              .where(
                (t) =>
                    t.isTransfer &&
                    !t.occurredAt.isBefore(payday) &&
                    savingIds.contains(t.toAccountId) &&
                    !savingIds.contains(t.accountId),
              )
              .fold(0, (sum, t) => sum + t.amount.minorUnits),
    savings: savings,
  );
}
