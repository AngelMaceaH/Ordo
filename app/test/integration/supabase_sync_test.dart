// End-to-end sync against a running Supabase (local stack). Skipped unless
// configured:
//   flutter test test/integration --dart-define=SUPABASE_URL=http://127.0.0.1:54321 --dart-define=SUPABASE_PUBLISHABLE_KEY=...
@Tags(['integration'])
library;

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ordo/core/data/local/app_database.dart';
import 'package:ordo/core/data/local/local_repositories.dart';
import 'package:ordo/core/data/sync/supabase_sync_remote.dart';
import 'package:ordo/core/data/sync/sync_engine.dart';
import 'package:ordo/core/money/money.dart';
import 'package:ordo/core/util/uuid.dart';
import 'package:ordo/features/finance/domain/entities/transaction.dart';
import 'package:ordo/features/planning/data/planning_store.dart';
import 'package:ordo/features/planning/domain/month_close.dart';
import 'package:supabase_flutter/supabase_flutter.dart'
    show AuthClientOptions, AuthFlowType, SupabaseClient;

const _url = String.fromEnvironment('SUPABASE_URL');
const _key = String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY');

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  test(
    'offline-first transaction syncs, earns XP and survives a reinstall',
    () async {
      final client = SupabaseClient(
        _url,
        _key,
        authOptions: const AuthClientOptions(
          authFlowType: AuthFlowType.implicit,
        ),
      );
      final email = 'it-${uuidV4().substring(0, 8)}@test.local';
      final auth = await client.auth.signUp(
        email: email,
        password: 'password123',
      );
      final userId = auth.user!.id;
      await client.rpc<void>(
        'complete_onboarding',
        params: {
          'p_display_name': 'IT',
          'p_currency': 'HNL',
          'p_account_name': 'Efectivo',
          'p_account_kind': 'cash',
        },
      );

      final db = AppDatabase(NativeDatabase.memory());
      final engine = SyncEngine(db, SupabaseSyncRemote(client));
      final repo = LocalTransactionRepository(db, onLocalChange: () {});

      // First sync brings the onboarding account down.
      await engine.sync();
      expect(engine.phase, SyncPhase.idle);
      final account = (await LocalAccountRepository(
        db,
      ).watchActive().first).single;

      final tx = Transaction(
        id: uuidV4(),
        userId: userId,
        direction: TransactionDirection.income,
        amount: Money.parse('150.50', Currency.hnl),
        occurredAt: DateTime.now(),
        source: TransactionSource.manual,
        status: TransactionStatus.confirmed,
        accountId: account.id,
        merchant: 'Venta',
      );
      await repo.save(tx);
      await engine.sync();
      // Pushing the same row twice is idempotent and awards XP once.
      await repo.save(tx);
      await engine.sync();
      expect(engine.phase, SyncPhase.idle);

      final stats = await LocalUserStatsRepository(db).watch().first;
      expect(stats.totalXp, 10);
      expect(stats.currentStreak, 1);

      // A fresh device pulls everything back.
      final db2 = AppDatabase(NativeDatabase.memory());
      final engine2 = SyncEngine(db2, SupabaseSyncRemote(client));
      await engine2.sync();
      final pulled = await LocalTransactionRepository(
        db2,
        onLocalChange: () {},
      ).watchRecent().first;
      expect(pulled.single.amount, Money.parse('150.50', Currency.hnl));
      expect(pulled.single.merchant, 'Venta');

      // A month closed on one device keeps its budgets on the other, which
      // closed it later with others.
      PlanningStore planning(AppDatabase on) =>
          PlanningStore(on, client, refresh: () async {});
      final food = uuidV4();
      CloseRecord december(int limit) => CloseRecord(
        month: DateTime(2026, 12),
        closedOn: DateTime(2026, 12, 30),
        limits: {food: limit},
      );
      await planning(db).recordClose(december(500));
      await engine.sync();
      await planning(db2).recordClose(december(900));
      await engine2.sync();
      expect(engine2.phase, SyncPhase.idle);
      for (final on in [db, db2]) {
        final record = (await planning(on).watchCloses().first).single;
        expect(record.limits, {food: 500});
        expect(record.closedOn, DateTime(2026, 12, 30));
      }

      await engine.dispose();
      await engine2.dispose();
      await db.close();
      await db2.close();
      await client.dispose();
    },
    skip: _url.isEmpty ? 'SUPABASE_URL not set' : false,
  );
}
