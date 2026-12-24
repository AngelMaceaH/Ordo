import 'package:meta/meta.dart';
import 'package:ordo/core/money/money.dart';
import 'package:ordo/features/finance/domain/entities/transaction.dart';
import 'package:ordo/features/finance/domain/movement_filter.dart';

/// What one person has borrowed from the user, in one currency.
@immutable
final class PersonalLoan {
  const PersonalLoan({
    required this.person,
    required this.lent,
    required this.repaid,
    required this.lastAt,
    this.movements = const [],
    this.credit = 0,
  });

  /// The name as first written.
  final String person;
  final Money lent;
  final Money repaid;
  final DateTime lastAt;

  /// Part of [repaid], in minor units, that comes from paying back more than
  /// was owed on earlier loans, not among [movements].
  final int credit;

  /// The loans and repayments with this person, newest first.
  final List<Transaction> movements;

  /// Still owed; zero once paid back (or overpaid).
  Money get pending {
    final left = lent - repaid;
    return left.minorUnits > 0 ? left : Money(0, lent.currency);
  }

  bool get isSettled => pending.minorUnits == 0;

  /// The earliest day the user expects to be paid back, among the loans
  /// that have one.
  DateTime? get dueOn {
    DateTime? due;
    for (final t in movements) {
      final d = t.loanDueOn;
      if (d != null && (due == null || d.isBefore(due))) due = d;
    }
    return due;
  }
}

/// Loans per person and currency from confirmed movements, those still owed
/// first (largest first), then the settled ones (most recent first). Names
/// match ignoring case and accents.
List<PersonalLoan> personalLoans(Iterable<Transaction> transactions) {
  final byKey = <(String, Currency), PersonalLoan>{};
  for (final t in transactions) {
    final role = t.loan;
    final name = t.counterparty?.trim();
    if (role == null ||
        name == null ||
        name.isEmpty ||
        t.status != TransactionStatus.confirmed) {
      continue;
    }
    final c = t.amount.currency;
    final key = (foldForSearch(name), c);
    final p =
        byKey[key] ??
        PersonalLoan(
          person: name,
          lent: Money(0, c),
          repaid: Money(0, c),
          lastAt: t.occurredAt,
        );
    byKey[key] = PersonalLoan(
      person: p.person,
      lent: role == LoanRole.lent ? p.lent + t.amount : p.lent,
      repaid: role == LoanRole.repaid ? p.repaid + t.amount : p.repaid,
      lastAt: t.occurredAt.isAfter(p.lastAt) ? t.occurredAt : p.lastAt,
      movements: [...p.movements, t],
    );
  }
  final loans = [
    for (final l in byKey.values)
      PersonalLoan(
        person: l.person,
        lent: l.lent,
        repaid: l.repaid,
        lastAt: l.lastAt,
        movements: l.movements.toList()
          ..sort((a, b) => b.occurredAt.compareTo(a.occurredAt)),
      ),
  ];
  return loans..sort((a, b) {
    if (a.isSettled != b.isSettled) return a.isSettled ? 1 : -1;
    if (!a.isSettled) {
      final byAmount = b.pending.minorUnits.compareTo(a.pending.minorUnits);
      if (byAmount != 0) return byAmount;
    }
    return b.lastAt.compareTo(a.lastAt);
  });
}

/// Splits [loans] into the ones to show in a month that started on [from]
/// and what was already paid back before it, most recent first. Someone who
/// borrowed again after paying everything back is in both. The amounts still
/// owed don't change.
({List<PersonalLoan> current, List<PersonalLoan> past}) splitSettledLoans(
  List<PersonalLoan> loans,
  DateTime from,
) {
  final current = <PersonalLoan>[];
  final past = <PersonalLoan>[];
  for (final loan in loans) {
    // Everything up to here, in order of time, was paid back before [from].
    var settled = 0;
    var owed = 0;
    final oldestFirst = loan.movements.reversed.toList();
    for (final (i, t) in oldestFirst.indexed) {
      if (!t.occurredAt.isBefore(from)) break;
      owed += t.loan == LoanRole.lent
          ? t.amount.minorUnits
          : -t.amount.minorUnits;
      if (owed <= 0) settled = i + 1;
    }
    final before = oldestFirst.sublist(0, settled);
    final after = oldestFirst.sublist(settled);
    if (after.isEmpty) {
      past.add(loan);
    } else if (before.isEmpty || after.every((t) => t.loan != LoanRole.lent)) {
      // Money that came back late still belongs to the earlier loan.
      current.add(loan);
    } else {
      final old = _part(loan, before);
      past.add(old);
      current.add(
        _part(
          loan,
          after,
          credit: old.repaid.minorUnits - old.lent.minorUnits,
        ),
      );
    }
  }
  return (
    current: current,
    past: past..sort((a, b) => b.lastAt.compareTo(a.lastAt)),
  );
}

/// [loan] with only [movements], oldest first.
PersonalLoan _part(
  PersonalLoan loan,
  List<Transaction> movements, {
  int credit = 0,
}) {
  int sum(LoanRole role) => movements
      .where((t) => t.loan == role)
      .fold(0, (total, t) => total + t.amount.minorUnits);
  final currency = loan.lent.currency;
  return PersonalLoan(
    person: loan.person,
    lent: Money(sum(LoanRole.lent), currency),
    repaid: Money(sum(LoanRole.repaid) + credit, currency),
    lastAt: movements.last.occurredAt,
    movements: movements.reversed.toList(),
    credit: credit,
  );
}
