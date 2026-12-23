import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:ordo/app/appearance.dart';
import 'package:ordo/app/privacy.dart';
import 'package:ordo/app/router.dart';
import 'package:ordo/app/theme.dart';
import 'package:ordo/core/data/data_providers.dart';
import 'package:ordo/core/data/sync/sync_engine.dart';
import 'package:ordo/core/money/money.dart';
import 'package:ordo/core/util/dates.dart';
import 'package:ordo/features/advisor/domain/advice.dart';
import 'package:ordo/features/advisor/presentation/advisor_providers.dart';
import 'package:ordo/features/auth/domain/auth_repository.dart';
import 'package:ordo/features/auth/domain/session_status.dart';
import 'package:ordo/features/auth/presentation/session_providers.dart';
import 'package:ordo/features/capture/presentation/capture_settings.dart';
import 'package:ordo/features/capture/presentation/kash_settings.dart';
import 'package:ordo/features/capture/presentation/notification_providers.dart';
import 'package:ordo/features/finance/domain/entities/account.dart';
import 'package:ordo/features/finance/domain/entities/transaction.dart';
import 'package:ordo/features/finance/domain/repositories/transaction_repository.dart';
import 'package:ordo/features/finance/presentation/finance_providers.dart';
import 'package:ordo/features/fitness/domain/bedtime.dart';
import 'package:ordo/features/fitness/domain/checkin.dart';
import 'package:ordo/features/fitness/domain/fitness_repository.dart';
import 'package:ordo/features/fitness/domain/habit.dart';
import 'package:ordo/features/fitness/domain/habit_reminder.dart';
import 'package:ordo/features/fitness/domain/sleep_night.dart';
import 'package:ordo/features/fitness/domain/training_plan.dart';
import 'package:ordo/features/fitness/domain/water_reminder.dart';
import 'package:ordo/features/fitness/domain/weight.dart';
import 'package:ordo/features/fitness/presentation/bedtime_card.dart';
import 'package:ordo/features/fitness/presentation/fitness_providers.dart';
import 'package:ordo/features/fitness/presentation/reminder_providers.dart';
import 'package:ordo/features/fitness/presentation/sleep_detection.dart';
import 'package:ordo/features/fitness/presentation/water_reminder_card.dart';
import 'package:ordo/features/gamification/domain/user_stats.dart';
import 'package:ordo/features/home_widgets/domain/home_widgets.dart';
import 'package:ordo/features/home_widgets/presentation/home_widget_providers.dart';
import 'package:ordo/features/life/domain/life_goal.dart';
import 'package:ordo/features/lock/domain/device_auth.dart';
import 'package:ordo/features/lock/presentation/lock_gate.dart';
import 'package:ordo/features/lock/presentation/lock_providers.dart';
import 'package:ordo/features/planning/domain/month_close.dart';
import 'package:ordo/features/planning/domain/payment_reminder.dart';
import 'package:ordo/features/planning/domain/planning.dart';
import 'package:ordo/features/planning/domain/planning_repository.dart';
import 'package:ordo/features/planning/presentation/payment_reminder_card.dart';
import 'package:ordo/features/planning/presentation/planning_providers.dart';
import 'package:ordo/features/profile/domain/profile.dart';
import 'package:ordo/features/rewards/domain/reward.dart';
import 'package:ordo/features/updates/domain/update_ports.dart';
import 'package:ordo/features/updates/presentation/update_providers.dart';

/// Sets up dates in Spanish and the app's font: without it tests measure text
/// with wide placeholder letters that never fit.
Future<void> loadSampleApp() async {
  await initializeDateFormatting('es');
  final font = FontLoader('Sora')
    ..addFont(rootBundle.load('assets/fonts/Sora.ttf'));
  await font.load();
}

