import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ordo/app/router.dart';
import 'package:ordo/features/finance/domain/entities/transaction.dart';
import 'package:ordo/features/finance/presentation/movements_page.dart';

import '../support/sample_app.dart';

void main() {
  setUpAll(loadSampleApp);

  for (final (size, opener, isDialog) in const [
    (Size(375, 812), 'shell.add', false),
    (Size(1280, 800), 'movements.add', true),
    (Size(2560, 1370), 'movements.add', true),
  ]) {
    testWidgets('the form dims the whole window at ${size.width} px', (
      tester,
    ) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final container = sampleContainer();
      await tester.pumpWidget(SampleApp(container: container));
      container.read(routerProvider).go('/movements');
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(Key(opener)));
      await tester.pumpAndSettle();

      expect(tester.getSize(find.byType(ModalBarrier).last), size);
      expect(find.byType(Dialog), isDialog ? findsOneWidget : findsNothing);

      await tester.pumpWidget(const SizedBox());
      container.dispose();
      await tester.pump(const Duration(seconds: 1));
    });
  }

  testWidgets('totals show only the figures of the filter', (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final container = sampleContainer();
    await tester.pumpWidget(SampleApp(container: container));
    container.read(routerProvider).go('/movements');
    await tester.pumpAndSettle();
    expect(find.text('Balance'), findsOneWidget);
    container
        .read(movementFilterProvider.notifier)
        .update(
          (f) => f.copyWith(direction: () => TransactionDirection.expense),
        );
    await tester.pumpAndSettle();
    expect(find.text('Balance'), findsNothing);
    expect(find.text('ingresos menos gastos'), findsNothing);

    await tester.pumpWidget(const SizedBox());
    container.dispose();
    await tester.pump(const Duration(seconds: 1));
  });
}
