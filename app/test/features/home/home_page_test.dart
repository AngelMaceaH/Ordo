import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ordo/app/router.dart';
import 'package:ordo/core/data/data_providers.dart';
import 'package:ordo/core/money/money.dart';
import 'package:ordo/core/util/dates.dart';
import 'package:ordo/features/auth/domain/session_status.dart';
import 'package:ordo/features/finance/domain/entities/transaction.dart';
import 'package:ordo/features/home/presentation/home_page.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/sample_app.dart';

void main() {
  setUpAll(loadSampleApp);

  Future<void> pump(
    WidgetTester tester, {
    double width = 375,
    bool empty = false,
    FakeFitness? fitness,
    List<Transaction>? movements,
  }) async {
    tester.view.physicalSize = Size(width, 2200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final container = sampleContainer(
      empty: empty,
      fitness: fitness,
      movements: movements,
    );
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

  for (final width in [375.0, 1280.0]) {
    testWidgets('habits are marked from Inicio at $width px', (tester) async {
      final fitness = FakeFitness();
      await pump(tester, width: width, fitness: fitness);
      expect(find.text('Te faltan 3 hábitos'), findsOneWidget);
      await tester.tap(find.byKey(const Key('home.habit.Ejercicio')));
      await tester.pumpAndSettle();
      expect(fitness.done('h0'), contains(dayOf(DateTime.now())));
      expect(find.text('Te faltan 2 hábitos'), findsOneWidget);
      expect(find.byKey(const Key('home.day.training')), findsNothing);

      await tester.tap(find.byKey(const Key('home.habit.Tomar agua')));
      await tester.pumpAndSettle();
      expect(find.textContaining('4/8'), findsOneWidget);
    });
  }

  testWidgets('several movements are confirmed at once', (tester) async {
    Transaction tx(String id, TransactionDirection direction) => Transaction(
      id: id,
      userId: 'u',
      direction: direction,
      amount: const Money(45000, Currency.hnl),
      occurredAt: DateTime.now(),
      source: TransactionSource.email,
      status: TransactionStatus.pendingReview,
      merchant: 'Compra $id',
      accountId: 'visa',
    );
    await pump(
      tester,
      movements: [
        for (final id in ['1', '2', '3']) tx(id, TransactionDirection.expense),
        tx('4', TransactionDirection.transfer),
      ],
    );
    final container = ProviderScope.containerOf(
      tester.element(find.byType(HomePage)),
    )..read(routerProvider).go(AppRoutes.pending);
    await tester.pumpAndSettle();
    final repo =
        container.read(transactionRepositoryProvider) as FakeTransactions;
    // A small phone with a large font.
    tester.view.physicalSize = const Size(360, 640);
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('pending.confirmAll')));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const Key('pending.confirmAll.yes')).hitTestable(),
      findsOneWidget,
    );
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();
    expect(repo.confirmed, isEmpty);
    await tester.tap(find.byKey(const Key('pending.confirmAll')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('pending.confirmAll.yes')));
    await tester.pumpAndSettle();
    // The transfer still needs its destination.
    expect(repo.confirmed, ['1', '2', '3']);
  });

  testWidgets('a notice says what is wrong and can be hidden', (tester) async {
    final now = DateTime.now();
    final twice = [
      for (final source in [TransactionSource.manual, TransactionSource.email])
        Transaction(
          id: source.name,
          userId: 'u',
          direction: TransactionDirection.expense,
          amount: const Money(45000, Currency.hnl),
          occurredAt: now,
          source: source,
          status: TransactionStatus.confirmed,
          merchant: 'Espresso',
          accountId: 'visa',
        ),
    ];
    SharedPreferences.setMockInitialValues({});
    await pump(tester, movements: twice);
    expect(find.text('¿Espresso está dos veces?'), findsOneWidget);
    await tester.tap(find.byTooltip('Ocultar aviso'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('home.notices')), findsNothing);
    await tester.tap(find.text('Deshacer'));
    await tester.pumpAndSettle();
    expect(find.text('¿Espresso está dos veces?'), findsOneWidget);
  });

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