/// Every route of the signed-in app.
const List<String> sampleRoutes = [
  AppRoutes.home,
  AppRoutes.pending,
  AppRoutes.advisor,
  AppRoutes.movements,
  AppRoutes.reports,
  AppRoutes.accounts,
  AppRoutes.loans,
  AppRoutes.budget,
  AppRoutes.recurring,
  AppRoutes.goals,
  AppRoutes.monthClose,
  AppRoutes.payday,
  AppRoutes.fitness,
  AppRoutes.fitnessTraining,
  AppRoutes.fitnessSleep,
  AppRoutes.fitnessFood,
  AppRoutes.fitnessProgress,
  AppRoutes.rewards,
  AppRoutes.level,
  AppRoutes.life,
  AppRoutes.lifeDone,
  AppRoutes.settings,
];

Money _l(int minor) => Money(minor, Currency.hnl);

const _accounts = [
  Account(
    id: 'bac',
    name: 'Cuenta de ahorro',
    kind: AccountKind.savings,
    currency: Currency.hnl,
    institution: 'BAC',
    matchLast4: ['5030'],
  ),
  Account(
    id: 'visa',
    name: 'Visa Clásica',
    kind: AccountKind.credit,
    currency: Currency.hnl,
    institution: 'BAC',
    matchLast4: ['1234'],
    paymentDay: 24,
    statementDay: 5,
  ),
  Account(
    id: 'coop',
    name: 'Aportaciones',
    kind: AccountKind.contribution,
    currency: Currency.hnl,
    institution: 'Cooperativa',
  ),
  Account(
    id: 'cash',
    name: 'Efectivo',
    kind: AccountKind.cash,
    currency: Currency.hnl,
  ),
];

const _categories = [
  Category(id: 'food', name: 'Comida', icon: 'restaurant', isDefault: true),
  Category(id: 'fun', name: 'Entretenimiento', icon: 'movie', isDefault: true),
];

/// Made-up movements of the last weeks, newest first.
List<Transaction> sampleMovements() {
  final now = DateTime.now();
  Transaction tx(
    int daysAgo,
    String merchant,
    int minor, {
    TransactionDirection direction = TransactionDirection.expense,
    TransactionStatus status = TransactionStatus.confirmed,
    String account = 'bac',
    String? category,
    LoanRole? loan,
    String? person,
  }) => Transaction(
    id: '$merchant$daysAgo',
    userId: 'u',
    direction: direction,
    amount: _l(minor),
    occurredAt: now.subtract(Duration(days: daysAgo, minutes: 5)),
    source: TransactionSource.manual,
    status: status,
    merchant: merchant,
    accountId: account,
    categoryId: category,
    loan: loan,
    counterparty: person,
  );
  const income = TransactionDirection.income;
  const pending = TransactionStatus.pendingReview;
  return [
    tx(0, 'SUPERMERCADO LA COLONIA', 184550, category: 'food'),
    tx(0, 'UBER TRIP', 14500, status: pending),
    tx(1, 'Transferencia recibida', 250000, direction: income, status: pending),
    tx(1, 'FARMACIA KIELSA', 42000, account: 'visa'),
    tx(2, 'Netflix', 35000, category: 'fun', account: 'visa'),
    tx(4, 'ESPRESSO AMERICANO', 12500, category: 'food'),
    tx(6, 'PUMA GASOLINERA', 95000, account: 'visa'),
    tx(7, 'Salario', 2850000, direction: income),
    tx(9, 'Diunsa', 1249900, account: 'visa'),
    tx(12, 'Préstamo a Carlos', 300000, loan: LoanRole.lent, person: 'Carlos'),
    tx(15, 'PIZZA HUT', 48900, category: 'food'),
    tx(35, 'Salario', 2850000, direction: income),
    tx(36, 'Diunsa', 780000, category: 'fun'),
  ];
}

/// In-memory movements.
final class FakeTransactions implements TransactionRepository {
  FakeTransactions(this.all);

  final List<Transaction> all;
  final _saved = StreamController<void>.broadcast();

