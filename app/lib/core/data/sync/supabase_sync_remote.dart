import 'package:ordo/core/data/sync/sync_remote.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

final class SupabaseSyncRemote implements SyncRemote {
  SupabaseSyncRemote(this._client);

  final SupabaseClient _client;

  static const _txColumns =
      'id, user_id, account_id, to_account_id, category_id, direction, '
      'amount_minor, currency, merchant, note, occurred_at, source, status, '
      'external_ref, loan, counterparty, installments, loan_due_on, '
      'deleted_at, '
      'updated_at';

  static const _accountColumns =
      'id, user_id, name, kind, currency, institution, match_last4, '
      'loan_installment_minor, payment_day, statement_day, '
      'pay_from_account_id, '
      'balance_minor, balance_at, archived_at, '
      'updated_at';

  @override
  Future<void> upsertTransactions(List<Map<String, Object?>> rows) async {
    try {
      await _client.from('transactions').upsert(rows, onConflict: 'id');
    } on PostgrestException catch (e) {
      // SQLSTATE classes 22 (data exception) and 23 (integrity violation) are
      // problems with the row itself; anything else is worth retrying.
      final code = e.code ?? '';
      if (code.startsWith('22') || code.startsWith('23')) {
        throw SyncRejected('${e.code}: ${e.message}');
      }
      rethrow;
    }
  }

  @override
  Future<List<Map<String, dynamic>>> transactionsChangedSince(
    String? since, {
    required int limit,
  }) => _changedSince('transactions', _txColumns, since, limit);

  @override
  Future<List<Map<String, dynamic>>> accountsChangedSince(
    String? since, {
    required int limit,
  }) => _changedSince('accounts', _accountColumns, since, limit);

  @override
  Future<List<Map<String, dynamic>>> rowsChangedSince(
    String table,
    String? since, {
    required int limit,
  }) => _changedSince(table, '*', since, limit);

  @override
  Future<Map<String, dynamic>?> userStats() => _client
      .from('user_stats')
      .select('user_id, total_xp, current_streak, longest_streak')
      .maybeSingle();

  Future<List<Map<String, dynamic>>> _changedSince(
    String table,
    String columns,
    String? since,
    int limit,
  ) {
    var query = _client.from(table).select(columns);
    if (since != null) query = query.gt('updated_at', since);
    return query.order('updated_at').limit(limit);
  }
}
