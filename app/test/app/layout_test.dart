import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ordo/app/router.dart';
import 'package:ordo/app/theme.dart';
import 'package:ordo/features/auth/domain/session_status.dart';

import '../support/sample_app.dart';

void main() {
  setUpAll(loadSampleApp);

  Future<void> open(
    WidgetTester tester,
    Size size, {
    bool empty = false,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final container = sampleContainer(empty: empty);
    addTearDown(container.dispose);
    await tester.pumpWidget(SampleApp(container: container));
    await tester.pumpAndSettle();
    for (final route in sampleRoutes) {
      container.read(routerProvider).go(route);
      await tester.pumpAndSettle();
      expect(
        tester.takeException(),
        isNull,
        reason: '$route at ${size.width} px, empty: $empty',
      );
    }
  }

  // The sizes of docs/ui/02-diseno-responsive.md, and the narrowest phones.
  for (final size in const [
    Size(360, 740),
    Size(375, 812),
    Size(768, 1024),
    Size(1280, 800),
    Size(1920, 1080),
    Size(2560, 1370),
  ]) {
    testWidgets('every page fits ${size.width} px', (tester) async {
      await open(tester, size);
    });
    testWidgets('every page fits ${size.width} px without data', (
      tester,
    ) async {
      await open(tester, size, empty: true);
    });
  }

  testWidgets('buttons are named and big enough to touch', (tester) async {
    final handle = tester.ensureSemantics();
    tester.view.physicalSize = const Size(375, 812);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final container = sampleContainer();
    addTearDown(container.dispose);
    await tester.pumpWidget(SampleApp(container: container));
    await tester.pumpAndSettle();
    for (final route in sampleRoutes) {
      container.read(routerProvider).go(route);
      await tester.pumpAndSettle();
      await expectLater(
        tester,
        meetsGuideline(labeledTapTargetGuideline),
        reason: route,
      );
    }
    handle.dispose();
  });

  testWidgets('the chat is in the side bar, and in Inicio on phones', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final container = sampleContainer();
    addTearDown(container.dispose);
    await tester.pumpWidget(SampleApp(container: container));
    await tester.pumpAndSettle();
    final router = container.read(routerProvider);
    String at() => router.routerDelegate.currentConfiguration.uri.path;
    expect(find.byKey(const Key('home.advisor')), findsNothing);
    await tester.tap(find.text('Chat'));
    await tester.pumpAndSettle();
    expect(at(), AppRoutes.advisor);

    router.go(AppRoutes.home);
    tester.view.physicalSize = const Size(375, 812);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('home.advisor')));
    await tester.pumpAndSettle();
    expect(at(), AppRoutes.advisor);
  });

  testWidgets('phones have four sections and the add button', (tester) async {
    tester.view.physicalSize = const Size(375, 812);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final container = sampleContainer();
    addTearDown(container.dispose);
    await tester.pumpWidget(
      SampleApp(container: container, palette: OrdoPalette.dark),
    );
    await tester.pumpAndSettle();
    final router = container.read(routerProvider);
    String at() => router.routerDelegate.currentConfiguration.uri.path;
    for (final (label, route) in const [
      ('Cuentas', AppRoutes.accounts),
      ('Plan', AppRoutes.budget),
      ('Movimientos', AppRoutes.movements),
      ('Inicio', AppRoutes.home),
    ]) {
      await tester.tap(find.text(label).last);
      await tester.pumpAndSettle();
      expect(at(), route);
    }
    expect(find.byKey(const Key('shell.add')), findsOneWidget);
    await tester.tap(find.byKey(const Key('profile.open')));
    await tester.pumpAndSettle();
    expect(at(), AppRoutes.settings);
  });
}
