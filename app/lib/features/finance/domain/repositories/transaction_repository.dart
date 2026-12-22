import 'package:ordo/features/finance/domain/entities/transaction.dart';

/// Port implemented by the data layer (local DB synced with Supabase).
/// Writes are local-first and never wait for the network.
abstract interface class TransactionRepository {
  /// Most recent confirmed, non-deleted transactions, newest first.
  Stream<List<Transaction>> watchRecent({int limit = 50});

  /// Months (local time, day 1) that have at least one confirmed,
  /// non-deleted transaction, newest first.
  Stream<List<DateTime>> watchActiveMonths();

  /// Auto-captured transactions awaiting the user's confirmation.
  Stream<List<Transaction>> watchPendingReview();

  /// Non-deleted transactions with `from <= occurredAt < to`.
  Stream<List<Transaction>> watchRange({
    required DateTime from,
    required DateTime to,
  });

  /// Inserts or updates by id.
  Future<void> save(Transaction transaction);

  Future<void> confirm(String transactionId);

  /// Soft delete, so the removal can sync across devices.
  Future<void> delete(String transactionId);
}