  List<Transaction> get _confirmed => [
    for (final t in all)
      if (t.status == TransactionStatus.confirmed) t,
  ];

  @override
  Stream<List<Transaction>> watchRecent({int limit = 50}) =>
      Stream.value(_confirmed.take(limit).toList());

  @override
  Stream<List<DateTime>> watchActiveMonths() => Stream.value(
    {
      for (final t in _confirmed)
        DateTime(t.occurredAt.year, t.occurredAt.month),
    }.toList(),
  );

  @override
  Stream<List<Transaction>> watchPendingReview() => Stream.value([
    for (final t in all)
      if (t.status == TransactionStatus.pendingReview) t,
  ]);

  @override
  Stream<List<Transaction>> watchRange({
    required DateTime from,
    required DateTime to,
  }) async* {
    List<Transaction> now() => [
      for (final t in all)
        if (!t.occurredAt.isBefore(from) && t.occurredAt.isBefore(to)) t,
    ];
    yield now();
    yield* _saved.stream.map((_) => now());
  }

  @override
  Future<void> save(Transaction transaction) async {
    all.add(transaction);
    _saved.add(null);
  }

  final confirmed = <String>[];

  @override
  Future<void> confirm(String transactionId) async =>
      confirmed.add(transactionId);
  @override
  Future<void> delete(String transactionId) async {}
}

final class _Planning implements PlanningRepository {
  _Planning({required this.empty});

  final bool empty;

  @override
  Stream<List<Category>> watchCategories() => Stream.value(_categories);
  @override
  Stream<List<Budget>> watchBudgets() => Stream.value([
    if (!empty) ...[
      Budget(id: 'b1', categoryId: 'food', amount: _l(600000)),
      Budget(id: 'b2', categoryId: 'fun', amount: _l(30000)),
    ],
  ]);
  @override
  Stream<List<RecurringPayment>> watchRecurring() => Stream.value([
    if (!empty) ...[
      RecurringPayment(
        id: 'r1',
        name: 'Netflix',
        direction: TransactionDirection.expense,
        amount: _l(35000),
        dayOfMonth: 15,
        active: true,
        accountId: 'visa',
      ),
      RecurringPayment(
        id: 'r2',
        name: 'Salario',
        direction: TransactionDirection.income,
        amount: _l(2850000),
        dayOfMonth: 28,
        active: true,
        accountId: 'bac',
      ),
    ],
  ]);
  @override
  Stream<List<SavingsGoal>> watchGoals() => Stream.value([
    if (!empty)
      SavingsGoal(
        id: 'g',
        name: 'Fondo de emergencia',
        icon: 'shield',
        target: _l(9000000),
        targetDate: DateTime(DateTime.now().year + 1, 6),
      ),
  ]);
  final _records = <CloseRecord>[];
  final _recorded = StreamController<List<CloseRecord>>.broadcast();

  @override
  Stream<List<CloseRecord>> watchCloses() async* {
    yield [..._records];
    yield* _recorded.stream;
  }

  @override
  Future<void> recordClose(CloseRecord record) async {
    _records.add(record);
    _recorded.add([..._records]);
  }

  @override
  Future<void> save(String table, Map<String, Object?> row) async {}
  @override
  Future<void> remove(String table, String id) async {}
  @override
  Future<void> setBudget(String c, String cur, int? amount) async {}
  @override
  Future<int> claimGoal(String goalId) async => 25;
  @override
  Future<bool> claimChallenge(String code, DateTime period) async =>
      code == 'save_10';
  @override
  Future<Map<String, int>> xpEarned(DateTime from, DateTime to) async => {
    'income_logged': 180,
  };
}

