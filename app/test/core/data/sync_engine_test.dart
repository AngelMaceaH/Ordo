import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ordo/core/data/local/app_database.dart';
import 'package:ordo/core/data/local/doc_store.dart';
import 'package:ordo/core/data/local/local_repositories.dart';
import 'package:ordo/core/data/sync/supabase_sync_remote.dart';
import 'package:ordo/core/data/sync/sync_engine.dart';
import 'package:ordo/core/data/sync/sync_remote.dart';
import 'package:ordo/core/money/money.dart';
import 'package:ordo/features/finance/domain/entities/account.dart';
import 'package:ordo/features/finance/domain/entities/transaction.dart';
import 'package:ordo/features/planning/data/planning_store.dart';
import 'package:ordo/features/planning/domain/month_close.dart';
import 'package:supabase_flutter/supabase_flutter.dart' hide User;

const _user = 'u1';

final class FakeRemote implements SyncRemote {
  final List<List<Map<String, Object?>>> upserts = [];
  final List<String?> txSinceCalls = [];
  List<Map<String, dynamic>> serverTx = [];
  List<Map<String, dynamic>> serverAccounts = [];
  Map<String, dynamic>? stats;
  bool offline = false;
  Set<String> rejectIds = {};

  /// Tables the server does not have.
  Set<String> missing = {};
  void _need(String table) {
    if (missing.contains(table)) throw SyncUnsupported('42P01: $table');
  }

  Future<void> Function()? duringUpsert;

  @override
  Future<void> upsertTransactions(List<Map<String, Object?>> rows) async {
    if (offline) throw Exception('offline');
    await duringUpsert?.call();
    if (rows.any((r) => rejectIds.contains(r['id']))) {
      throw const SyncRejected('23514: check violation');
    }
    upserts.add(rows);
  }

  /// Rows of the other tables, in the order they were sent.
  final List<(String, Map<String, dynamic>)> docUpserts = [];
  Future<void> Function()? duringDocs;

  @override
  Future<void> upsertRows(
    String table,
    List<Map<String, dynamic>> rows,
  ) async {
    if (offline) throw Exception('offline');
    _need(table);
    await duringDocs?.call();
    if (rows.any((r) => rejectIds.contains(r['id']))) {
      throw const SyncRejected('23514: check violation');
    }
    docUpserts.addAll([for (final r in rows) (table, r)]);
  }

  /// What the server keeps of each month; the first close wins.
  final Map<String, Map<String, dynamic>> closes = {};

  @override
  Future<Map<String, dynamic>> recordMonthClose({
    required String month,
    required String closedOn,
    required Map<String, dynamic> limits,
  }) async {
    if (offline) throw Exception('offline');
    if (rejectIds.contains(month)) throw const SyncRejected('22023: invalid');
    return closes[month] ??= {
      'id': '00000000-0000-0000-0000-00000000c105',
      'month': month,
      'closed_on': closedOn,
      'limits': limits,
      'updated_at': '2026-12-30T00:00:00Z',
    };
  }

  @override
  Future<List<Map<String, dynamic>>> transactionsChangedSince(
    String? since, {
    required int limit,
  }) async {
    if (offline) throw Exception('offline');
    txSinceCalls.add(since);
    return _page(serverTx, since, limit);
  }

  @override
  Future<List<Map<String, dynamic>>> accountsChangedSince(
    String? since, {
    required int limit,
  }) async => _page(serverAccounts, since, limit);

  final Map<String, List<Map<String, dynamic>>> serverDocs = {};

  @override
  Future<List<Map<String, dynamic>>> rowsChangedSince(
    String table,
    String? since, {
    required int limit,
  }) async {
    _need(table);
    return _page(serverDocs[table] ?? const [], since, limit);
  }

  @override
  Future<Map<String, dynamic>?> userStats() async => stats;

  static List<Map<String, dynamic>> _page(
    List<Map<String, dynamic>> rows,
    String? since,
    int limit,
  ) {
    final filtered =
        rows
            .where(
              (r) =>
                  since == null ||
                  DateTime.parse(
                    r['updated_at'] as String,
                  ).isAfter(DateTime.parse(since)),
            )
            .toList()
          ..sort(
            (a, b) => (a['updated_at'] as String).compareTo(
              b['updated_at'] as String,
            ),
          );
    return filtered.take(limit).toList();
  }
}

