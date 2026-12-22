import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ordo/core/money/money.dart';
import 'package:ordo/features/finance/domain/account_portfolio.dart';
import 'package:ordo/features/finance/presentation/portfolio_cards.dart';

const _p = Portfolio(
  currency: Currency.hnl,
  byHolding: {
    Holding.available: 1890734,
    Holding.savings: 5148782,
    Holding.contributions: 2761948,
    Holding.cards: 1792673,
    Holding.loans: 768413,
  },
  assetsByInstitution: [
    ('Banpaís', 4707328),
    ('ELGA', 441454),
    ('BAC', 1888534),
    ('', 2200),
  ],
);

void main() {
  for (final width in [320.0, 460.0, 700.0]) {
    testWidgets('portfolio cards lay out at $width px', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: Center(
                child: SizedBox(
                  width: width,
                  child: const Column(
                    children: [
                      WhereYourMoneyCard(portfolio: _p),
                      CompositionCard(portfolio: _p),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Banpaís'), findsOneWidget);
      expect(find.text('Efectivo'), findsOneWidget);
      expect(find.text('Préstamos'), findsOneWidget);
      expect(find.textContaining('bloqueadas'), findsOneWidget);
    });
  }
}
