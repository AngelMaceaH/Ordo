import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ordo/app/router.dart';

import '../../support/sample_app.dart';

void main() {
  setUpAll(loadSampleApp);

  Future<void> pump(
    WidgetTester tester, {
    double width = 375,
    bool empty = false,
  }) async {
    tester.view.physicalSize = Size(width, 2200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final container = sampleContainer(empty: empty);
    addTearDown(container.dispose);
    await tester.pumpWidget(SampleApp(container: container));
    await tester.pumpAndSettle();
    container.read(routerProvider).go('/');
    await tester.pumpAndSettle();
  }

  for (final width in [375.0, 1280.0]) {
    testWidgets('shows net worth, pending and latest at $width px', (
      tester,
    ) async {
      await pump(tester, width: width);
      expect(find.textContaining('Angel'), findsWidgets);
      // 45,230.75 + 850 - 12,587.73; the contributions are locked.
      expect(find.text('L33,493.02'), findsOneWidget);
      expect(find.text('Movimientos por revisar'), findsOneWidget);
      expect(find.text('Tarjeta Visa Clásica'), findsOneWidget);
      expect(find.text('Supermercado La Colonia'), findsWidgets);
    });
  }

  testWidgets('the eye hides every amount', (tester) async {
    await pump(tester, width: 2560);
    expect(find.textContaining('••••'), findsNothing);
    await tester.tap(find.byKey(const Key('home.hideAmounts')));
    await tester.pumpAndSettle();
    expect(find.textContaining('••••'), findsWidgets);
    expect(find.textContaining(RegExp(r'L[\d,]+\.\d\d')), findsNothing);
  });

  testWidgets('big screens also sum up every section', (tester) async {
    await pump(tester, width: 2560);
    for (final card in ['accounts', 'spending', 'budgets', 'goals']) {
      expect(find.byKey(Key('home.$card')), findsOneWidget, reason: card);
    }
    await pump(tester);
    expect(find.byKey(const Key('home.overview')), findsNothing);
  });

  for (final width in [375.0, 1280.0, 2560.0]) {
    testWidgets('shows the room left on the card at $width px', (tester) async {
      await pump(tester, width: width);
      expect(find.byKey(const Key('home.cardRoom')), findsOneWidget);
      expect(find.textContaining('Debes L12,587.73 de L'), findsOneWidget);
      await pump(tester, width: width, empty: true);
      expect(find.byKey(const Key('home.cardRoom')), findsNothing);
    });
  }

  testWidgets('the arrows change the month', (tester) async {
    await pump(tester);
    String month() =>
        tester.widget<Text>(find.byKey(const Key('month.title'))).data!;
    final first = month();
    await tester.tap(find.byTooltip('Mes anterior'));
    await tester.pumpAndSettle();
    expect(month(), isNot(first));
    await tester.tap(find.byTooltip('Mes siguiente'));
    await tester.pumpAndSettle();
    expect(month(), first);
  });

  testWidgets('pending movements open their own page', (tester) async {
    await pump(tester);
    await tester.tap(find.byKey(const Key('home.review')));
    await tester.pumpAndSettle();
    expect(find.text('Por revisar'), findsOneWidget);
    expect(find.text('Uber Trip'), findsOneWidget);
    expect(find.text('Próximos pagos'), findsOneWidget);
  });

  testWidgets('a new user is told where to start', (tester) async {
    await pump(tester, empty: true);
    expect(find.text('Agrega tu primera cuenta'), findsOneWidget);
    expect(find.text('Todo al día'), findsOneWidget);
    expect(find.text('Aún no hay movimientos'), findsOneWidget);
  });
}
