import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:local_auth_platform_interface/local_auth_platform_interface.dart';
import 'package:ordo/app/router.dart';
import 'package:ordo/features/auth/domain/session_status.dart';
import 'package:ordo/features/lock/data/local_device_auth.dart';
import 'package:ordo/features/lock/domain/device_auth.dart';
import 'package:ordo/features/lock/presentation/lock_providers.dart';
import 'package:ordo/features/planning/presentation/month_close_celebration.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/sample_app.dart';
import 'fake_device_auth.dart';

final Finder _unlock = find.byKey(const Key('lock.unlock'));
final Finder _home = find.byKey(const Key('shell.add'));

void main() {
  setUpAll(loadSampleApp);
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<ProviderContainer> open(
    WidgetTester tester,
    DeviceAuth? auth, {
    bool celebrate = false,
    // Home syncs when the app returns, which needs a server.
    String page = AppRoutes.accounts,
  }) async {
    tester.view
      ..physicalSize = const Size(390, 844)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final container = sampleContainer(deviceAuth: auth, celebrate: celebrate);
    addTearDown(container.dispose);
    container.read(routerProvider).go(page);
    await tester.pumpWidget(SampleApp(container: container));
    await tester.pumpAndSettle();
    return container;
  }

  void go(WidgetTester tester, List<AppLifecycleState> states) {
    addTearDown(
      () => tester.binding.handleAppLifecycleStateChanged(
        AppLifecycleState.resumed,
      ),
    );
    states.forEach(tester.binding.handleAppLifecycleStateChanged);
  }

  const inactive = AppLifecycleState.inactive;
  const hidden = AppLifecycleState.hidden;
  const paused = AppLifecycleState.paused;
  const resumed = AppLifecycleState.resumed;

  Future<void> leave(WidgetTester tester) async {
    go(tester, [inactive, hidden, paused]);
    await tester.pump();
  }

  Future<void> comeBack(WidgetTester tester) async {
    go(tester, [hidden, inactive, resumed]);
    await tester.pumpAndSettle();
  }

  testWidgets('starts locked, asks alone and opens', (tester) async {
    List<String?> texts() => [
      for (final t in tester.widgetList<Text>(find.byType(Text))) t.data,
    ];
    await open(tester, null, page: AppRoutes.home);
    final usual = texts();
    expect(usual, isNotEmpty);
    await tester.pumpWidget(const SizedBox());

    final auth = FakeDeviceAuth();
    await open(tester, auth, page: AppRoutes.home);
    expect(auth.asked, 1);
    expect(_unlock, findsOneWidget);
    expect(_home, findsNothing);
    expect(find.textContaining('L '), findsNothing);

    auth.answer(AuthOutcome.success);
    await tester.pumpAndSettle();
    expect(_unlock, findsNothing);
    expect(_home.hitTestable(), findsOneWidget);
    // With all that arrived meanwhile.
    expect(texts(), usual);
  });

  testWidgets('locks each time it is left, on the same page', (tester) async {
    final auth = FakeDeviceAuth([AuthOutcome.success, AuthOutcome.success]);
    await open(tester, auth);
    expect(find.text('Visa Clásica'), findsWidgets);

    await leave(tester);
    // Already covered before the system stops drawing, and not asking yet.
    expect(find.text('Visa Clásica'), findsNothing);
    expect(auth.asked, 1);

    await comeBack(tester);
    expect(auth.asked, 2);
    expect(find.text('Visa Clásica'), findsWidgets);
  });

  testWidgets('a system dialog covers the app without locking', (
    tester,
  ) async {
    final auth = FakeDeviceAuth([AuthOutcome.success]);
    await open(tester, auth);
    go(tester, [inactive]);
    await tester.pump();
    expect(_home, findsNothing);
    expect(_unlock, findsNothing);
    go(tester, [resumed]);
    await tester.pumpAndSettle();
    expect(_home, findsOneWidget);
    expect(auth.asked, 1);
  });

  testWidgets('a cancelled prompt does not come back alone', (tester) async {
    final auth = FakeDeviceAuth();
    await open(tester, auth);
    // The PIN may be its own screen, which hides the app.
    await leave(tester);
    auth.answer(AuthOutcome.canceled);
    await comeBack(tester);
    expect(auth.asked, 1);
    expect(_home, findsNothing);

    await tester.tap(_unlock);
    await tester.pump();
    auth.answer(AuthOutcome.success);
    await tester.pumpAndSettle();
    expect(_home, findsOneWidget);
  });

  testWidgets('leaving during the prompt asks again on return', (
    tester,
  ) async {
    final auth = FakeDeviceAuth();
    await open(tester, auth);
    await leave(tester);
    auth.answer(AuthOutcome.interrupted);
    await tester.pump();
    expect(auth.asked, 1);
    await comeBack(tester);
    expect(auth.asked, 2);
  });

  testWidgets('a prompt that keeps being closed is not repeated', (
    tester,
  ) async {
    final auth = FakeDeviceAuth([AuthOutcome.interrupted]);
    await open(tester, auth);
    go(tester, [inactive, resumed]);
    await tester.pumpAndSettle();
    expect(auth.asked, 1);
  });

  testWidgets('back does not touch the page underneath', (tester) async {
    final calls = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        calls.add(call.method);
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    await open(tester, FakeDeviceAuth([AuthOutcome.canceled]));
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(calls, contains('SystemNavigator.pop'));
    expect(_unlock, findsOneWidget);
  });

  testWidgets('a phone without a screen lock does not keep anyone out', (
    tester,
  ) async {
    final auth = FakeDeviceAuth([AuthOutcome.noScreenLock]);
    await open(tester, auth);
    await tester.tap(find.byKey(const Key('lock.enter')));
    await tester.pumpAndSettle();
    expect(_home, findsOneWidget);
    await leave(tester);
    await comeBack(tester);
    expect(auth.asked, 2);
    expect(_home, findsNothing);
  });

  testWidgets('a failed attempt is no way in', (tester) async {
    final auth = FakeDeviceAuth([AuthOutcome.failed]);
    final container = await open(tester, auth);
    container.read(appLockProvider.notifier).enterWithoutScreenLock();
    await tester.pumpAndSettle();
    expect(_home, findsNothing);
    expect(find.byKey(const Key('lock.password')), findsOneWidget);
  });

  testWidgets('turning it off asks first and is remembered', (tester) async {
    final auth = FakeDeviceAuth([
      AuthOutcome.success,
      AuthOutcome.canceled,
      AuthOutcome.success,
    ]);
    final container = await open(tester, auth);
    container.read(routerProvider).go(AppRoutes.settings);
    await tester.pumpAndSettle();
    final choice = find.byKey(const Key('lock.enabled'));
    await tester.ensureVisible(choice);
    await tester.pumpAndSettle();
    await tester.tap(choice);
    await tester.pumpAndSettle();
    expect(tester.widget<Switch>(choice).value, isTrue);
    await tester.tap(choice);
    await tester.pumpAndSettle();
    expect(tester.widget<Switch>(choice).value, isFalse);

    await leave(tester);
    await comeBack(tester);
    expect(_unlock, findsNothing);
    expect(auth.asked, 3);

    final again = FakeDeviceAuth();
    await open(tester, again);
    expect(again.asked, 0);
    expect(_home, findsOneWidget);
  });

  testWidgets('the close of the month waits for the unlock', (tester) async {
    final auth = FakeDeviceAuth();
    await open(tester, auth, celebrate: true);
    await tester.pump(const Duration(seconds: 3));
    expect(
      find.byType(MonthCloseCelebration, skipOffstage: false),
      findsNothing,
    );
    auth.answer(AuthOutcome.success);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(find.byType(MonthCloseCelebration), findsOneWidget);
  });

  testWidgets('without a lock nothing changes', (tester) async {
    await open(tester, null);
    expect(_home, findsOneWidget);
    go(tester, [inactive]);
    await tester.pump();
    expect(_home, findsOneWidget);
    await leave(tester);
    await comeBack(tester);
    expect(_home, findsOneWidget);
  });

  test('a written password opens it, until the app is left', () async {
    final container = ProviderContainer(
      overrides: [deviceAuthProvider.overrideWithValue(FakeDeviceAuth())],
    );
    addTearDown(container.dispose);
    final lock = container.read(appLockProvider.notifier)..passwordAccepted();
    expect(container.read(appLockProvider).locked, isFalse);
    await Future<void>.delayed(Duration.zero);
    expect(container.read(appLockProvider).locked, isFalse);
    lock.leave();
    expect(container.read(appLockProvider).locked, isTrue);
  });

  test('every code of the phone has an outcome', () {
    for (final code in LocalAuthExceptionCode.values) {
      expect(LocalDeviceAuth.outcomeFor(code), isNot(AuthOutcome.success));
    }
    expect(
      LocalDeviceAuth.outcomeFor(LocalAuthExceptionCode.noBiometricsEnrolled),
      AuthOutcome.failed,
    );
  });
}
