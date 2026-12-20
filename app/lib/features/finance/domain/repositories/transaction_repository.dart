import 'package:ordo/features/finance/domain/entities/transaction.dart';

/// Port implemented by the data layer (local DB synced with Supabase).
/// Writes are local-first and never wait for the network.
abstract interface class TransactionRepository {
  /// Most recent non-deleted transactions, newest first.
  Stream<List<Transaction>> watchRecent({int limit = 50});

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
