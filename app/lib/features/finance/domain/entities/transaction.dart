import 'package:meta/meta.dart';
import 'package:ordo/core/money/money.dart';

enum TransactionDirection { expense, income }

/// Where a transaction came from. Mirrors `transaction_source` in Postgres.
enum TransactionSource { manual, email, notification, scheduled }

/// Auto-captured transactions land as [pendingReview] until the user
/// confirms them. Mirrors `transaction_status` in Postgres.
enum TransactionStatus { confirmed, pendingReview }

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
    this.categoryId,
    this.merchant,
    this.note,
    this.externalRef,
  }) {
    if (amount.minorUnits <= 0) {
      throw ArgumentError.value(amount, 'amount', 'Must be positive');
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
  final String? accountId;
  final String? categoryId;
  final String? merchant;
  final String? note;

  /// Stable id from the capture source (e.g. Gmail message id) used to make
  /// ingestion idempotent.
  final String? externalRef;

  Money get signedAmount =>
      direction == TransactionDirection.expense ? -amount : amount;
}
