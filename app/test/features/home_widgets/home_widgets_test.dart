import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ordo/app/module.dart';
import 'package:ordo/app/privacy.dart';
import 'package:ordo/app/router.dart';
import 'package:ordo/app/theme.dart';
import 'package:ordo/core/util/dates.dart';
import 'package:ordo/features/auth/domain/session_status.dart';
import 'package:ordo/features/finance/domain/entities/transaction.dart';
import 'package:ordo/features/finance/presentation/add_transaction_sheet.dart';
import 'package:ordo/features/fitness/domain/weight.dart';
import 'package:ordo/features/home_widgets/data/channel_home_widgets.dart';
import 'package:ordo/features/home_widgets/domain/home_widgets.dart';
import 'package:ordo/features/home_widgets/presentation/home_widget_providers.dart';
import 'package:ordo/features/lock/domain/device_auth.dart';
import 'package:ordo/features/planning/presentation/planning_providers.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/sample_app.dart';
import '../lock/fake_device_auth.dart';

final class _Fake implements HomeWidgets {
  _Fake({this.opened, this.canAdd = true});

  WidgetTarget? opened;
  final bool canAdd;
  bool always = false;
  final told = <({SpendLeft? left, bool hidden})>[];
  final added = <HomeWidgetKind>[];

  @override
  Future<void> tellSpend(SpendLeft? left, {required bool hidden}) async =>
      told.add((left: left, hidden: hidden));
  final streaks = <StreakNow?>[];
  final nights = <NightSlept?>[];
  final weights = <LastWeight?>[];
  @override
  Future<void> tellStreak(StreakNow? streak) async => streaks.add(streak);
  @override
  Future<void> tellNight(NightSlept? night) async => nights.add(night);
  @override
  Future<void> tellWeight(LastWeight? weight) async => weights.add(weight);
  @override
  Future<bool> alwaysShows() async => always;
  @override
  Future<void> setAlwaysShows({required bool on}) async => always = on;
  @override
  Future<WidgetTarget?> takeOpened() async {
    final target = opened;
    opened = null;
    return target;
  }

  @override
  Future<bool> add(HomeWidgetKind kind) async {
    added.add(kind);
    return canAdd;
  }
}

