import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ordo/app/router.dart';
import 'package:ordo/core/money/money.dart';
import 'package:ordo/features/auth/domain/session_status.dart';
import 'package:ordo/features/finance/domain/account_portfolio.dart';
import 'package:ordo/features/finance/presentation/finance_providers.dart';

import '../../support/sample_app.dart';

void main() {
  setUpAll(loadSampleApp);

  testWidgets('contributions show as locked and are not added up', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final container = sampleContainer();
    addTearDown(container.dispose);
    await tester.pumpWidget(SampleApp(container: container));
    container.read(routerProvider).go(AppRoutes.accounts);
    await tester.pumpAndSettle();

    final accounts = container.read(accountsProvider).requireValue;
    final balances = container.read(accountBalancesProvider);
    final locked = accounts.firstWhere((a) => Holding.of(a.kind).isLocked);
    String money(int minor) =>
        Money(minor, Currency.hnl).format(locale: 'es_419');
    final has = accounts
        .where((a) => !a.isDebt && a.id != locked.id)
        .fold(0, (sum, a) => sum + balances[a.id]!.minorUnits);

    expect(
      find.descendant(
        of: find.byKey(Key('account.${locked.id}')),
        matching: find.text('bloqueado'),
      ),
      findsOneWidget,
    );
    expect(find.textContaining('Te prestan hasta'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const Key('accounts.assets')),
        matching: find.text(money(has)),
      ),
      findsOneWidget,
    );
  });
}
