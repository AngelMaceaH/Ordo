import 'package:meta/meta.dart';
import 'package:ordo/core/money/money.dart';

/// A [transfer] moves money between two of the user's own accounts: it is
/// neither income nor spending. Mirrors `transaction_direction` in Postgres.
enum TransactionDirection { expense, income, transfer }

/// Where a transaction came from. Mirrors `transaction_source` in Postgres.
enum TransactionSource { manual, email, notification, scheduled }

/// Auto-captured transactions land as [pendingReview] until the user
/// confirms them. Mirrors `transaction_status` in Postgres.
enum TransactionStatus { confirmed, pendingReview }

/// Money the user lends ([lent], an expense) and gets back ([repaid], an
/// income). Neither counts as spending or earning. Mirrors `loan`.
enum LoanRole { lent, repaid }

@immutable
final class Transaction {
  Transaction({
    required this.id,
    required this.userId,
    required this.direction,
    required this.amount,
    required this.occurredAt,
    required this.source,
    required this.status,
    this.accountId,
    this.toAccountId,
    this.loan,
    this.counterparty,
    this.loanDueOn,
    this.installments,
    this.categoryId,
    this.merchant,
    this.note,
    this.externalRef,
  }) {
    if (amount.minorUnits <= 0) {
      throw ArgumentError.value(amount, 'amount', 'Must be positive');
    }
    if (direction != TransactionDirection.transfer && toAccountId != null) {
      throw ArgumentError.value(toAccountId, 'toAccountId', 'Only transfers');
    }
    if (loan != null &&
        (loan == LoanRole.lent) !=
            (direction == TransactionDirection.expense)) {
      throw ArgumentError.value(
        loan,
        'loan',
        'Lent is an expense, repaid an income',
      );
    }
    if (loan != null && (direction == TransactionDirection.transfer)) {
      throw ArgumentError.value(loan, 'loan', 'Not on transfers');
    }
    if (installments != null &&
        (installments! < 2 ||
            installments! > 60 ||
            direction != TransactionDirection.expense ||
            loan != null)) {
      throw ArgumentError.value(installments, 'installments', '2-60, expenses');
    }
    if (loanDueOn != null && loan != LoanRole.lent) {
      throw ArgumentError.value(loanDueOn, 'loanDueOn', 'Only for loans');
    }
    if ((loan == null) != (counterparty == null)) {
      throw ArgumentError.value(counterparty, 'counterparty', 'Goes with loan');
    }
    if (toAccountId != null && toAccountId == accountId) {
      throw ArgumentError.value(toAccountId, 'toAccountId', 'Same account');
    }
  }

  final String id;
  final String userId;
  final TransactionDirection direction;

  /// Always positive; [direction] carries the sign.
  final Money amount;
  final DateTime occurredAt;
  final TransactionSource source;
  final TransactionStatus status;

  /// The account the money leaves (or, for income, arrives at).
  final String? accountId;

  /// Where a [TransactionDirection.transfer] puts the money. A captured
  /// transfer may lack it until the user reviews it.
  final String? toAccountId;

  /// Set when this movement lends money or gets a loan back.
  final LoanRole? loan;

  /// Who the money was lent to or who paid it back; set with [loan].
  final String? counterparty;

  /// Day the user expects a [LoanRole.lent] loan to be paid back.
  final DateTime? loanDueOn;

  /// Months a card purchase is paid over; its spending is spread across
  /// them, from the month after the purchase.
  final int? installments;
  final String? categoryId;
  final String? merchant;
  final String? note;

  /// Stable id from the capture source (e.g. Gmail message id) used to make
  /// ingestion idempotent.
  final String? externalRef;

  bool get isTransfer => direction == TransactionDirection.transfer;

  /// Whether it counts as the month's spending or earning: transfers and
  /// personal loans don't.
  /// Purchases in installments count through their monthly shares instead
  /// (see `spreadInstallments`).
  bool get countsInTotals =>
      !isTransfer && loan == null && installments == null;

  /// Effect on the user's total money: transfers net to zero.
  Money get signedAmount => switch (direction) {
    TransactionDirection.expense => -amount,
    TransactionDirection.income => amount,
    TransactionDirection.transfer => Money(0, amount.currency),
  };

  /// Effect on the balance of [account].
  Money effectOn(String account) => switch (direction) {
    TransactionDirection.expense when accountId == account => -amount,
    TransactionDirection.income when accountId == account => amount,
    TransactionDirection.transfer when accountId == account => -amount,
    TransactionDirection.transfer when toAccountId == account => amount,
    _ => Money(0, amount.currency),
  };
}