/// In-memory goals of life.
final class FakeLife implements LifeRepository {
  FakeLife({bool empty = false}) {
    if (empty) return;
    final today = dayOf(DateTime.now());
    goals = [
      LifeGoal(
        id: 'l1',
        name: 'Estudiar diseño',
        icon: 'school',
        why: 'Quiero hacer mis propios proyectos.',
        targetOn: addDays(today, 200),
        createdAt: today,
      ),
      LifeGoal(
        id: 'l2',
        name: 'Viaje a Roatán',
        icon: 'travel',
        createdAt: today,
      ),
      LifeGoal(
        id: 'l3',
        name: 'Sacar la licencia',
        icon: 'directions_car',
        doneOn: addDays(today, -10),
        createdAt: today,
      ),
    ];
    steps = [
      GoalStep(
        id: 's1',
        goalId: 'l1',
        name: 'Comparar tres cursos',
        doneOn: addDays(today, -2),
      ),
      GoalStep(
        id: 's2',
        goalId: 'l1',
        name: 'Inscribirme',
        position: 1,
        dueOn: addDays(today, 1),
      ),
      GoalStep(
        id: 's3',
        goalId: 'l2',
        name: 'Elegir las fechas',
        doneOn: today,
      ),
    ];
  }

  List<LifeGoal> goals = [];
  List<GoalStep> steps = [];
  final _changed = StreamController<void>.broadcast();

  Stream<T> _watch<T>(T Function() read) async* {
    yield read();
    yield* _changed.stream.map((_) => read());
  }

  @override
  Stream<List<LifeGoal>> watchGoals() => _watch(() => [...goals]);
  @override
  Stream<List<GoalStep>> watchSteps() => _watch(() => [...steps]);

  @override
  Future<void> saveGoal(LifeGoal goal) async {
    goals = [...goals.where((g) => g.id != goal.id), goal];
    _changed.add(null);
  }

  @override
  Future<void> saveStep(GoalStep step) async {
    steps = [...steps.where((s) => s.id != step.id), step];
    _changed.add(null);
  }

  @override
  Future<void> removeStep(GoalStep step) async {
    steps = [...steps.where((s) => s.id != step.id)];
    _changed.add(null);
  }

  @override
  Future<void> removeGoal(GoalPlan plan) async {
    goals = [...goals.where((g) => g.id != plan.goal.id)];
    steps = [...steps.where((s) => s.goalId != plan.goal.id)];
    _changed.add(null);
  }
}

/// In-memory habits and weight.
final class FakeFitness implements FitnessRepository {
  FakeFitness({bool empty = false}) {
    if (empty) return;
    final today = dayOf(DateTime.now());
    plan = TrainingPlan(
      habitId: 'h0',
      goal: TrainingGoal.lose,
      place: TrainingPlace.home,
      level: TrainingLevel.beginner,
      // Today is always a day of training.
      weekdays: {
        for (final d in [0, 2, 5]) (today.weekday - 1 + d) % 7 + 1,
      },
      minutes: 30,
      startsOn: addDays(today, -21),
      endsOn: addDays(today, 62),
    );
    for (final (i, h) in starterHabits.indexed) {
      habits.add(
        Habit(
          id: 'h$i',
          name: h.name,
          icon: h.icon,
          weeklyTarget: h.weeklyTarget,
          dailyAmount: h.dailyAmount,
          unit: h.unit,
        ),
      );
    }
    logs['h0'] = {
      for (var d = 7; d < 60; d += 2) addDays(today, -d): (amount: 1, goal: 1),
    };
    logs['h1'] = {
      today: (amount: 3, goal: 8),
      for (var d = 1; d < 40; d++) addDays(today, -d): (amount: 8, goal: 8),
    };
    checkins.addAll([
      for (var d = 40; d >= 1; d--)
        Checkin(
          day: addDays(today, -d),
          // Better nights after the days with exercise.
          sleepMinutes: 400 + d % 3 * 10 + (d >= 6 && d.isEven ? 45 : 0),
          mood: Mood.values[2 + d % 3],
        ),
    ]);
    weights.addAll([
      for (var w = 10; w >= 1; w--)
        WeightEntry(day: addDays(today, -7 * w), grams: 80000 + w * 150),
    ]);
  }

