import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ordo/core/data/local/app_database.dart';
import 'package:ordo/core/data/local/doc_store.dart';
import 'package:ordo/core/data/local/local_repositories.dart';
import 'package:ordo/core/data/sync/supabase_sync_remote.dart';
import 'package:ordo/core/data/sync/sync_engine.dart';
import 'package:ordo/features/auth/presentation/session_providers.dart';
import 'package:ordo/features/capture/domain/notification_uploader.dart';
import 'package:ordo/features/capture/presentation/notification_providers.dart';
import 'package:ordo/features/finance/domain/repositories/account_repository.dart';
import 'package:ordo/features/finance/domain/repositories/transaction_repository.dart';
import 'package:ordo/features/fitness/data/local_fitness_repository.dart';
import 'package:ordo/features/fitness/domain/fitness_repository.dart';
import 'package:ordo/features/gamification/domain/user_stats.dart';
import 'package:ordo/features/life/data/local_life_repository.dart';
import 'package:ordo/features/life/domain/life_goal.dart';
import 'package:ordo/features/planning/data/planning_store.dart';
import 'package:ordo/features/planning/domain/planning_repository.dart';
import 'package:ordo/features/rewards/data/reward_store.dart';
import 'package:ordo/features/rewards/domain/reward.dart';

/// Id of the signed-in user. Throws when signed out; user-scoped providers
/// below are only read from screens behind the session gate.
final currentUserIdProvider = Provider<String>((ref) {
  final user = ref.watch(authUserProvider).value;
  if (user == null) throw StateError('No signed-in user');
  return user.id;
});

final databaseProvider = Provider<AppDatabase>((ref) {
  final db = AppDatabase.forUser(ref.watch(currentUserIdProvider));
  ref.onDispose(db.close);
  return db;
});

final syncControllerProvider = Provider<SyncController>((ref) {
  final engine = SyncEngine(
    ref.watch(databaseProvider),
    SupabaseSyncRemote(ref.watch(supabaseClientProvider)),
  );
  final uploader = ref.watch(notificationUploaderProvider);
  final controller = SyncController(
    engine,
    // First, so the pull that follows brings the new movements.
    beforeSync: uploader?.upload,
  )..start();
  ref.onDispose(controller.dispose);
  return controller;
});

final syncPhaseProvider = StreamProvider<SyncPhase>((ref) {
  final controller = ref.watch(syncControllerProvider);
  return controller.engine.phases;
});

final transactionRepositoryProvider = Provider<TransactionRepository>((ref) {
  final sync = ref.watch(syncControllerProvider);
  return LocalTransactionRepository(
    ref.watch(databaseProvider),
    onLocalChange: sync.requestSync,
  );
});

final accountRepositoryProvider = Provider<AccountRepository>(
  (ref) => LocalAccountRepository(ref.watch(databaseProvider)),
);

final planningRepositoryProvider = Provider<PlanningRepository>(
  (ref) => PlanningStore(
    ref.watch(databaseProvider),
    ref.watch(supabaseClientProvider),
    refresh: ref.watch(syncControllerProvider).syncNow,
  ),
);

final _docStoreProvider = Provider<DocStore>(
  (ref) => DocStore(
    ref.watch(databaseProvider),
    onLocalChange: ref.watch(syncControllerProvider).requestSync,
  ),
);

final fitnessRepositoryProvider = Provider<FitnessRepository>(
  (ref) => LocalFitnessRepository(
    ref.watch(_docStoreProvider),
    ref.watch(currentUserIdProvider),
  ),
);

final lifeRepositoryProvider = Provider<LifeRepository>(
  (ref) => LocalLifeRepository(
    ref.watch(_docStoreProvider),
    ref.watch(currentUserIdProvider),
  ),
);

final rewardsRepositoryProvider = Provider<RewardsRepository>(
  (ref) => RewardStore(
    ref.watch(_docStoreProvider),
    ref.watch(supabaseClientProvider),
    ref.watch(currentUserIdProvider),
    refresh: ref.watch(syncControllerProvider).syncNow,
  ),
);

final userStatsRepositoryProvider = Provider<UserStatsRepository>(
  (ref) => LocalUserStatsRepository(ref.watch(databaseProvider)),
);

/// Sends the bank notifications read by the phone; null off Android.
final notificationUploaderProvider = Provider<NotificationUploader?>((ref) {
  final device = ref.watch(deviceNotificationsProvider);
  if (device == null) return null;
  return NotificationUploader(
    device,
    ref.watch(notificationInboxProvider),
    ref.watch(currentUserIdProvider),
  );
});

/// Decides *when* to sync: at start, when the app comes back to the front,
/// shortly after local writes (debounced), periodically while the app is
/// open, and on demand.
final class SyncController {
  SyncController(this.engine, {this.beforeSync});

  final SyncEngine engine;

  /// Runs before each sync. Must not throw.
  final Future<void> Function()? beforeSync;

  static const Duration debounce = Duration(milliseconds: 800);
  static const Duration interval = Duration(minutes: 2);

  Timer? _debounce;
  Timer? _periodic;
  AppLifecycleListener? _lifecycle;

  void start() {
    unawaited(syncNow());
    _periodic = Timer.periodic(interval, (_) => syncNow());
    _lifecycle = AppLifecycleListener(onResume: syncNow);
  }

  void requestSync() {
    _debounce?.cancel();
    _debounce = Timer(debounce, syncNow);
  }

  Future<void> syncNow() async {
    await beforeSync?.call();
    await engine.sync();
  }

  void dispose() {
    _debounce?.cancel();
    _periodic?.cancel();
    _lifecycle?.dispose();
    unawaited(engine.dispose());
  }
}
