import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ordo/app/router.dart';
import 'package:ordo/features/auth/domain/session_status.dart';
import 'package:ordo/features/lock/domain/device_auth.dart';
import 'package:ordo/features/updates/domain/update_ports.dart';
import 'package:ordo/features/updates/presentation/update_providers.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/sample_app.dart';
import '../lock/fake_device_auth.dart';
import 'fake_updates.dart';

Finder _key(String key) => find.byKey(Key(key));
final Finder _offer = find.text('Hay una versión nueva');

void main() {
  setUpAll(loadSampleApp);
  setUp(() => SharedPreferences.setMockInitialValues({}));

  late FakeInstaller installer;
  late FakeReleases releases;
  setUp(() {
    installer = FakeInstaller();
    releases = FakeReleases(newRelease());
  });

  /// Lets the offer come up, if it is going to.
  Future<void> wait(WidgetTester tester) async {
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
  }

  Future<ProviderContainer> open(
    WidgetTester tester, {
    DeviceAuth? deviceAuth,
    bool celebrate = false,
  }) async {
    tester.view
      ..physicalSize = const Size(393, 851)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final container = sampleContainer(
      installer: installer,
      releases: releases,
      deviceAuth: deviceAuth,
      celebrate: celebrate,
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(SampleApp(container: container));
    await tester.pumpAndSettle();
    return container;
  }

  testWidgets('offers only a newer version', (tester) async {
    releases.release = newRelease(code: 1);
    await open(tester);
    await wait(tester);
    expect(releases.checks, 1);
    expect(_offer, findsNothing);
  });

  testWidgets('installs what was published', (tester) async {
    await open(tester);
    await wait(tester);
    expect(find.text('Más rápido.'), findsOneWidget);
    await tester.tap(_key('update.install'));
    await tester.pumpAndSettle();
    expect(installer.asked, [releases.release!.sha256]);
    // Android's window was cancelled: it can be tried again.
    expect(_key('update.problem'), findsNothing);
    expect(_key('update.install'), findsOneWidget);
  });

  testWidgets('cannot be closed while it downloads', (tester) async {
    releases.downloading = Completer();
    await open(tester);
    await wait(tester);
    await tester.tap(_key('update.install'));
    await tester.pump();
    expect(find.text('Descargando… 50 %'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pump(const Duration(seconds: 1));
    expect(_offer, findsOneWidget);
    releases.downloading!.complete();
    await tester.pumpAndSettle();
    expect(installer.asked, hasLength(1));
  });

  testWidgets('can be left when Android never answers', (tester) async {
    installer.waiting = Completer();
    final container = await open(tester);
    await wait(tester);
    await tester.tap(_key('update.install'));
    await tester.pump(const Duration(milliseconds: 100));
    expect(container.read(updateProvider).step, UpdateStep.installing);
    await tester.tap(_key('update.later'));
    await tester.pumpAndSettle();
    expect(_offer, findsNothing);
    installer.waiting!.complete(InstallOutcome.blocked);
    await tester.pumpAndSettle();
    expect(container.read(updateProvider).problem, isNull);
    expect(container.read(updateProvider).busy, isFalse);
  });

  testWidgets('explains what went wrong', (tester) async {
    installer.outcome = InstallOutcome.blocked;
    await open(tester);
    await wait(tester);
    await tester.tap(_key('update.install'));
    await tester.pumpAndSettle();
    expect(find.textContaining('bloqueó la instalación'), findsOneWidget);

    releases.offline = true;
    await tester.tap(_key('update.install'));
    await tester.pumpAndSettle();
    expect(find.textContaining('No se pudo descargar'), findsOneWidget);
  });

  testWidgets('on Windows it restarts by itself', (tester) async {
    installer
      ..restarts = true
      ..waiting = Completer();
    await open(tester);
    await wait(tester);
    expect(find.textContaining('Ordo se reinicia al terminar'), findsOneWidget);
    await tester.tap(_key('update.install'));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.textContaining('se reiniciará en un momento'), findsOneWidget);
    installer.waiting!.complete(InstallOutcome.failed);
    await tester.pumpAndSettle();
    expect(find.textContaining('No se pudo instalar'), findsOneWidget);
    expect(find.textContaining('Android'), findsNothing);
  });

  testWidgets('"later" lasts a day, for that version only', (tester) async {
    final container = await open(tester);
    await wait(tester);
    await tester.tap(_key('update.later'));
    await wait(tester);
    expect(_offer, findsNothing);
    final updates = container.read(updateProvider.notifier);
    await updates.check();
    await wait(tester);
    expect(_offer, findsNothing);
    releases.release = newRelease(code: 3);
    await updates.check();
    await wait(tester);
    expect(_offer, findsOneWidget);
  });

  testWidgets('waits while a movement is being written', (tester) async {
    releases.offline = true;
    final container = await open(tester);
    await tester.tap(_key('shell.add'));
    await tester.pumpAndSettle();
    releases.offline = false;
    await container.read(updateProvider.notifier).check();
    await wait(tester);
    expect(_offer, findsNothing);
    await tester.binding.handlePopRoute();
    await wait(tester);
    expect(_offer, findsOneWidget);
  });

  testWidgets('waits for the home page', (tester) async {
    releases.offline = true;
    final container = await open(tester);
    container.read(routerProvider).go(AppRoutes.advisor);
    await tester.pumpAndSettle();
    releases.offline = false;
    await container.read(updateProvider.notifier).check();
    await wait(tester);
    expect(_offer, findsNothing);
    container.read(routerProvider).go(AppRoutes.home);
    await wait(tester);
    expect(_offer, findsOneWidget);
  });

  testWidgets('waits for the app to be unlocked', (tester) async {
    final auth = FakeDeviceAuth([AuthOutcome.failed, AuthOutcome.success]);
    await open(tester, deviceAuth: auth);
    await wait(tester);
    expect(_offer, findsNothing);
    await tester.tap(_key('lock.unlock'));
    await wait(tester);
    expect(_offer, findsOneWidget);
  });

  testWidgets('the close of the month goes first', (tester) async {
    await open(tester, celebrate: true);
    await wait(tester);
    expect(_key('close.celebration'), findsOneWidget);
    expect(_offer, findsNothing);
  });

  testWidgets('can be looked for in the settings', (tester) async {
    releases.release = null;
    final container = await open(tester);
    container.read(routerProvider).go(AppRoutes.settings);
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      _key('update.check'),
      300,
      scrollable: find.byType(Scrollable).hitTestable().first,
    );
    await tester.pumpAndSettle();
    await tester.tap(_key('update.check'));
    await tester.pumpAndSettle();
    expect(find.text('Ya tienes la última versión.'), findsOneWidget);
    expect(find.text('Ordo 0.1.1'), findsOneWidget);
    releases.release = newRelease();
    await tester.tap(_key('update.check'));
    await tester.pumpAndSettle();
    expect(_offer, findsOneWidget);
  });
}
