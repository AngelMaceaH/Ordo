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
  });

  /// The name as first written.
  final String person;
  final Money lent;
  final Money repaid;
  final DateTime lastAt;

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
