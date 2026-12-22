import 'dart:async';
import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:ordo/core/data/local/app_database.dart';
import 'package:ordo/core/data/sync/sync_engine.dart';
import 'package:ordo/features/planning/domain/month_close.dart';
import 'package:ordo/features/planning/domain/planning.dart';
import 'package:ordo/features/planning/domain/planning_repository.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Reads from `local_docs`, writes to Supabase and then asks for a sync so
/// the change comes back into the local mirror.
final class PlanningStore implements PlanningRepository {
  PlanningStore(this._db, this._client, {required this.refresh});

  final AppDatabase _db;
  final SupabaseClient _client;

  /// Pulls server changes into the local mirror.
  final Future<void> Function() refresh;

  Stream<List<T>> _watch<T>(
    String kind,
    T Function(Map<String, dynamic>) parse,
  ) => (_db.select(_db.localDocs)..where((d) => d.kind.equals(kind)))
      .watch()
      .map(
        (rows) => [
          for (final r in rows)
            parse(jsonDecode(r.data) as Map<String, dynamic>),
        ],
      );

  @override
  Stream<List<Category>> watchCategories() => _watch(
    'categories',
    Category.fromRow,
  ).map((c) => c..sort((a, b) => a.name.compareTo(b.name)));

  @override
  Stream<List<Budget>> watchBudgets() => _watch('budgets', Budget.fromRow);

  @override
  Stream<List<RecurringPayment>> watchRecurring() => _watch(
    'recurring_payments',
    RecurringPayment.fromRow,
  ).map((r) => r..sort((a, b) => a.dayOfMonth.compareTo(b.dayOfMonth)));

  @override
  Stream<List<SavingsGoal>> watchGoals() => _watch(
    'savings_goals',
    SavingsGoal.fromRow,
  ).map((g) => g..sort((a, b) => a.name.compareTo(b.name)));

  @override
  Stream<List<CloseRecord>> watchCloses() =>
      _watch(SyncEngine.monthCloses, CloseRecord.fromJson);

  @override
  Future<void> recordClose(CloseRecord record) async {
    await _db
        .into(_db.localDocs)
        .insert(
          LocalDocsCompanion.insert(
            kind: SyncEngine.monthCloses,
            id: _day(record.month),
            data: jsonEncode(record.toJson()),
          ),
          mode: InsertMode.insertOrReplace,
        );
    unawaited(refresh());
  }

  @override
  Future<void> save(String table, Map<String, Object?> row) => _run(
    () => _client.from(table).upsert(row, onConflict: 'id'),
  );

  @override
  Future<void> remove(String table, String id) => _run(
    () => _client
        .from(table)
        .update({'deleted_at': DateTime.now().toUtc().toIso8601String()})
        .eq('id', id),
  );

  @override
  Future<void> setBudget(
    String categoryId,
    String currency,
    int? amountMinor,
  ) => _run(() async {
    if (amountMinor == null) {
      await _client
          .from('budgets')
          .update({'deleted_at': DateTime.now().toUtc().toIso8601String()})
          .eq('category_id', categoryId)
          .eq('currency', currency);
      return;
    }
    await _client.from('budgets').upsert({
      'user_id': _client.auth.currentUser?.id,
      'category_id': categoryId,
      'currency': currency,
      'amount_minor': amountMinor,
      'deleted_at': null,
    }, onConflict: 'user_id,category_id,currency');
  });

  @override
  Future<int> claimGoal(String goalId) async {
    final pct = await _call<int>(
      () async =>
          ((await _client.rpc<dynamic>(
                    'claim_goal_progress',
                    params: {'p_goal': goalId},
                  ))
                  as num)
              .toInt(),
    );
    await refresh();
    return pct;
  }

  @override
  Future<bool> claimChallenge(String code, DateTime period) => _call(
    () async =>
        (await _client.rpc<dynamic>(
          'claim_challenge',
          params: {'p_code': code, 'p_period': _day(period)},
        )) ==
        true,
  );

  @override
  Future<Map<String, int>> xpEarned(DateTime from, DateTime to) => _call(
    () async {
      final rows = await _client
          .from('xp_events')
          .select('kind, xp')
          .gte('created_at', from.toUtc().toIso8601String())
          .lt('created_at', to.toUtc().toIso8601String())
          .limit(5000);
      final result = <String, int>{};
      for (final r in rows) {
        final kind = r['kind'] as String;
        result[kind] = (result[kind] ?? 0) + (r['xp'] as num).toInt();
      }
      return result;
    },
  );

  static String _day(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-'
      '${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';

  Future<void> _run(Future<void> Function() op) async {
    await _call(op);
    await refresh();
  }

  static Future<T> _call<T>(Future<T> Function() op) async {
    try {
      return await op();
    } on PostgrestException catch (e) {
      final code = e.code ?? '';
      throw PlanningFailure(
        code.startsWith('22') || code.startsWith('23') || code == '42501'
            ? PlanningFailureReason.invalid
            : PlanningFailureReason.network,
        e,
      );
    } on Exception catch (e) {
      throw PlanningFailure(PlanningFailureReason.network, e);
    }
  }
}
