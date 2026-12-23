import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ordo/app/router.dart';
import 'package:ordo/app/theme.dart';
import 'package:ordo/features/auth/domain/session_status.dart';
import 'package:ordo/features/finance/presentation/movements_page.dart';
import 'package:ordo/features/planning/presentation/planning_providers.dart';
import 'package:ordo/features/reports/domain/report_period.dart';
import 'package:ordo/features/reports/presentation/report_providers.dart';

import '../../support/sample_app.dart';

void main() {
  setUpAll(loadSampleApp);

  Future<ProviderContainer> open(
    WidgetTester tester,
    Size size, {
    bool history = true,
    OrdoPalette palette = OrdoPalette.light,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final container = sampleContainer(
      movements: history ? sampleHistory() : null,
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      SampleApp(container: container, palette: palette),
    );
    await tester.pumpAndSettle();
    container.read(routerProvider).go(AppRoutes.reports);
    await tester.pumpAndSettle();
    return container;
  }

  for (final size in const [Size(360, 9000), Size(2560, 3000)]) {
    testWidgets('every span fits ${size.width} px', (tester) async {
      await open(tester, size);
      for (final span in ReportSpan.values) {
        await tester.tap(find.text(span.label));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: span.label);
        expect(find.byKey(const Key('report.figures')), findsOneWidget);
        for (final by in ['Comercio', 'Cuenta', 'Categoría']) {
          await tester.tap(find.text(by));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull, reason: '$by ${span.label}');
        }
        await tester.tap(find.byKey(const Key('report.older')));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: 'older ${span.label}');
        await tester.tap(find.byKey(const Key('report.newer')));
        await tester.pumpAndSettle();
      }
    });
  }

  testWidgets('a year lists how its months closed', (tester) async {
    final container = await open(tester, const Size(1280, 4000));
    final month = container
        .read(monthClosesProvider)
        .firstWhere((c) => c.period.month.year == DateTime.now().year)
        .period
        .month;
    await tester.tap(find.byKey(Key('report.close.${month.month}')));
    await tester.pumpAndSettle();
    expect(container.read(shownCloseProvider), month);
    expect(find.byKey(const Key('close.play')), findsOneWidget);
  });

  testWidgets('a month of the table opens its report', (tester) async {
    final container = await open(tester, const Size(1280, 4000));
    await tester.tap(find.text(ReportSpan.quarter.label));
    await tester.pumpAndSettle();
    final row = find.descendant(
      of: find.byKey(const Key('report.months')),
      matching: find.byType(InkWell),
    );
    await tester.tap(row.first);
    await tester.pumpAndSettle();
    expect(container.read(reportPeriodProvider).span, ReportSpan.month);
    expect(find.byKey(const Key('report.months')), findsNothing);
  });

  testWidgets('a merchant opens its movements in those dates', (tester) async {
    final container = await open(tester, const Size(1280, 4000));
    await tester.tap(find.text('Comercio'));
    await tester.pumpAndSettle();
    await tester.tap(
      find
          .descendant(
            of: find.byKey(const Key('report.where')),
            matching: find.text('Supermercado La Colonia'),
          )
          .first,
    );
    await tester.pumpAndSettle();
    expect(
      container.read(movementFilterProvider).query,
      'SUPERMERCADO LA COLONIA',
    );
    expect(
      container.read(movementRangeProvider).from,
      DateTime(DateTime.now().year),
    );
  });

  testWidgets('a category opens its movements, and can be cleared', (
    tester,
  ) async {
    final container = await open(tester, const Size(1280, 4000));
    await tester.tap(
      find
          .descendant(
            of: find.byKey(const Key('report.where')),
            matching: find.byType(InkWell),
          )
          .last,
    );
    await tester.pumpAndSettle();
    expect(container.read(movementFilterProvider).categoryId, isNotNull);
    await tester.tap(find.byKey(const Key('movements.category')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Todas las categorías').last);
    await tester.pumpAndSettle();
    expect(container.read(movementFilterProvider).categoryId, isNull);
  });

  testWidgets('phones reach it from Movimientos', (tester) async {
    final container = await open(tester, const Size(375, 812));
    container.read(routerProvider).go(AppRoutes.movements);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Reportes'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('report.span')), findsOneWidget);
  });

  testWidgets('says since when there are records', (tester) async {
    await open(tester, const Size(1280, 3000), history: false);
    expect(find.byKey(const Key('report.notice')), findsOneWidget);
  });
}
