import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:ordo/app/appearance.dart';
import 'package:ordo/core/data/data_providers.dart';
import 'package:ordo/core/money/money.dart';
import 'package:ordo/features/finance/domain/entities/transaction.dart';
import 'package:ordo/features/finance/domain/repositories/transaction_repository.dart';
import 'package:ordo/features/finance/presentation/loans_page.dart';

Transaction _tx(
  LoanRole role,
  int minor,
  String who, {
  DateTime? at,
}) => Transaction(
  id: '$who$minor$role',
  userId: 'u',
  direction: role == LoanRole.lent
      ? TransactionDirection.expense
      : TransactionDirection.income,
  amount: Money(minor, Currency.hnl),
  occurredAt: at ?? DateTime(2026, 12, 10),
  source: TransactionSource.manual,
  status: TransactionStatus.confirmed,
  merchant: previousDebtName,
  loan: role,
  counterparty: who,
);

Transaction _salary(DateTime at) => Transaction(
  id: 'salary$at',
  userId: 'u',
  direction: TransactionDirection.income,
  amount: const Money(2000000, Currency.hnl),
  occurredAt: at,
  source: TransactionSource.manual,
  status: TransactionStatus.confirmed,
  merchant: 'Salario',
);

final class _Repo extends Fake implements TransactionRepository {
  _Repo(this.all);

  final List<Transaction> all;
  final saved = <Transaction>[];
  final deleted = <String>[];

  @override
  Stream<List<Transaction>> watchRange({
    required DateTime from,
    required DateTime to,
  }) => Stream.value(all);

  @override
  Future<void> save(Transaction transaction) async => saved.add(transaction);

  @override
  Future<void> delete(String transactionId) async => deleted.add(transactionId);
}

Future<void> _pump(WidgetTester tester, _Repo repo, DateTime today) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        transactionRepositoryProvider.overrideWithValue(repo),
        clockProvider.overrideWith((_) => Stream.value(today)),
      ],
      child: const MaterialApp(home: LoansPage()),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() => initializeDateFormatting('es'));

  for (final size in [const Size(1400, 900), const Size(390, 900)]) {
    testWidgets('loans page lays out at ${size.width} px', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final repo = _Repo([
        _tx(LoanRole.lent, 1000000, 'Angelly'),
        _tx(LoanRole.lent, 1000000, 'Michael'),
        _tx(LoanRole.lent, 9000000, 'Mi papá'),
        _tx(LoanRole.repaid, 250000, 'Mi papá'),
      ]);
      await _pump(tester, repo, DateTime(2026, 12, 20));
      expect(tester.takeException(), isNull);
      expect(find.text('Mi papá', skipOffstage: false), findsOneWidget);
    });
  }

  testWidgets('deleting a loan keeps bank movements as plain expenses', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final manual = _tx(LoanRole.lent, 800000, 'Jesé');
    final banked = Transaction(
      id: 'bank',
      userId: 'u',
      direction: TransactionDirection.expense,
      amount: const Money(800000, Currency.hnl),
      occurredAt: DateTime(2026, 12, 21),
      source: TransactionSource.email,
      status: TransactionStatus.confirmed,
      accountId: 'a',
      merchant: 'Transferencia enviada BAC',
      loan: LoanRole.lent,
      counterparty: 'Jesé',
    );
    final repo = _Repo([manual, banked]);
    await _pump(tester, repo, DateTime(2026, 12, 22));
    await tester.ensureVisible(find.byKey(const Key('loans.more.Jesé')));
    await tester.tap(find.byKey(const Key('loans.more.Jesé')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('loans.delete.Jesé')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('loans.delete.confirm')));
    await tester.pumpAndSettle();
    expect(repo.deleted, [manual.id]);
    expect(repo.saved, hasLength(1));
    expect(repo.saved.single.id, 'bank');
    expect(repo.saved.single.loan, isNull);
    expect(repo.saved.single.accountId, 'a');
  });

  testWidgets('the salary folds away what was paid back before it', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final today = DateTime(2026, 12, 24);
    final loans = [
      _tx(LoanRole.lent, 100000, 'Ana', at: DateTime(2026, 12, 3)),
      _tx(LoanRole.repaid, 100000, 'Ana', at: DateTime(2026, 12, 20)),
      _tx(LoanRole.lent, 100000, 'Luis', at: DateTime(2026, 9, 3)),
    ];

    await _pump(tester, _Repo(loans), today);
    expect(find.text('Ana'), findsOneWidget);
    expect(find.byKey(const Key('loans.past')), findsNothing);

    await tester.pumpWidget(const SizedBox());
    await _pump(tester, _Repo([...loans, _salary(today)]), today);
    expect(find.text('Ana'), findsNothing);
    expect(find.text('Luis'), findsOneWidget);

    await tester.tap(find.byKey(const Key('loans.past')));
    await tester.pumpAndSettle();
    expect(find.text('Ana'), findsOneWidget);
  });

  testWidgets('with everything paid back before, it says nobody owes', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final today = DateTime(2026, 12, 24);
    await _pump(
      tester,
      _Repo([
        _tx(LoanRole.lent, 100000, 'Ana', at: DateTime(2026, 12, 3)),
        _tx(LoanRole.repaid, 100000, 'Ana', at: DateTime(2026, 12, 20)),
        _salary(today),
      ]),
      today,
    );
    expect(find.text('Nadie te debe por ahora'), findsOneWidget);
    expect(find.byKey(const Key('loans.past')), findsOneWidget);
  });
}
