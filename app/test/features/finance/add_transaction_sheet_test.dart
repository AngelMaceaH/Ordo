import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:ordo/core/data/data_providers.dart';
import 'package:ordo/core/money/money.dart';
import 'package:ordo/features/auth/presentation/session_providers.dart';
import 'package:ordo/features/finance/domain/entities/account.dart';
import 'package:ordo/features/finance/domain/entities/transaction.dart';
import 'package:ordo/features/finance/domain/frequent_expenses.dart';
import 'package:ordo/features/finance/domain/repositories/transaction_repository.dart';
import 'package:ordo/features/finance/presentation/add_transaction_sheet.dart';
import 'package:ordo/features/finance/presentation/finance_providers.dart';
import 'package:ordo/features/planning/domain/planning.dart';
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

Category _c(String id, String name, [String? parent]) => Category(
  id: id,
  name: name,
  icon: 'restaurant',
  isDefault: true,
  parentId: parent,
);

/// More than fit on a phone, to check that the list scrolls.
final List<Category> _categories = [
  _c('food', 'Comida'),
  _c('home', 'Comida para el hogar', 'food'),
  _c('me', 'Comida para mí', 'food'),
  _c('car', 'Transporte'),
  for (var i = 0; i < 30; i++) _c('own$i', 'Categoría $i'),
];

Future<_Repo> _pump(
  WidgetTester tester, {
  Transaction? edit,
  List<Category> categories = const [],
  List<FrequentExpense> frequent = const [],
}) async {
  await initializeDateFormatting('es');
  final repo = _Repo();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        accountsProvider.overrideWith((_) => Stream.value(_accounts)),
        transactionRepositoryProvider.overrideWithValue(repo),
        currentUserIdProvider.overrideWithValue('u1'),
        profileProvider.overrideWith((_) async => null),
        categoriesProvider.overrideWith((_) => Stream.value(categories)),
        merchantCategoryProvider.overrideWithValue(const {}),
        frequentExpensesProvider.overrideWithValue(frequent),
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
  testWidgets('repeating a purchase in dollars asks for its amount', (
    tester,
  ) async {
    final last = Transaction(
      id: 'old',
      userId: 'u1',
      direction: TransactionDirection.expense,
      amount: const Money(1500, Currency.usd),
      occurredAt: DateTime(2026, 12, 20),
      source: TransactionSource.email,
      status: TransactionStatus.confirmed,
      merchant: 'STEAM',
      accountId: 'bac',
    );
    final repo = await _pump(
      tester,
      frequent: [FrequentExpense(last: last, times: 3, usual: last.amount)],
    );
    await tester.tap(find.text('Gasto'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Steam'));
    await tester.pumpAndSettle();
    expect(find.text('15.00'), findsNothing);
    await tester.ensureVisible(find.byKey(const Key('tx.save')));
    await tester.tap(find.byKey(const Key('tx.save')));
    await tester.pumpAndSettle();
    expect(repo.saved, isEmpty);
  });

  testWidgets('a frequent expense is repeated in one tap', (tester) async {
    final last = Transaction(
      id: 'old',
      userId: 'u1',
      direction: TransactionDirection.expense,
      amount: const Money(12000, Currency.hnl),
      occurredAt: DateTime(2026, 12, 20),
      source: TransactionSource.email,
      status: TransactionStatus.confirmed,
      merchant: 'ESPRESSO AMERICANO',
      accountId: 'fico',
      categoryId: 'me',
      externalRef: 'mail-1',
    );
    final repo = await _pump(
      tester,
      categories: _categories,
      frequent: [FrequentExpense(last: last, times: 5, usual: null)],
    );
    expect(find.byKey(const Key('tx.frequent')), findsNothing);
    await tester.tap(find.text('Gasto'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Espresso Americano'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('tx.save')));
    await tester.tap(find.byKey(const Key('tx.save')));
    await tester.pumpAndSettle();
    final saved = repo.saved.single;
    expect(saved.id, isNot('old'));
    expect(saved.amount, last.amount);
    expect(saved.merchant, last.merchant);
    expect(saved.accountId, 'fico');
    expect(saved.categoryId, 'me');
    expect(saved.source, TransactionSource.manual);
    expect(saved.externalRef, isNull);
  });

  for (final width in [375.0, 800.0]) {
    testWidgets('picks category, subcategory and bank at $width px', (
      tester,
    ) async {
      tester.view.physicalSize = Size(width, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final repo = await _pump(
        tester,
        categories: _categories,
        edit: Transaction(
          id: 't1',
          userId: 'u1',
          direction: TransactionDirection.expense,
          amount: const Money(500000, Currency.hnl),
          occurredAt: DateTime(2026, 12, 20),
          source: TransactionSource.manual,
          status: TransactionStatus.confirmed,
          accountId: 'bac',
          categoryId: 'home',
        ),
      );
      Future<void> pick(String key, String option) async {
        await tester.tap(find.byKey(Key(key)));
        await tester.pumpAndSettle();
        await tester.tap(find.text(option).last);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }

      expect(find.text('Comida para el hogar'), findsOneWidget);
      await pick('tx.subcategory', 'Comida para mí');
      await pick('tx.bank', 'Ficohsa');
      await tester.ensureVisible(find.byKey(const Key('tx.save')));
      await tester.tap(find.byKey(const Key('tx.save')));
      await tester.pumpAndSettle();
      expect(repo.saved.last.categoryId, 'me');
      expect(repo.saved.last.accountId, 'fico');

      // Saving closed the sheet: start over.
      await tester.pumpWidget(const SizedBox());
      await _pump(tester, categories: _categories);
      await tester.tap(find.text('Gasto'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('tx.subcategory')), findsNothing);
      await pick('tx.category', 'Comida');
      expect(find.byKey(const Key('tx.subcategory')), findsOneWidget);
      await pick('tx.category', 'Transporte');
      expect(find.byKey(const Key('tx.subcategory')), findsNothing);
    });
  }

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
