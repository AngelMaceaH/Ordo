import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ordo/app/router.dart';
import 'package:ordo/core/util/dates.dart';
import 'package:ordo/features/auth/domain/session_status.dart';
import 'package:ordo/features/fitness/data/channel_phone_activity.dart';
import 'package:ordo/features/fitness/domain/checkin.dart';
import 'package:ordo/features/fitness/domain/sleep_night.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/sample_app.dart';

final class _Phone implements PhoneActivity {
  _Phone({this.access = true, this.used = const []});

  bool access;
  List<PhoneUse> used;
  int opened = 0;

  @override
  Future<bool?> allowed() async => access;
  @override
  Future<void> openSettings() async => opened++;
  @override
  Future<List<PhoneUse>> uses(DateTime from, DateTime to) async => used;
}

void main() {
  setUpAll(loadSampleApp);

  final day = DateTime(2026, 12, 23);

  /// "22:10" is of the evening before [day]; "6:00", of its morning.
  DateTime at(String clock) {
    final [h, m] = clock.split(':').map(int.parse).toList();
    return DateTime(2026, 12, h >= 15 ? 22 : 23, h, m);
  }

  PhoneUse use(String from, String to) => (from: at(from), to: at(to));

  SleepNight? night(List<PhoneUse> uses, {String now = '14:00'}) =>
      sleepNight(day, uses, now: at(now));

  group('the night', () {
    test('goes from the last use to the first', () {
      final n = night([use('21:00', '22:10'), use('6:05', '6:20')])!;
      expect((n.asleep, n.awake), (at('22:10'), at('6:05')));
      expect(n.minutes, 7 * 60 + 55);
      expect(n.breaks, isEmpty);
    });

    test('leaves out the time awake in the middle', () {
      final n = night([
        use('21:00', '22:00'),
        use('2:00', '2:10'),
        // Put down for a moment, not asleep.
        use('2:30', '2:40'),
        use('6:00', '6:20'),
      ])!;
      expect(n.minutes, 4 * 60 + 3 * 60 + 20);
      expect(n.breaks, [use('2:00', '2:40')]);
    });

    test('is not the evening without the phone nor the morning at work', () {
      final n = night([
        use('17:00', '19:00'),
        // Television.
        use('21:30', '22:15'),
        use('6:00', '6:10'),
        // The shower, and then work.
        use('7:30', '7:40'),
        use('13:50', '14:00'),
      ])!;
      expect(n.minutes, 7 * 60 + 45);
    });

    test('can begin late and end late', () {
      final n = night([
        use('20:00', '20:30'),
        use('0:10', '3:30'),
        use('10:00', '10:05'),
      ])!;
      expect((n.asleep, n.minutes), (at('3:30'), 6 * 60 + 30));
    });

    test('is unknown while it goes on or without what came before', () {
      final uses = [use('21:00', '22:00'), use('2:00', '2:05')];
      expect(night(uses, now: '2:05'), isNull);
      expect(night([use('6:00', '6:05')]), isNull);
      expect(night([]), isNull);
      // A night without sleep.
      expect(
        night([
          use('21:00', '23:00'),
          use('0:30', '3:00'),
          use('4:30', '7:00'),
        ]),
        isNull,
      );
    });

    test('follows the times of who sleeps by day', () {
      final n = sleepNight(
        day,
        [use('7:00', '8:10'), use('14:40', '14:50')],
        now: at('14:50'),
        bed: 8 * 60,
        wake: 15 * 60,
      )!;
      expect(n.minutes, 6 * 60 + 30);
    });
  });

  group('the phone', () {
    const on = ScreenEvent.on;
    const off = ScreenEvent.off;
    const locked = ScreenEvent.locked;
    const unlocked = ScreenEvent.unlocked;

    test('is not used by a notification that lights it', () {
      final uses = phoneUses([
        (at('21:00'), on),
        (at('21:00'), unlocked),
        (at('22:00'), off),
        (at('22:00'), locked),
        (at('1:00'), on),
        (at('1:01'), off),
        // The fingerprint unlocks it before the screen is on.
        (at('6:00'), unlocked),
        (at('6:01'), on),
      ], at('6:30'));
      expect(uses, [use('21:00', '22:00'), use('6:01', '6:30')]);
    });

    test('turned off is not used', () {
      expect(
        phoneUses([
          (at('21:00'), on),
          for (final type in [26, 27])
            if (ScreenEvent.of(type) case final event?) (at('21:30'), event),
          (at('6:00'), on),
        ], at('6:10')),
        [use('21:00', '21:30'), use('6:00', '6:10')],
      );
    });

    test('without a lock is used each time it lights', () {
      expect(
        phoneUses([
          (at('21:00'), on),
          (at('21:05'), off),
          (at('6:00'), on),
          (at('6:05'), off),
        ], at('7:00')),
        [use('21:00', '21:05'), use('6:00', '6:05')],
      );
    });

    testWidgets('gives its events in pairs', (tester) async {
      const channel = MethodChannel('ordo/activity');
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        channel,
        (call) async => [
          at('21:00').millisecondsSinceEpoch, 15,
          at('21:01').millisecondsSinceEpoch, 1,
          at('22:00').millisecondsSinceEpoch, 16, //
        ],
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          channel,
          null,
        ),
      );
      expect(
        await const ChannelPhoneActivity().uses(at('20:00'), at('6:00')),
        [use('21:00', '22:00')],
      );
    });
  });

  group('Sueño', () {
    final today = dayOf(DateTime.now());
    // Two nights ago: over whatever the time of the test.
    final last = addDays(today, -1);
    DateTime on(DateTime d, int minutes) =>
        DateTime(d.year, d.month, d.day, 0, minutes);
    List<PhoneUse> uses({int up = 6 * 60}) => [
      (from: on(last, -180), to: on(last, -120)),
      (from: on(last, 120), to: on(last, 135)),
      (from: on(last, up), to: on(last, up + 5)),
    ];

    Future<void> open(
      WidgetTester tester,
      PhoneActivity? phone,
      FakeFitness fitness, {
      double text = 1,
    }) async {
      tester.view.physicalSize = const Size(360, 2600);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = text;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearAllTestValues);
      final container = sampleContainer(fitness: fitness, activity: phone);
      addTearDown(container.dispose);
      await tester.pumpWidget(SampleApp(container: container));
      await tester.pumpAndSettle();
      container.read(routerProvider).go(AppRoutes.fitnessSleep);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ayer').first);
      await tester.pumpAndSettle();
    }

    int? slept(FakeFitness f) =>
        f.checkins.where((c) => c.day == last).firstOrNull?.sleepMinutes;

    Future<void> comeBack(WidgetTester tester) async {
      const [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ].forEach(tester.binding.handleAppLifecycleStateChanged);
      await tester.pumpAndSettle();
    }

    testWidgets('is written down on its own, with its times', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final fitness = FakeFitness()..checkins.removeWhere((c) => c.day == last);
      fitness.checkins.add(Checkin(day: last, mood: Mood.good));
      final phone = _Phone(used: uses());
      await open(tester, phone, fitness, text: 1.6);
      expect(slept(fitness), 7 * 60 + 45);
      expect(
        fitness.checkins.firstWhere((c) => c.day == last).mood,
        Mood.good,
      );
      expect(find.text('Te despertaste'), findsOneWidget);
      expect(find.byKey(const Key('sleep.use')), findsNothing);
      expect(tester.takeException(), isNull);

      // It went on sleeping: its own night is corrected.
      phone.used = uses(up: 7 * 60);
      await comeBack(tester);
      expect(slept(fitness), 8 * 60 + 45);
    });

    testWidgets('never goes over what the user wrote', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final fitness = FakeFitness();
      final mine = slept(fitness);
      expect(mine, isNotNull);
      await open(tester, _Phone(used: uses()), fitness);
      expect(slept(fitness), mine);
      await tester.tap(find.byKey(const Key('sleep.use')));
      await tester.pumpAndSettle();
      expect(slept(fitness), 7 * 60 + 45);
    });

    testWidgets('asks for the access, and works after it', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final fitness = FakeFitness()..checkins.removeWhere((c) => c.day == last);
      final phone = _Phone(access: false, used: uses());
      await open(tester, phone, fitness, text: 1.6);
      expect(slept(fitness), isNull);
      await tester.tap(find.byKey(const Key('sleep.allow')));
      expect(phone.opened, 1);
      phone.access = true;
      await comeBack(tester);
      expect(slept(fitness), 7 * 60 + 45);
      expect(find.byKey(const Key('sleep.estimate')), findsOneWidget);
    });

    testWidgets('says nothing where nothing can be known', (tester) async {
      await open(tester, null, FakeFitness());
      expect(find.byKey(const Key('sleep.detected')), findsNothing);
    });
  });
}