void main() {
  setUpAll(loadSampleApp);
  setUp(() => SharedPreferences.setMockInitialValues({}));

  void phone(WidgetTester tester) {
    tester.view.physicalSize = const Size(390, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  final save = find.byKey(const Key('tx.save'));

  testWidgets('the widget gets the figures of the card on Inicio', (
    tester,
  ) async {
    phone(tester);
    final fake = _Fake();
    final container = sampleContainer(widgets: fake);
    addTearDown(container.dispose);
    container.listen(homeWidgetsUpdatesProvider, (_, _) {});
    await tester.pumpWidget(SampleApp(container: container));
    await tester.pumpAndSettle();
    final room = container.read(cardRoomProvider);
    expect(room, isNotNull);
    expect(fake.told.last, (
      left: (
        minor: room!.left,
        payday: container.read(nextPaydayProvider),
      ),
      hidden: false,
    ));
    // Never a figure from half of the data.
    expect(fake.told.map((t) => t.left).toSet(), hasLength(1));

    await container.read(hideAmountsProvider.notifier).toggle();
    await tester.pumpAndSettle();
    expect(fake.told.last.hidden, isTrue);
  });

  testWidgets('streak, sleep and weight get their last figures', (
    tester,
  ) async {
    phone(tester);
    final fake = _Fake();
    final fitness = FakeFitness();
    final container = sampleContainer(widgets: fake, fitness: fitness);
    addTearDown(container.dispose);
    container.listen(homeWidgetsUpdatesProvider, (_, _) {});
    await tester.pumpWidget(SampleApp(container: container));
    await tester.pumpAndSettle();
    expect(fake.streaks.last?.days, 4);
    expect(fake.streaks.last?.level.level, 3);
    final today = dayOf(DateTime.now());
    expect(fake.nights.last?.day, addDays(today, -1));
    expect(fake.weights.last, (
      day: addDays(today, -7),
      text: '176.7 lb',
      target: '169.8 lb',
    ));

    await fitness.saveWeight(WeightEntry(day: today, grams: 79000));
    await tester.pumpAndSettle();
    expect(fake.weights.last?.day, today);
  });

  testWidgets('"+ Peso" opens its form in Bienestar', (tester) async {
    phone(tester);
    final container = sampleContainer(
      widgets: _Fake(opened: WidgetTarget.weight),
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(SampleApp(container: container));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('weight.save')), findsOneWidget);
    expect(OrdoColors.module, AppModule.fitness);
  });

  testWidgets('without a card there is nothing to tell', (tester) async {
    phone(tester);
    final fake = _Fake();
    final container = sampleContainer(widgets: fake, empty: true);
    addTearDown(container.dispose);
    container.listen(homeWidgetsUpdatesProvider, (_, _) {});
    await tester.pumpWidget(SampleApp(container: container));
    await tester.pumpAndSettle();
    expect(fake.told.last.left, isNull);
  });

  testWidgets('"+ Gasto" waits for the lock and opens an expense', (
    tester,
  ) async {
    phone(tester);
    final auth = FakeDeviceAuth();
    final container = sampleContainer(
      widgets: _Fake(opened: WidgetTarget.expense),
      deviceAuth: auth,
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(SampleApp(container: container));
    await tester.pumpAndSettle();
    expect(auth.asked, 1);
    expect(find.byKey(const Key('tx.save'), skipOffstage: false), findsNothing);

    auth.answer(AuthOutcome.success);
    await tester.pumpAndSettle();
    expect(save, findsOneWidget);
    expect(
      tester
          .widget<AddTransactionSheet>(find.byType(AddTransactionSheet))
          .direction,
      TransactionDirection.expense,
    );
  });

  testWidgets('coming back from the water widget opens Comida', (
    tester,
  ) async {
    phone(tester);
    final fake = _Fake();
    final container = sampleContainer(widgets: fake);
    addTearDown(container.dispose);
    await tester.pumpWidget(SampleApp(container: container));
    await tester.pumpAndSettle();
    fake.opened = WidgetTarget.water;
    tester.binding
      ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
      ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(
      container.read(routerProvider).state.matchedLocation,
      AppRoutes.fitnessFood,
    );
  });

  testWidgets('from another module, the expense opens over Inicio', (
    tester,
  ) async {
    phone(tester);
    final fake = _Fake();
    final container = sampleContainer(widgets: fake);
    addTearDown(container.dispose);
    await tester.pumpWidget(SampleApp(container: container));
    await tester.pumpAndSettle();
    container.read(routerProvider).go(AppRoutes.fitness);
    await tester.pumpAndSettle();
    fake.opened = WidgetTarget.expense;
    tester.binding
      ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
      ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(save, findsOneWidget);
    expect(
      container.read(routerProvider).state.matchedLocation,
      AppRoutes.home,
    );
    expect(OrdoColors.module, AppModule.finance);
  });

  testWidgets('a form left halfway is not covered by another', (tester) async {
    phone(tester);
    final fake = _Fake();
    final container = sampleContainer(widgets: fake);
    addTearDown(container.dispose);
    await tester.pumpWidget(SampleApp(container: container));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('shell.add')));
    await tester.pumpAndSettle();
    fake.opened = WidgetTarget.expense;
    tester.binding
      ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
      ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(save, findsOneWidget);
  });

  for (final canAdd in [true, false]) {
    testWidgets('the settings add them (can: $canAdd)', (tester) async {
      phone(tester);
      final fake = _Fake(canAdd: canAdd);
      final container = sampleContainer(widgets: fake);
      addTearDown(container.dispose);
      await tester.pumpWidget(SampleApp(container: container));
      await tester.pumpAndSettle();
      container.read(routerProvider).go(AppRoutes.settings);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('widgets.add.water')));
      await tester.pump();
      expect(fake.added, [HomeWidgetKind.water]);
      expect(
        find.textContaining('Mantén presionada'),
        canAdd ? findsNothing : findsOneWidget,
      );
      await tester.tap(find.byKey(const Key('widgets.always')));
      await tester.pumpAndSettle();
      expect(fake.always, isTrue);
      expect(
        tester.widget<Switch>(find.byKey(const Key('widgets.always'))).value,
        isTrue,
      );
    });
  }

  test(
    'the phone gets the day of the salary and unknown names open nothing',
    () async {
      const channel = MethodChannel('ordo/widgets');
      final calls = <MethodCall>[];
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            ..setMockMethodCallHandler(channel, (call) async {
              calls.add(call);
              return call.method == 'takeOpened' ? 'other' : null;
            });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      const widgets = ChannelHomeWidgets();
      await widgets.tellSpend(
        (minor: -500, payday: DateTime(2027)),
        hidden: true,
      );
      expect(calls.single.arguments, {
        'left': -500,
        'payday': '2027-01-01',
        'hidden': true,
      });
      expect(await widgets.takeOpened(), isNull);
    },
  );
}
