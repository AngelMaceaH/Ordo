import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ordo/app/router.dart';
import 'package:ordo/features/auth/domain/session_status.dart';
import 'package:ordo/features/fitness/data/channel_bedtime_reminder.dart';
import 'package:ordo/features/fitness/domain/bedtime.dart';

import '../../support/sample_app.dart';

final class _Bedtime implements BedtimeReminder {
  _Bedtime({this.allowed = true, this.at});

  final bool allowed;
  Bedtime? at;

  @override
  Future<Bedtime?> times() async => at;
  @override
  Future<bool> set(Bedtime times) async {
    if (allowed) at = times;
    return allowed;
  }

  @override
  Future<void> turnOff() async => at = null;
}

void main() {
  setUpAll(loadSampleApp);

  const six = Bedtime(screens: 21 * 60 + 30, bed: 22 * 60, wake: 6 * 60);

  Finder key(String k) => find.byKey(Key(k));

  Future<void> open(
    WidgetTester tester,
    BedtimeReminder? bedtime, {
    double text = 1,
  }) async {
    tester.view.physicalSize = const Size(360, 2600);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = text;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    final container = sampleContainer(bedtime: bedtime);
    addTearDown(container.dispose);
    await tester.pumpWidget(SampleApp(container: container));
    await tester.pumpAndSettle();
    container.read(routerProvider).go(AppRoutes.fitnessSleep);
    await tester.pumpAndSettle();
  }

  test('the times follow from getting up', () {
    expect(Bedtime.forWaking(6 * 60), six);
    expect(six.isValid, isTrue);
    expect(six.night, 8 * 60);
    // Across midnight.
    final late = Bedtime.forWaking(8 * 60 + 15);
    expect((late.screens, late.bed), (23 * 60 + 45, 15));
    expect(late.isValid, isTrue);
  });

  test('sleeping at another time moves the screens with it', () {
    expect(
      six.sleepingAt(10),
      const Bedtime(screens: 23 * 60 + 40, bed: 10, wake: 6 * 60),
    );
  });

  test('times that make no night are not valid', () {
    expect(six.screensOffAt(22 * 60).isValid, isFalse);
    expect(six.screensOffAt(22 * 60 + 5).isValid, isFalse);
    expect(six.sleepingAt(3 * 60).isValid, isFalse);
    expect(six.sleepingAt(12 * 60).isValid, isFalse);
  });

  test('the channel carries the three times', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    const channel = MethodChannel('ordo/reminder');
    Object? saved;
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'setBedtime') {
        saved = call.arguments;
        return true;
      }
      return call.method == 'bedtime' ? saved : null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    const reminder = ChannelBedtimeReminder();
    expect(await reminder.times(), isNull);
    expect(await reminder.set(six), isTrue);
    expect(await reminder.times(), six);
  });

  testWidgets('it is turned on, changed and turned off', (tester) async {
    final bedtime = _Bedtime();
    await open(tester, bedtime);
    expect(key('bedtime.wake'), findsNothing);
    await tester.tap(key('bedtime.on'));
    await tester.pumpAndSettle();
    expect(bedtime.at, six);
    expect(find.text('Son 8 h en la cama.'), findsOneWidget);

    // Accepting the clock as it is keeps the times.
    await tester.tap(key('bedtime.wake'));
    await tester.pumpAndSettle();
    final ok = MaterialLocalizations.of(
      tester.element(find.byType(Dialog)),
    ).okButtonLabel;
    await tester.tap(find.text(ok));
    await tester.pumpAndSettle();
    expect(bedtime.at, six);

    await tester.tap(key('bedtime.on'));
    await tester.pumpAndSettle();
    expect(bedtime.at, isNull);
    expect(key('bedtime.wake'), findsNothing);
  });

  testWidgets('without permission it says how to give it', (tester) async {
    await open(tester, _Bedtime(allowed: false));
    await tester.tap(key('bedtime.on'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Permite las notificaciones'), findsOneWidget);
    expect(key('bedtime.wake'), findsNothing);
  });

  testWidgets('a short night is said, also with big letters', (tester) async {
    await open(tester, _Bedtime(at: six.sleepingAt(30)), text: 2);
    expect(tester.takeException(), isNull);
    expect(find.textContaining('7 horas o más.'), findsOneWidget);
  });

  testWidgets('the computer sends to the phone', (tester) async {
    await open(tester, null);
    expect(find.textContaining('desde tu teléfono'), findsOneWidget);
    expect(key('bedtime.on'), findsNothing);
  });
}
