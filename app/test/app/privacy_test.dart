import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ordo/app/privacy.dart';
import 'package:ordo/app/router.dart';
import 'package:ordo/features/auth/domain/session_status.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/sample_app.dart';

void main() {
  setUpAll(loadSampleApp);

  const routes = [
    AppRoutes.home,
    AppRoutes.pending,
    AppRoutes.movements,
    AppRoutes.accounts,
    AppRoutes.loans,
    AppRoutes.budget,
    AppRoutes.goals,
    AppRoutes.recurring,
    AppRoutes.reports,
  ];
  for (final width in [375.0, 1440.0]) {
    testWidgets('the eye hides the money of every page at $width px', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({'ordo.hideAmounts': true});
      tester.view.physicalSize = Size(width, 5000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final container = sampleContainer();
      addTearDown(container.dispose);
      await tester.pumpWidget(SampleApp(container: container));
      await tester.pumpAndSettle();
      final amount = RegExp(r'(L|\$) ?\d');
      List<String> shown() => [
        for (final t in tester.widgetList<RichText>(find.byType(RichText)))
          if (amount.hasMatch(t.text.toPlainText())) t.text.toPlainText(),
      ];
      for (final route in routes) {
        container.read(routerProvider).go(route);
        await tester.pumpAndSettle();
        // The sizes of the report are fixed labels, not the user's money.
        final own = shown().where(
          (t) => !RegExp(r'^Menos de L|^L[\d,]+ (a L|o más)').hasMatch(t),
        );
        expect(own, isEmpty, reason: route);
        expect(find.byType(HideAmountsButton), findsOneWidget, reason: route);
      }
      await tester.tap(find.byType(HideAmountsButton));
      await tester.pumpAndSettle();
      expect(shown(), isNotEmpty);
    });
  }
}
