import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ordo/app/privacy.dart';
import 'package:ordo/app/router.dart';
import 'package:ordo/features/auth/domain/session_status.dart';
import 'package:ordo/features/finance/presentation/add_transaction_sheet.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/sample_app.dart';

void main() {
  setUpAll(loadSampleApp);

  Future<void> press(WidgetTester tester, LogicalKeyboardKey key) async {
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(key);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
  }

  testWidgets(
    'the keyboard registers, hides and changes module',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final container = sampleContainer();
      addTearDown(container.dispose);
      await tester.pumpWidget(SampleApp(container: container));
      await tester.pumpAndSettle();
      String path() => container
          .read(routerProvider)
          .routerDelegate
          .currentConfiguration
          .uri
          .path;

      await press(tester, LogicalKeyboardKey.keyH);
      expect(container.read(hideAmountsProvider), isTrue);
      await press(tester, LogicalKeyboardKey.keyN);
      expect(find.byType(AddTransactionSheet), findsOneWidget);
      // Not behind an open window.
      await press(tester, LogicalKeyboardKey.digit2);
      expect(path(), AppRoutes.home);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.byType(AddTransactionSheet), findsNothing);
      await press(tester, LogicalKeyboardKey.digit2);
      expect(path(), AppRoutes.fitness);
      await press(tester, LogicalKeyboardKey.digit4);
      expect(path(), AppRoutes.life);
      await press(tester, LogicalKeyboardKey.digit1);
      expect(path(), AppRoutes.home);

      container.read(routerProvider).go(AppRoutes.settings);
      await tester.pumpAndSettle();
      expect(find.text('Atajos de teclado'), findsOneWidget);
      expect(find.text('Ctrl + N'), findsOneWidget);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.windows),
  );
}
