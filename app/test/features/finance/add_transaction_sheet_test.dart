import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:ordo/core/data/data_providers.dart';
import 'package:ordo/core/money/money.dart';
import 'package:ordo/features/auth/presentation/session_providers.dart';
import 'package:ordo/features/finance/domain/entities/account.dart';
import 'package:ordo/features/finance/domain/entities/transaction.dart';
import 'package:ordo/features/finance/domain/repositories/transaction_repository.dart';
import 'package:ordo/features/finance/presentation/add_transaction_sheet.dart';
import 'package:ordo/features/finance/presentation/finance_providers.dart';
import 'package:ordo/features/planning/presentation/planning_providers.dart';

final class _Repo implements TransactionRepository {
  final saved = <Transaction>[];

  @override
  Future<void> save(Transaction transaction) async => saved.add(transaction);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

const _accounts = [
  Account(
    id: 'bac-usd',
    name: 'Débito Dólares',
    kind: AccountKind.debit,
    currency: Currency.usd,
    institution: 'BAC',
  ),
  Account(
    id: 'bac-hnl',
    name: 'Débito Lempiras',
    kind: AccountKind.debit,
    currency: Currency.hnl,
    institution: 'BAC',
  ),
  Account(
    id: 'bac',
    name: 'Crédito 4454',
    kind: AccountKind.credit,
    currency: Currency.hnl,
    institution: 'BAC',
  ),
  Account(
    id: 'fico',
    name: 'Planilla',
    kind: AccountKind.debit,
    currency: Currency.hnl,
    institution: 'Ficohsa',
  ),
];

Future<_Repo> _pump(WidgetTester tester, {Transaction? edit}) async {
  await initializeDateFormatting('es');
  final repo = _Repo();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        accountsProvider.overrideWith((_) => Stream.value(_accounts)),
        transactionRepositoryProvider.overrideWithValue(repo),
        currentUserIdProvider.overrideWithValue('u1'),
        profileProvider.overrideWith((_) async => null),
        categoriesProvider.overrideWith((_) => Stream.value(const [])),
        merchantCategoryProvider.overrideWithValue(const {}),
      ],
      child: MaterialApp(
        home: Scaffold(body: AddTransactionSheet(edit: edit)),
      ),
    ),
  );
  await tester.pump();
  return repo;
}

void main() {
  testWidgets('new movement defaults to income on BAC lempiras debit', (
    tester,
  ) async {
    final repo = await _pump(tester);
    await tester.enterText(find.byKey(const Key('tx.amount')), '34000');
    await tester.tap(find.byKey(const Key('tx.save')));
    await tester.pump();

    final tx = repo.saved.single;
    expect(tx.direction, TransactionDirection.income);
    expect(tx.accountId, 'bac-hnl');
    expect(tx.amount, const Money(3400000, Currency.hnl));
  });

  testWidgets('editing keeps the id and capture data', (tester) async {
    final original = Transaction(
      id: 't1',
      userId: 'u1',
      direction: TransactionDirection.expense,
      amount: const Money(500000, Currency.hnl),
      occurredAt: DateTime(2026, 12, 20, 18, 41),
      source: TransactionSource.email,
      status: TransactionStatus.confirmed,
      accountId: 'bac',
      merchant: 'Pago Unitec',
      externalRef: 'gmail:abc',
    );
    final repo = await _pump(tester, edit: original);
    expect(find.text('Editar movimiento'), findsOneWidget);
    expect(find.text('5000.00'), findsOneWidget);

    await tester.tap(find.text('Ingreso'));
    await tester.pump();
    await tester.tap(find.byKey(const Key('tx.save')));
    await tester.pump();

    final tx = repo.saved.single;
    expect(tx.id, 't1');
    expect(tx.direction, TransactionDirection.income);
    expect(tx.amount, original.amount);
    expect(tx.accountId, 'bac');
    expect(tx.occurredAt, original.occurredAt);
    expect(tx.source, TransactionSource.email);
    expect(tx.externalRef, 'gmail:abc');
    expect(tx.merchant, 'Pago Unitec');
  });
}