Map<String, dynamic> serverRow(
  String id,
  String updatedAt, {
  int amount = 100,
}) => {
  'id': id,
  'user_id': _user,
  'account_id': null,
  'category_id': null,
  'direction': 'expense',
  'amount_minor': amount,
  'currency': 'HNL',
  'merchant': 'Server $id',
  'note': null,
  'occurred_at': '2026-12-01T10:00:00Z',
  'source': 'email',
  'status': 'pending_review',
  'external_ref': 'gmail-$id',
  'deleted_at': null,
  'updated_at': updatedAt,
};

Transaction manual(String id, {int amount = 15050}) => Transaction(
  id: id,
  userId: _user,
  direction: TransactionDirection.expense,
  amount: Money(amount, Currency.hnl),
  occurredAt: DateTime.utc(2026, 12, 20, 15),
  source: TransactionSource.manual,
  status: TransactionStatus.confirmed,
  merchant: 'Café',
);

void main() {
  late AppDatabase db;
  late FakeRemote remote;
  late SyncEngine engine;
  late LocalTransactionRepository repo;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    remote = FakeRemote();
    engine = SyncEngine(db, remote);
    repo = LocalTransactionRepository(db, onLocalChange: () {});
  });

  tearDown(() async {
    await engine.dispose();
    await db.close();
  });

  Future<TransactionRow> local(String id) => (db.select(
    db.localTransactions,
  )..where((r) => r.id.equals(id))).getSingle();

  group('push', () {
    test('uploads dirty rows in server format and clears dirty', () async {
      await repo.save(manual('t1'));
      await engine.sync();

      expect(remote.upserts, hasLength(1));
      final wire = remote.upserts.single.single;
      expect(wire['id'], 't1');
      expect(wire['amount_minor'], 15050);
      expect(wire['status'], 'confirmed');
      expect(wire['occurred_at'], '2026-12-20T15:00:00.000Z');
      expect((await local('t1')).dirty, isFalse);
      expect(engine.phase, SyncPhase.idle);
    });

    test('an edit made during the push stays dirty', () async {
      await repo.save(manual('t1'));
      remote.duringUpsert = () async {
        remote.duringUpsert = null;
        await repo.save(manual('t1', amount: 999));
      };
      await engine.sync();

      // Pushed again in the same run because of the re-edit.
      expect(remote.upserts.last.single['amount_minor'], 999);
      expect((await local('t1')).dirty, isFalse);
    });

    test('a rejected row is parked without blocking the others', () async {
      await repo.save(manual('bad'));
      await repo.save(manual('good'));
      remote.rejectIds = {'bad'};
      await engine.sync();

      expect(remote.upserts.expand((b) => b).map((r) => r['id']), ['good']);
      final bad = await local('bad');
      expect(bad.dirty, isTrue);
      expect(bad.syncError, contains('23514'));

      // Editing the row clears the error so it is retried.
      remote.rejectIds = {};
      await repo.save(manual('bad', amount: 1));
      await engine.sync();
      expect(remote.upserts.last.single['id'], 'bad');
    });

    test('offline keeps data locally and reports failure', () async {
      remote.offline = true;
      await repo.save(manual('t1'));
      await engine.sync();

      expect(engine.phase, SyncPhase.failed);
      expect((await local('t1')).dirty, isTrue);

      remote.offline = false;
      await engine.sync();
      expect((await local('t1')).dirty, isFalse);
    });
  });

  group('month closes', () {
    final december = CloseRecord(
      month: DateTime(2026, 12),
      closedOn: DateTime(2026, 12, 30),
      limits: const {'food': 500},
    );
    late PlanningStore store;

    setUp(() {
      // No request leaves: only the local side of the store is used.
      final client = SupabaseClient('http://localhost', 'key');
      addTearDown(client.dispose);
      store = PlanningStore(db, client, refresh: () async {});
    });

    Future<List<DocRow>> docs() => (db.select(
      db.localDocs,
    )..where((d) => d.kind.equals('month_closes'))).get();

    test('one made offline is kept and pushed later, once', () async {
      remote.offline = true;
      await store.recordClose(december);
      await engine.sync();
      expect((await store.watchCloses().first).single.limits, {'food': 500});

      remote.offline = false;
      await engine.sync();
      final pushed = remote.closes['2026-12-01']!;
      expect(pushed['closed_on'], '2026-12-30');
      expect((await docs()).single.id, pushed['id']);
      final record = (await store.watchCloses().first).single;
      expect(record.limits, {'food': 500});
      expect(record.month, december.month);
      expect(record.closedOn, december.closedOn);
    });

    test('the one another device made first stays', () async {
      remote.closes['2026-12-01'] = {
        'id': 'other',
        'month': '2026-12-01',
        'closed_on': '2026-12-30',
        'limits': {'food': 900},
        'updated_at': '2026-12-30T00:00:00Z',
      };
      await store.recordClose(december);
      await engine.sync();
      expect((await store.watchCloses().first).single.limits, {'food': 900});
    });

    test('a device without it receives it', () async {
      remote.serverDocs['month_closes'] = [
        {
          'id': 'other',
          'month': '2026-12-01',
          'closed_on': '2026-12-30',
          'limits': {'food': 900},
          'updated_at': '2026-12-30T00:00:00Z',
        },
      ];
      await engine.sync();
      expect((await store.watchCloses().first).single.limits, {'food': 900});
    });

    test('a rejected one stays here and does not stop the sync', () async {
      remote.rejectIds = {'2026-12-01'};
      await store.recordClose(december);
      await engine.sync();
      expect(engine.phase, SyncPhase.idle);
      expect(await store.watchCloses().first, hasLength(1));
    });
  });

  group('docs edited here', () {
    late DocStore store;
    const habit = {'id': 'h1', 'user_id': _user, 'name': 'Correr'};
    const log = {'id': 'h1:2026-12-22', 'user_id': _user, 'habit_id': 'h1'};

    setUp(() => store = DocStore(db, onLocalChange: () {}));

    Future<List<String>> shown(String kind) =>
        store.watch(kind, (r) => r['id'] as String).first;
    Future<List<PendingDocRow>> waiting() => db.select(db.pendingDocs).get();

    test('show offline and are pushed later, habits first', () async {
      remote.offline = true;
      await store.put('habit_logs', log);
      await store.put('habits', habit);
      await engine.sync();
      expect(await shown('habits'), ['h1']);
      expect(await waiting(), hasLength(2));

      remote.offline = false;
      await engine.sync();
      expect(remote.docUpserts.map((u) => u.$1), ['habits', 'habit_logs']);
      expect(remote.docUpserts.first.$2, {...habit, 'deleted_at': null});
      expect(await waiting(), isEmpty);
      expect(await shown('habit_logs'), ['h1:2026-12-22']);
    });

    test('a removal hides the row and reaches the server', () async {
      await store.put('habit_logs', log);
      await store.remove('habit_logs', log);
      expect(await shown('habit_logs'), isEmpty);
      await engine.sync();
      expect(remote.docUpserts.single.$2['deleted_at'], isNotNull);
    });

    test('an edit made during the push is pushed too', () async {
      await store.put('habits', habit);
      remote.duringDocs = () async {
        remote.duringDocs = null;
        await store.put('habits', {...habit, 'name': 'Nadar'});
      };
      await engine.sync();
      expect(await waiting(), hasLength(1));
      await engine.sync();
      expect(remote.docUpserts.last.$2['name'], 'Nadar');
      expect(await waiting(), isEmpty);
    });

    test('a refused one is parked without stopping the others', () async {
      remote.rejectIds = {'bad'};
      await store.put('habits', {...habit, 'id': 'bad'});
      await store.put('habits', habit);
      await engine.sync();
      expect(engine.phase, SyncPhase.idle);
      expect(remote.docUpserts.single.$2['id'], 'h1');
      expect((await waiting()).single.syncError, contains('23514'));
    });

    test('what the server has does not undo an unpushed edit', () async {
      remote.rejectIds = {'h1'}; // keeps it waiting through this sync
      await store.put('habits', {...habit, 'name': 'Nadar'});
      remote.serverDocs['habits'] = [
        {...habit, 'deleted_at': null, 'updated_at': '2026-12-20T10:00:00Z'},
        {
          ...habit,
          'id': 'h2',
          'deleted_at': null,
          'updated_at': '2026-12-20T10:00:01Z',
        },
      ];
      await engine.sync();
      final names = await store
          .watch('habits', (r) => '${r['id']} ${r['name']}')
          .first;
      expect(names, unorderedEquals(['h1 Nadar', 'h2 Correr']));
    });
  });

  group('a server without the newest tables', () {
    late DocStore store;
    const habit = {'id': 'h1', 'user_id': _user, 'name': 'Correr'};
    const log = {'id': 'h1:2026-12-22', 'user_id': _user, 'habit_id': 'h1'};

    setUp(() => store = DocStore(db, onLocalChange: () {}));

    test('still syncs everything else', () async {
      remote
        ..missing = {'training_plans'}
        ..serverTx = [serverRow('s1', '2026-12-20T10:00:00+00:00')]
        ..stats = {
          'user_id': _user,
          'total_xp': 120,
          'current_streak': 3,
          'longest_streak': 5,
        };
      await store.put('training_plans', {'id': _user, 'user_id': _user});
      await store.put('rewards', {'id': 'r1', 'user_id': _user});
      await engine.sync();

      expect(engine.phase, SyncPhase.partial);
      expect(remote.docUpserts.map((u) => u.$1), ['rewards']);
      expect((await local('s1')).status, 'pending_review');
      expect((await LocalUserStatsRepository(db).watch().first).totalXp, 120);

      remote.missing = {};
      await engine.sync();
      expect(engine.phase, SyncPhase.idle);
      expect(remote.docUpserts.last.$1, 'training_plans');
    });

    test('keeps the days of a habit it could not send', () async {
      remote.missing = {'habits'};
      await store.put('habits', habit);
      await store.put('habit_logs', log);
      await engine.sync();
      expect(remote.docUpserts, isEmpty);

      remote.missing = {};
      await engine.sync();
      expect(remote.docUpserts.map((u) => u.$1), ['habits', 'habit_logs']);
    });
  });

  test('opening the app gives a rejected row another chance', () async {
    await repo.save(manual('t1'));
    remote.rejectIds = {'t1'};
    await engine.sync();
    remote.rejectIds = {};
    await engine.sync();
    expect((await local('t1')).dirty, isTrue);

    final reopened = SyncEngine(db, remote);
    addTearDown(reopened.dispose);
    await reopened.sync();
    expect((await local('t1')).dirty, isFalse);
    expect((await local('t1')).syncError, isNull);
  });

  test('only what the server lacks counts as unsupported', () {
    Exception of(String code) =>
        syncErrorOf(PostgrestException(message: 'x', code: code));
    expect(of('42P01'), isA<SyncUnsupported>());
    expect(of('PGRST205'), isA<SyncUnsupported>());
    expect(of('PGRST301'), isA<PostgrestException>());
    expect(of('42501'), isA<PostgrestException>());
  });

  group('pull', () {
    test('inserts server rows and never overwrites unpushed edits', () async {
      await repo.save(manual('t1', amount: 777));
      remote
        ..offline = false
        ..rejectIds =
            {'t1'} // keep t1 dirty through this sync
        ..serverTx = [
          serverRow('t1', '2026-12-20T10:00:00.000001+00:00', amount: 1),
          serverRow('s1', '2026-12-20T10:00:01+00:00'),
        ];
      await engine.sync();

      expect((await local('t1')).amountMinor, 777);
      final s1 = await local('s1');
      expect(s1.status, 'pending_review');
      expect(s1.dirty, isFalse);
    });

    test('re-reads an overlap window before the stored cursor', () async {
      remote.serverTx = [serverRow('s1', '2026-12-20T10:00:00+00:00')];
      await engine.sync();
      await engine.sync();

      expect(remote.txSinceCalls.first, isNull);
      expect(
        DateTime.parse(remote.txSinceCalls.last!),
        DateTime.parse(
          '2026-12-20T10:00:00Z',
        ).subtract(SyncEngine.pullOverlap),
      );
    });

    test('pages without losing rows that share a timestamp', () async {
      final rows = <Map<String, dynamic>>[];
      for (var i = 0; i < SyncEngine.pullPageSize - 3; i++) {
        final ts = DateTime.utc(2026, 12).add(Duration(seconds: i));
        rows.add(serverRow('a$i', ts.toIso8601String()));
      }
      // A group of 10 rows from one server transaction straddles the page end.
      for (var i = 0; i < 10; i++) {
        rows.add(serverRow('g$i', '2026-12-10T00:00:00.000Z'));
      }
      remote.serverTx = rows;
      await engine.sync();

      final count = await db.localTransactions.count().getSingle();
      expect(count, rows.length);
    });

    test('pulls accounts and server-computed stats', () async {
      remote
        ..serverAccounts = [
          {
            'id': 'a1',
            'user_id': _user,
            'name': 'Efectivo',
            'kind': 'cash',
            'currency': 'HNL',
            'institution': null,
            'match_last4': <String>[],
            'loan_installment_minor': null,
            'payment_day': null,
            'pay_from_account_id': null,
            'archived_at': null,
            'updated_at': '2026-12-20T10:00:00+00:00',
          },
          {
            'id': 'a2',
            'user_id': _user,
            'name': 'Préstamo',
            'kind': 'loan',
            'currency': 'HNL',
            'institution': 'ELGA',
            'match_last4': ['1234', '5678'],
            'loan_installment_minor': 250000,
            'payment_day': 20,
            'pay_from_account_id': 'a1',
            'archived_at': null,
            'updated_at': '2026-12-20T10:00:00+00:00',
          },
        ]
        ..stats = {
          'user_id': _user,
          'total_xp': 120,
          'spent_xp': 50,
          'current_streak': 3,
          'longest_streak': 5,
          'last_activity_date': '2026-12-22',
        };
      await engine.sync();

      final stats = await LocalUserStatsRepository(db).watch().first;
      expect(stats.totalXp, 120);
      expect(stats.balance, 70);
      expect(stats.lastActivity, DateTime(2026, 12, 22));
      expect(stats.progress.level, 2);
      final accounts = await LocalAccountRepository(db).watchActive().first;
      expect(accounts.map((a) => a.name), ['Efectivo', 'Préstamo']);
      final loan = accounts.last;
      expect(loan.kind, AccountKind.loan);
      expect(loan.institution, 'ELGA');
      expect(loan.matchLast4, ['1234', '5678']);
      expect(loan.loanInstallment, const Money(250000, Currency.hnl));
      expect(loan.paymentDay, 20);
      expect(loan.payFromAccountId, 'a1');
    });
  });

  test('active months list only months with confirmed data', () async {
    Transaction tx(String id, DateTime at, TransactionStatus status) =>
        Transaction(
          id: id,
          userId: 'u1',
          direction: TransactionDirection.expense,
          amount: const Money(100, Currency.hnl),
          occurredAt: at,
          source: TransactionSource.manual,
          status: status,
        );
    await repo.save(
      tx('a', DateTime(2026, 11, 3), TransactionStatus.confirmed),
    );
    await repo.save(
      tx('b', DateTime(2026, 12, 9), TransactionStatus.confirmed),
    );
    await repo.save(
      tx('c', DateTime(2026, 12, 2), TransactionStatus.confirmed),
    );
    await repo.save(
      tx('d', DateTime(2027, 1, 2), TransactionStatus.pendingReview),
    );

    expect(await repo.watchActiveMonths().first, [
      DateTime(2026, 12),
      DateTime(2026, 11),
    ]);
  });

  test('captured rows wait in review until confirmed', () async {
    remote.serverTx = [serverRow('s1', '2026-12-20T10:00:00+00:00')];
    await engine.sync();

    final pending = (await repo.watchPendingReview().first).single;
    expect(pending.id, 's1');
    expect(pending.occurredAt.isUtc, isFalse);
    expect(pending.occurredAt.toUtc(), DateTime.utc(2026, 12, 1, 10));
    expect(await repo.watchRecent().first, isEmpty);

    await repo.confirm('s1');
    expect(await repo.watchPendingReview().first, isEmpty);
    expect((await repo.watchRecent().first).single.id, 's1');

    await engine.sync();
    final pushed = remote.upserts.last.single;
    expect(pushed['status'], 'confirmed');
    expect(pushed['source'], 'email');
    expect(pushed['external_ref'], 'gmail-s1');
  });

  test('soft delete is pushed and hidden locally', () async {
    await repo.save(manual('t1'));
    await engine.sync();
    await repo.delete('t1');
    await engine.sync();

    expect(remote.upserts.last.single['deleted_at'], isNotNull);
    expect(await repo.watchRecent().first, isEmpty);

    // Undo restores it.
    await repo.save(manual('t1'));
    expect(await repo.watchRecent().first, hasLength(1));
    await engine.sync();
    expect(remote.upserts.last.single['deleted_at'], isNull);
  });
}
