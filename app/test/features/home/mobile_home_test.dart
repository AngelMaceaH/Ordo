import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:ordo/core/data/data_providers.dart';
import 'package:ordo/core/data/sync/sync_engine.dart';
import 'package:ordo/core/money/money.dart';
import 'package:ordo/features/auth/presentation/session_providers.dart';
import 'package:ordo/features/finance/domain/entities/account.dart';
import 'package:ordo/features/finance/domain/month_summary.dart';
import 'package:ordo/features/finance/presentation/finance_providers.dart';
import 'package:ordo/features/home/presentation/mobile_home.dart';

void main() {
  setUpAll(() => initializeDateFormatting('es'));

  for (final width in [360.0, 412.0]) {
    testWidgets('banking-style top lays out at $width px', (tester) async {
      tester.view.physicalSize = Size(width, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            profileProvider.overrideWith((_) async => null),
            syncPhaseProvider.overrideWith((_) => Stream.value(SyncPhase.idle)),
            accountsProvider.overrideWith(
              (_) => Stream.value(const [
                Account(
                  id: 'a',
                  name: 'Ahorro',
                  kind: AccountKind.savings,
                  currency: Currency.hnl,
                ),
                Account(
                  id: 'c',
                  name: 'Tarjeta',
                  kind: AccountKind.credit,
                  currency: Currency.hnl,
                ),
              ]),
            ),
            accountBalancesProvider.overrideWithValue({
              'a': const Money(123456789, Currency.hnl),
              'c': const Money(-2345678, Currency.hnl),
            }),
            activeMonthsProvider.overrideWith(
              (_) => Stream.value([DateTime(2026, 12), DateTime(2026, 11)]),
            ),
            monthSummaryProvider.overrideWithValue(
              const AsyncValue.data({
                Currency.hnl: CurrencyTotals(
                  income: Money(9876543, Currency.hnl),
                  expense: Money(1234567, Currency.hnl),
                ),
              }),
            ),
          ],
          child: const MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                padding: EdgeInsets.all(16),
                child: MobileHomeTop(name: 'Angel Macea'),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(
        find.textContaining(RegExp(r'^Bue(nos|nas) \w+, Angel$')),
        findsOneWidget,
      );
      expect(find.text('Patrimonio neto'), findsOneWidget);
      expect(find.text('Diciembre de 2026'), findsOneWidget);
      expect(find.textContaining('Ahorras'), findsOneWidget);

      // The eye hides every amount.
      expect(find.textContaining('••••'), findsNothing);
      await tester.tap(find.byKey(const Key('home.hideAmounts')));
      await tester.pumpAndSettle();
      expect(find.textContaining('••••'), findsNWidgets(7));

      // Older month through the arrow.
      await tester.tap(find.byTooltip('Mes anterior'));
      await tester.pumpAndSettle();
      expect(find.text('Noviembre de 2026'), findsOneWidget);
    });
  }
}
