import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ordo/app/router.dart';
import 'package:ordo/core/data/data_providers.dart';
import 'package:ordo/core/money/money.dart';
import 'package:ordo/features/auth/domain/session_status.dart';
import 'package:ordo/features/finance/domain/entities/transaction.dart';
import 'package:ordo/features/finance/presentation/finance_providers.dart';
import 'package:ordo/features/planning/presentation/planning_providers.dart';

import '../../support/sample_app.dart';

final _today = DateTime.now();

Transaction _tx(
  String name,
  int minor,
  int daysAgo, {
  bool income = false,
  String? category,
}) => Transaction(
  id: '$name$daysAgo',
  userId: 'u',
  direction: income
      ? TransactionDirection.income
      : TransactionDirection.expense,
  amount: Money(minor, Currency.hnl),
  occurredAt: _today.subtract(Duration(days: daysAgo)),
  source: TransactionSource.manual,
  status: TransactionStatus.confirmed,
  merchant: name,
  categoryId: category,
  accountId: 'bac',
);

List<Transaction> _month() => [
  _tx('Salario', 3400000, 27, income: true),
  _tx('LA COLONIA', 640000, 20, category: 'food'),
  _tx('Cine', 20000, 10, category: 'fun'),
];

void main() {
  setUpAll(loadSampleApp);

  final celebration = find.byKey(const Key('close.celebration'));

  Future<ProviderContainer> open(
    WidgetTester tester,
    List<Transaction> movements, {
    Size size = const Size(390, 844),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final container = sampleContainer(movements: movements, celebrate: true);
    addTearDown(container.dispose);
    await tester.pumpWidget(SampleApp(container: container));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    return container;
  }

  testWidgets('registering the salary closes the month, once', (tester) async {
    final container = await open(tester, _month());
    expect(celebration, findsNothing);

    await container
        .read(transactionRepositoryProvider)
        .save(_tx('Salario', 3400000, 0, income: true));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(celebration, findsOneWidget);
    // Saved most of it, with one of its two budgets exceeded.
    expect(find.text('¡Muy buen mes!'), findsOneWidget);
    expect(find.bySemanticsLabel('4 de 5 estrellas'), findsOneWidget);
    expect(find.textContaining('Te pasaste en Comida'), findsOneWidget);
    expect(find.textContaining('L34,000.00 para vivir'), findsOneWidget);

    await tester.tap(find.byKey(const Key('close.start')));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(celebration, findsNothing);
    expect(container.read(pendingCloseProvider), isNull);
    // What was spent before is not in the new month.
    expect(
      container.read(thisMonthMovementsProvider).requireValue.single.merchant,
      'Salario',
    );
  });

  testWidgets('the form that registers the salary closes first', (
    tester,
  ) async {
    final container = await open(tester, _month());
    await tester.tap(find.byKey(const Key('shell.add')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ingreso'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('tx.amount')), '34000');
    await tester.enterText(find.byKey(const Key('tx.merchant')), 'Salario');
    await tester.ensureVisible(find.byKey(const Key('tx.save')));
    await tester.tap(find.byKey(const Key('tx.save')));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(celebration, findsOneWidget);
    expect(find.byKey(const Key('tx.save')), findsNothing);
    expect(container.read(moneyMonthsProvider).current.paid, isTrue);
  });

  testWidgets('its detail opens the close page of that month', (tester) async {
    final container = await open(tester, [
      ..._month(),
      _tx('Salario', 3400000, 0, income: true),
    ]);
    expect(celebration, findsOneWidget);
    final months = container.read(moneyMonthsProvider);
    await tester.tap(find.byKey(const Key('close.detail')));
    await tester.pumpAndSettle();
    expect(celebration, findsNothing);
    expect(
      container.read(routerProvider).state.uri.path,
      AppRoutes.monthClose,
    );
    expect(
      container.read(shownCloseProvider),
      months.previous(months.current).month,
    );
    expect(find.byKey(const Key('close.criteria')), findsOneWidget);
  });

  for (final size in const [Size(320, 560), Size(360, 640), Size(1920, 1080)]) {
    testWidgets('the close fits ${size.width} px', (tester) async {
      await open(tester, [
        ..._month(),
        _tx('Salario', 3400000, 0, income: true),
      ], size: size);
      expect(celebration, findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
