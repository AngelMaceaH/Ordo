import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ordo/app/appearance.dart';
import 'package:ordo/app/router.dart';
import 'package:ordo/app/ui/app_footer.dart';

import '../support/sample_app.dart';

void main() {
  setUpAll(loadSampleApp);

  for (final size in const [Size(360, 640), Size(1280, 800)]) {
    testWidgets('is under every page at ${size.width} px', (tester) async {
      tester.view
        ..physicalSize = size
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final container = sampleContainer();
      addTearDown(container.dispose);
      await tester.pumpWidget(SampleApp(container: container));
      final footer = find.text('© ${DateTime.now().year} Angel Macea');
      for (final route in sampleRoutes) {
        container.read(routerProvider).go(route);
        await tester.pumpAndSettle();
        expect(footer.hitTestable(), findsOneWidget, reason: route);
      }
      // Its place is for the page while writing.
      tester.view.viewInsets = const FakeViewPadding(bottom: 290);
      await tester.pumpAndSettle();
      expect(footer, findsNothing);
    });
  }

  testWidgets('follows the year', (tester) async {
    Widget at(DateTime now) => ProviderScope(
      key: ValueKey(now),
      overrides: [clockProvider.overrideWith((_) => Stream.value(now))],
      child: const MaterialApp(home: Scaffold(body: AppFooter())),
    );
    for (final year in [2026, 2027]) {
      await tester.pumpWidget(at(DateTime(year, 6)));
      await tester.pumpAndSettle();
      expect(find.text('© $year Angel Macea'), findsOneWidget);
    }
  });
}
