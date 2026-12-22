import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ordo/app/ui/states.dart';

void main() {
  testWidgets('an error offers to try again', (tester) async {
    var retries = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: StateView.error(title: 'Falló', onRetry: () => retries++),
      ),
    );
    await tester.tap(find.text('Reintentar'));
    expect(retries, 1);
  });

  testWidgets('skeletons stay still with reduced motion', (tester) async {
    await tester.pumpWidget(
      const MediaQuery(
        data: MediaQueryData(disableAnimations: true),
        child: MaterialApp(
          home: Scaffold(body: SkeletonList(rows: 2)),
        ),
      ),
    );
    // Would time out if they kept pulsing.
    await tester.pumpAndSettle();
    expect(find.byType(Skeleton), findsNWidgets(8));
    expect(find.bySemanticsLabel('Cargando'), findsOneWidget);
  });
}
