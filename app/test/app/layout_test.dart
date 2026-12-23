import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ordo/app/module.dart';
import 'package:ordo/app/router.dart';
import 'package:ordo/app/theme.dart';
import 'package:ordo/app/ui/module_switcher.dart';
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

  testWidgets('the chat is in every module and keeps its colors', (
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
    for (final (size, chat) in [
      (const Size(1280, 800), find.text('Chat')),
      (const Size(375, 812), find.byKey(const Key('page.chat'))),
    ]) {
      tester.view.physicalSize = size;
      for (final m in AppModule.values) {
        router.go(m.home);
        await tester.pumpAndSettle();
        await tester.tap(chat);
        await tester.pumpAndSettle();
        expect(at(), AppRoutes.advisor);
        expect(OrdoColors.module, m);
      }
    }
  });

  for (final width in [375.0, 800.0, 1280.0]) {
    testWidgets('every module is one tap away at $width px', (tester) async {
      tester.view.physicalSize = Size(width, 812);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final container = sampleContainer();
      addTearDown(container.dispose);
      await tester.pumpWidget(SampleApp(container: container));
      await tester.pumpAndSettle();
      final router = container.read(routerProvider);
      String at() => router.routerDelegate.currentConfiguration.uri.path;
      final accents = <Color>{};
      for (final m in [...AppModule.values, AppModule.finance]) {
        await tester.tap(find.byKey(Key('module.${m.name}')));
        await tester.pumpAndSettle();
        expect(at(), m.home);
        expect(OrdoColors.module, m);
        accents.add(
          Theme.of(
            tester.element(find.byType(ModuleSwitcher)),
          ).colorScheme.primary,
        );
      }
      expect(accents, hasLength(3));

      // The settings keep the colors of where they were opened.
      router.go(AppRoutes.fitness);
      await tester.pumpAndSettle();
      router.go(AppRoutes.settings);
      await tester.pumpAndSettle();
      expect(OrdoColors.module, AppModule.fitness);
    });
  }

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