  final habits = <Habit>[];
  final logs = <String, Map<DateTime, DayLog>>{};
  final checkins = <Checkin>[];
  final weights = <WeightEntry>[];
  FitnessSettings settings = const FitnessSettings(targetGrams: 77000);
  final _changed = StreamController<void>.broadcast();

  Stream<T> _watch<T>(T Function() read) async* {
    yield read();
    yield* _changed.stream.map((_) => read());
  }

  @override
  Stream<List<Habit>> watchHabits() => _watch(() => [...habits]);
  @override
  Stream<Map<String, Map<DateTime, DayLog>>> watchLogs() => _watch(
    () => {
      for (final e in logs.entries) e.key: {...e.value},
    },
  );
  @override
  Stream<List<Checkin>> watchCheckins() => _watch(
    () => [...checkins]..sort((a, b) => a.day.compareTo(b.day)),
  );
  @override
  Stream<List<WeightEntry>> watchWeights() => _watch(
    () => [...weights]..sort((a, b) => a.day.compareTo(b.day)),
  );
  @override
  Stream<FitnessSettings> watchSettings() => _watch(() => settings);

  TrainingPlan? plan;
  @override
  Stream<TrainingPlan?> watchPlan() => _watch(() => plan);
  @override
  Future<void> savePlan(TrainingPlan plan) async {
    this.plan = plan;
    _changed.add(null);
  }

  @override
  Future<void> removePlan(TrainingPlan plan) async {
    this.plan = null;
    _changed.add(null);
  }

  @override
  Future<void> saveHabit(Habit habit) async {
    final at = habits.indexWhere((h) => h.id == habit.id);
    at < 0 ? habits.add(habit) : habits[at] = habit;
    _changed.add(null);
  }

  @override
  Future<void> removeHabit(Habit habit) async {
    habits.removeWhere((h) => h.id == habit.id);
    _changed.add(null);
  }

  /// The days of a habit that count.
  Set<DateTime> done(String id) => {
    for (final e in (logs[id] ?? const <DateTime, DayLog>{}).entries)
      if (e.value.amount >= e.value.goal) e.key,
  };

  @override
  Future<void> setAmount(Habit habit, DateTime day, int amount) async {
    final days = logs[habit.id] ??= {};
    if (amount < 1) {
      days.remove(day);
    } else {
      days[day] = (amount: amount, goal: habit.dailyAmount);
    }
    _changed.add(null);
  }

  @override
  Future<void> saveCheckin(Checkin checkin) async {
    checkins
      ..removeWhere((c) => c.day == checkin.day)
      ..add(checkin);
    _changed.add(null);
  }

  @override
  Future<void> saveWeight(WeightEntry entry) async {
    weights
      ..removeWhere((w) => w.day == entry.day)
      ..add(entry);
    _changed.add(null);
  }

  @override
  Future<void> removeWeight(WeightEntry entry) async {
    weights.removeWhere((w) => w.day == entry.day);
    _changed.add(null);
  }

  @override
  Future<void> saveSettings(FitnessSettings settings) async {
    this.settings = settings;
    _changed.add(null);
  }
}

/// In-memory rewards; [outcome] is what the server answers.
final class FakeRewards implements RewardsRepository {
  FakeRewards({bool empty = false}) {
    if (empty) return;
    rewards.addAll(const [
      Reward(id: 'r1', name: 'Café con postre', icon: 'coffee', cost: 150),
      Reward(id: 'r2', name: 'Noche de cine', icon: 'movie', cost: 800),
    ]);
    taken.add(
      Redemption(
        id: 't1',
        name: 'Helado',
        icon: 'redeem',
        cost: 100,
        at: DateTime(2026, 12, 20),
      ),
    );
  }

