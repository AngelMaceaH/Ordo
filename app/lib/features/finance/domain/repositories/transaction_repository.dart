import 'package:ordo/features/finance/domain/entities/transaction.dart';

/// Port implemented by the data layer (local Drift DB synced with Supabase).
abstract interface class TransactionRepository {
  Stream<List<Transaction>> watchRange({
    required DateTime from,
    required DateTime to,
  });

  Future<void> save(Transaction transaction);

  Future<void> confirm(String transactionId);

  /// Soft delete, so the removal can sync across devices.
  Future<void> delete(String transactionId);
}
