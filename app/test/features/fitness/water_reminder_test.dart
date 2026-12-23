import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ordo/app/router.dart';
import 'package:ordo/core/util/dates.dart';
import 'package:ordo/features/alerts/domain/system_alerts.dart';
import 'package:ordo/features/auth/domain/session_status.dart';
import 'package:ordo/features/fitness/data/channel_water_reminder.dart';
import 'package:ordo/features/fitness/data/desktop_water_reminder.dart';
import 'package:ordo/features/fitness/domain/habit.dart';
import 'package:ordo/features/fitness/domain/water_reminder.dart';
import 'package:ordo/features/fitness/presentation/water_reminder_card.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/sample_app.dart';

final class _Alerts implements SystemAlerts {
  bool works = true;
  final said = <String>[];
  String? button;

  @override
  Future<bool> show(Alert alert) async => works;

  @override
  Future<bool> remindWater({
    required String title,
    required String body,
    required String button,
  }) async {
    said.add(body);
    this.button = button;
    return works;
  }

  @override
  Stream<AlertClick> get clicks => const Stream.empty();
}

final class _Phone implements WaterReminder {
  WaterTimes? on;
  Map<DateTime, int> taps = const {};
  final told = <WaterToday?>[];

  @override
  Future<WaterTimes?> times() async => on;
  @override
  Future<bool> set(WaterTimes times) async {
    on = times;
    return true;
  }

  @override
  Future<void> turnOff() async => on = null;
  @override
  Future<void> tell(WaterToday? water) async => told.add(water);
  @override
  Future<Map<DateTime, int>> answered() async => taps;
  @override
  Future<void> forget(Map<DateTime, int> taps) async => this.taps = const {};
}