  final rewards = <Reward>[];
  final taken = <Redemption>[];
  final redeemed = <(String, String)>[];
  RedeemOutcome outcome = RedeemOutcome.done;
  final _changed = StreamController<void>.broadcast();

  @override
  Stream<List<Reward>> watchRewards() async* {
    yield [...rewards];
    yield* _changed.stream.map((_) => [...rewards]);
  }

  @override
  Stream<List<Redemption>> watchRedemptions() => Stream.value([...taken]);

  @override
  Future<void> save(Reward reward) async {
    rewards
      ..removeWhere((r) => r.id == reward.id)
      ..add(reward);
    _changed.add(null);
  }

  @override
  Future<void> remove(Reward reward) async {
    rewards.removeWhere((r) => r.id == reward.id);
    _changed.add(null);
  }

  @override
  Future<RedeemOutcome> redeem(Reward reward, String redemptionId) async {
    redeemed.add((reward.id, redemptionId));
    return outcome;
  }
}

/// The AI out of reach.
final class NoAdvice implements AdviceService {
  const NoAdvice();

  @override
  Future<String> explain({
    required String question,
    required List<String> facts,
    required List<PastQuestion> history,
  }) => Future.error(Exception('offline'));
}

/// The signed-in app over made-up data, with its real router and theme.
/// With [empty] it is a new user's; [movements] replaces the usual ones.
/// Unless [celebrate], the close of the last month was already seen; unless
/// [week], so was the summary of the last week.
/// With [deviceAuth] it is a phone's, which starts locked. With [installer]
/// it looks for new versions in [releases].
ProviderContainer sampleContainer({
  bool empty = false,
  List<Transaction>? movements,
  AdviceService advice = const NoAdvice(),
  bool celebrate = false,
  bool week = false,
  DeviceAuth? deviceAuth,
  UpdateInstaller? installer,
  ReleaseSource? releases,
  FakeFitness? fitness,
  FakeRewards? rewards,
  HabitReminder? reminder,
  BedtimeReminder? bedtime,
  PhoneActivity? activity,
  WaterReminder? water,
  PaymentReminder? payments,
  HomeWidgets? widgets,
  FakeLife? life,
  Map<String, Money>? balances,
}) => ProviderContainer(
  overrides: [
    sessionStatusProvider.overrideWithValue(SessionStatus.ready),
    authUserProvider.overrideWith(
      (_) => Stream.value(
        deviceAuth == null ? null : const AuthUser(id: 'u', email: 'a@b.c'),
      ),
    ),
    currentUserIdProvider.overrideWithValue('u'),
    profileProvider.overrideWith(
      (_) async => const Profile(
        id: 'u',
        displayName: 'Angel Macea',
        defaultCurrency: Currency.hnl,
        onboarded: true,
      ),
    ),
    clockProvider.overrideWith((_) => Stream.value(DateTime.now())),
    syncPhaseProvider.overrideWith((_) => Stream.value(SyncPhase.idle)),
    deviceNotificationsProvider.overrideWithValue(null),
    deviceAuthProvider.overrideWithValue(deviceAuth),
    updateInstallerProvider.overrideWithValue(installer),
    if (releases != null) releaseSourceProvider.overrideWithValue(releases),
    adviceServiceProvider.overrideWithValue(advice),
    captureAliasProvider.overrideWith((_) async => null),
    kashHandlesProvider.overrideWith((_) async => const []),
    transactionRepositoryProvider.overrideWithValue(
      FakeTransactions(movements ?? (empty ? const [] : sampleMovements())),
    ),
    planningRepositoryProvider.overrideWithValue(_Planning(empty: empty)),
    fitnessRepositoryProvider.overrideWithValue(
      fitness ?? FakeFitness(empty: empty),
    ),
    lifeRepositoryProvider.overrideWithValue(life ?? FakeLife(empty: empty)),
    rewardsRepositoryProvider.overrideWithValue(
      rewards ?? FakeRewards(empty: empty),
    ),
    habitReminderProvider.overrideWithValue(reminder),
    bedtimeReminderProvider.overrideWithValue(bedtime),
    phoneActivityProvider.overrideWithValue(activity),
    waterReminderProvider.overrideWithValue(water),
    paymentReminderProvider.overrideWithValue(payments),
    homeWidgetsProvider.overrideWithValue(widgets),
    syncFirstProvider.overrideWithValue(() async {}),
    if (!celebrate) pendingCloseProvider.overrideWithValue(null),
    if (!week) pendingWeekProvider.overrideWithValue(null),
    accountsProvider.overrideWith(
      (_) => Stream.value(empty ? const [] : _accounts),
    ),
    accountBalancesProvider.overrideWithValue(
      balances ??
          {
            if (!empty) ...{
              'bac': _l(4523075),
              'visa': _l(-1258773),
              'coop': _l(1200000),
              'cash': _l(85000),
            },
          },
    ),
    userStatsProvider.overrideWith(
      (_) => Stream.value(
        empty
            ? UserStats.empty
            : UserStats(
                totalXp: 500,
                currentStreak: 4,
                longestStreak: 9,
                lastActivity: dayOf(DateTime.now()),
              ),
      ),
    ),
  ],
);

