import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ordo/app/router.dart';
import 'package:ordo/core/money/money.dart';
import 'package:ordo/features/auth/domain/session_status.dart';
import 'package:ordo/features/finance/domain/entities/transaction.dart';

import '../../support/sample_app.dart';

final _now = DateTime.now();

Transaction _tx(
  String name,
  int minor,
  int daysAgo, {
  TransactionDirection direction = TransactionDirection.expense,
  String account = 'bac',
  String? to,
}) => Transaction(
  id: '$name$daysAgo',
  userId: 'u',
  direction: direction,
  amount: Money(minor, Currency.hnl),
  occurredAt: _now.subtract(Duration(days: daysAgo)),
  source: TransactionSource.manual,
  status: TransactionStatus.confirmed,
  merchant: name,
  accountId: account,
  toAccountId: to,
);

List<Transaction> _movements() => [
  _tx('Salario', 3400000, 30, direction: TransactionDirection.income),
  _tx('Diunsa', 1000000, 10, account: 'visa'),
  _tx('Salario', 3400000, 0, direction: TransactionDirection.income),
];

void main() {
  setUpAll(loadSampleApp);

  Future<ProviderContainer> open(
    WidgetTester tester,
    List<Transaction> movements, {
    bool celebrate = false,
    int card = -1000000,
  }) async {
    tester.view.physicalSize = const Size(390, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final container = sampleContainer(
      movements: movements,
      celebrate: celebrate,
      balances: {'visa': Money(card, Currency.hnl)},
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(SampleApp(container: container));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    return container;
  }

  String at(ProviderContainer c) => c.read(routerProvider).state.uri.path;

  testWidgets('Inicio leads to the guide and it pays the card', (tester) async {
    final container = await open(tester, _movements());
    expect(find.text('Reparte tu salario'), findsOneWidget);
    await tester.tap(find.byKey(const Key('home.payday')));
    await tester.pumpAndSettle();
    expect(at(container), AppRoutes.payday);
    expect(find.text('Paga tu tarjeta'), findsOneWidget);
    expect(find.text('L10,000.00'), findsWidgets);

    await tester.tap(find.byKey(const Key('payday.pay.visa')));
    await tester.pumpAndSettle();
    final amount = tester.widget<TextFormField>(
      find.byKey(const Key('tx.amount')),
    );
    expect(amount.controller!.text, '10000.00');
  });

  testWidgets('with the card paid it only tells what to save', (tester) async {
    await open(tester, [
      ..._movements(),
      _tx(
        'Pago',
        1000000,
        0,
        direction: TransactionDirection.transfer,
        to: 'visa',
      ),
    ], card: 0);
    // The salary comes to the only savings account: nothing to move.
    expect(find.byKey(const Key('home.payday')), findsNothing);
  });

  testWidgets('starting the month opens the guide', (tester) async {
    final container = await open(tester, _movements(), celebrate: true);
    await tester.tap(find.byKey(const Key('close.start')));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(at(container), AppRoutes.payday);
  });
}