void main() {
  setUpAll(loadSampleApp);

  DateTime at(int hour, [int minute = 0, int day = 23]) =>
      DateTime(2026, 12, day, hour, minute);

  group('the next one', () {
    DateTime next(DateTime last, DateTime now, {bool done = false}) =>
        nextWater(WaterTimes.usual, last: last, now: now, done: done);

    test('comes a while after the last glass', () {
      expect(next(at(10, 10), at(10, 15)), at(11, 40));
    });

    test('waits for the day to start', () {
      expect(next(at(19, 0, 22), at(6)), at(8));
    });

    test('is now when its time went by', () {
      expect(next(at(9), at(14)), at(14));
    });

    test('is tomorrow at night or with the goal met', () {
      expect(next(at(19), at(19, 5)), at(8, 0, 24));
      expect(next(at(9), at(22)), at(8, 0, 24));
      expect(next(at(9), at(9, 1), done: true), at(8, 0, 24));
    });
  });

  test('the usual ones are the eight glasses, one step a time', () {
    expect(WaterTimes.usual.most, 9);
    expect(WaterTimes.usual.isValid, isTrue);
    expect(const WaterTimes(from: 1200, to: 480, every: 90).isValid, isFalse);
    expect(const WaterTimes(from: 480, to: 1200, every: 0).isValid, isFalse);
  });

  test('its button says what a tap adds', () {
    WaterToday water(int step, String unit) =>
        (day: at(0), amount: 0, goal: 8, step: step, unit: unit);
    expect(waterButton(water(1, 'vasos')), 'Ya tomé 1 vaso');
    expect(waterButton(water(250, 'ml')), 'Ya tomé 250 ml');
    expect(waterButton(water(1, '')), 'Ya tomé');
  });

  group('on Windows', () {
    late _Alerts alerts;
    late DateTime now;
    late DesktopWaterReminder reminder;
    WaterToday water(int amount) =>
        (day: dayOf(now), amount: amount, goal: 8, step: 1, unit: 'vasos');

    setUp(() {
      SharedPreferences.setMockInitialValues({});
      alerts = _Alerts();
      now = at(10);
      reminder = DesktopWaterReminder(alerts, clock: () => now);
    });

    test('says nothing until it is on', () async {
      await reminder.tell(water(0));
      expect(alerts.said, isEmpty);
    });

    test('stays off when Windows shows no notices', () async {
      alerts.works = false;
      expect(await reminder.set(WaterTimes.usual), isFalse);
      expect(await reminder.times(), isNull);
    });

    test('reminds once each time, and waits after a glass', () async {
      await reminder.set(WaterTimes.usual);
      await reminder.tell(water(2));
      now = at(11, 29);
      await reminder.tell(water(2));
      expect(alerts.said, isEmpty);
      now = at(11, 30);
      await reminder.tell(water(2));
      await reminder.tell(water(2));
      expect(alerts.said, ['Llevas 2 de 8 vasos hoy.']);
      expect(alerts.button, 'Ya tomé 1 vaso');
      now = at(12, 30);
      await reminder.tell(water(3));
      now = at(13, 59);
      await reminder.tell(water(3));
      expect(alerts.said, hasLength(1));
      now = at(14);
      await reminder.tell(water(3));
      expect(alerts.said, hasLength(2));
    });

    test('is quiet with the goal met, without water and once off', () async {
      await reminder.set(WaterTimes.usual);
      now = at(15);
      await reminder.tell(water(8));
      await reminder.tell(null);
      await reminder.turnOff();
      await reminder.tell(water(1));
      expect(alerts.said, isEmpty);
    });
  });

  Future<void> open(
    WidgetTester tester,
    FakeFitness fitness,
    WaterReminder? water,
  ) async {
    tester.view.physicalSize = const Size(375, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final container = sampleContainer(fitness: fitness, water: water);
    addTearDown(container.dispose);
    final keep = container.listen(waterRemindersProvider, (_, _) {});
    addTearDown(keep.close);
    await tester.pumpWidget(SampleApp(container: container));
    await tester.pumpAndSettle();
    container.read(routerProvider).go(AppRoutes.fitnessFood);
    await tester.pumpAndSettle();
  }

  int drunk(FakeFitness fitness) {
    final id = fitness.habits.firstWhere(isWater).id;
    return fitness.logs[id]?[dayOf(DateTime.now())]?.amount ?? 0;
  }

  testWidgets('the card turns it on, sets how often and off', (tester) async {
    final phone = _Phone();
    await open(tester, FakeFitness(), phone);
    expect(find.text('Cada'), findsNothing);
    await tester.tap(find.byKey(const Key('water.on')));
    await tester.pumpAndSettle();
    expect(phone.on, WaterTimes.usual);
    expect(find.textContaining('Hasta 9 avisos al día'), findsOneWidget);
    await tester.tap(find.text('2 h'));
    await tester.pumpAndSettle();
    expect(phone.on?.every, 120);
    await tester.tap(find.byKey(const Key('water.on')));
    await tester.pumpAndSettle();
    expect(phone.on, isNull);
  });

  testWidgets('it is not there where nothing can remind', (tester) async {
    await open(tester, FakeFitness(), null);
    expect(find.byKey(const Key('water.reminder')), findsNothing);
  });

  testWidgets('hears of each glass, and writes down the answered ones', (
    tester,
  ) async {
    final fitness = FakeFitness();
    final before = drunk(fitness);
    final phone = _Phone();
    await open(tester, fitness, phone);
    // Answered in the notification with the app in the background.
    phone.taps = {dayOf(DateTime.now()): 2};
    tester.binding
      ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
      ..handleAppLifecycleStateChanged(AppLifecycleState.hidden)
      ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
      ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(drunk(fitness), before + 2);
    expect(phone.taps, isEmpty);
    expect(phone.told.last?.amount, before + 2);
    await tester.tap(find.byKey(const Key('food.water.glass')));
    await tester.pumpAndSettle();
    expect(phone.told.last?.amount, before + 3);
  });
}