class SampleApp extends StatelessWidget {
  const SampleApp({
    required this.container,
    this.palette = OrdoPalette.light,
    super.key,
  });

  final ProviderContainer container;
  final OrdoPalette palette;

  @override
  Widget build(BuildContext context) => UncontrolledProviderScope(
    container: container,
    child: MaterialApp.router(
      debugShowCheckedModeBanner: false,
      theme: OrdoTheme.of(palette),
      routerConfig: container.read(routerProvider),
      builder: (_, child) => ColoredBox(
        color: OrdoColors.night,
        child: AmountPrivacy(child: LockGate(child: child!)),
      ),
    ),
  );
}

/// Over a year of made-up movements, for the reports.
List<Transaction> sampleHistory() {
  final now = DateTime.now();
  final result = <Transaction>[];
  void add(
    DateTime at,
    String merchant,
    int minor, {
    TransactionDirection direction = TransactionDirection.expense,
    String account = 'cash',
    String? to,
    String? category,
    int? installments,
  }) {
    if (at.isAfter(now)) return;
    result.add(
      Transaction(
        id: 'h${result.length}',
        userId: 'u',
        direction: direction,
        amount: _l(minor),
        occurredAt: at,
        source: TransactionSource.manual,
        status: TransactionStatus.confirmed,
        merchant: merchant,
        accountId: account,
        toAccountId: to,
        categoryId: category,
        installments: installments,
      ),
    );
  }

  for (var m = 14; m >= 0; m--) {
    DateTime on(int day) => DateTime(now.year, now.month - m, day, 12);
    add(on(1), 'Salario', 2850000, direction: TransactionDirection.income);
    add(
      on(3),
      'Ahorro',
      300000,
      direction: TransactionDirection.transfer,
      to: 'bac',
    );
    add(on(4), 'Alquiler del apartamento', 850000, category: 'fun');
    add(on(15), 'Netflix', 35000, category: 'fun', account: 'visa');
    for (var d = 2; d <= 28; d += 2) {
      final at = on(d);
      final saturday = at.weekday == DateTime.saturday;
      add(
        at,
        saturday ? 'PIZZA HUT' : 'SUPERMERCADO LA COLONIA',
        (saturday ? 90000 : 18000) + (m * 37 + d * 911) % 23000,
        category: saturday ? 'food' : (d % 6 == 0 ? null : 'food'),
        account: d.isEven ? 'visa' : 'cash',
      );
    }
  }
  add(
    DateTime(now.year, now.month - 3, 9, 12),
    'Diunsa',
    1249900,
    installments: 6,
    account: 'visa',
  );
  return result;
}
