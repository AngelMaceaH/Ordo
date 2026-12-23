import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ordo/app/router.dart';
import 'package:ordo/features/auth/domain/session_status.dart';
import 'package:ordo/features/rewards/domain/reward.dart';

import '../../support/sample_app.dart';

void main() {
  setUpAll(loadSampleApp);

  Future<void> open(WidgetTester tester, FakeRewards rewards) async {
    tester.view.physicalSize = const Size(375, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final container = sampleContainer(rewards: rewards);
    addTearDown(container.dispose);
    await tester.pumpWidget(SampleApp(container: container));
    await tester.pumpAndSettle();
    container.read(routerProvider).go(AppRoutes.rewards);
    await tester.pumpAndSettle();
  }

  Future<void> redeem(WidgetTester tester) async {
    await tester.tap(find.byKey(const Key('reward.redeem.Café con postre')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('reward.redeem.confirm')));
    await tester.pumpAndSettle();
  }

  test('XP adds up by source, the highest first', () {
    expect(
      xpBySource({
        'habit_done': 15,
        'habit_week': 10,
        'income_logged': 10,
        'goal_25': 25,
      }),
      [(XpSource.finance, 35), (XpSource.habits, 15), (XpSource.weeks, 10)],
    );
  });

  testWidgets('only what the XP reaches can be taken', (tester) async {
    final rewards = FakeRewards();
    await open(tester, rewards);
    expect(find.text('500 XP'), findsOneWidget);
    expect(find.byKey(const Key('reward.redeem.Noche de cine')), findsNothing);
    expect(find.text('Te faltan 300 XP'), findsOneWidget);
    expect(find.text('Helado'), findsOneWidget);

    await tester.tap(find.byKey(const Key('reward.redeem.Café con postre')));
    await tester.pumpAndSettle();
    expect(find.textContaining('te quedarán 350 XP'), findsOneWidget);
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();
    expect(rewards.redeemed, isEmpty);

    await redeem(tester);
    expect(rewards.redeemed.single.$1, 'r1');
    expect(find.textContaining('¡Disfrútalo!'), findsOneWidget);
  });

  testWidgets('trying again after losing the answer is the same purchase', (
    tester,
  ) async {
    final rewards = FakeRewards()..outcome = RedeemOutcome.offline;
    await open(tester, rewards);
    await redeem(tester);
    rewards.outcome = RedeemOutcome.done;
    await redeem(tester);
    await redeem(tester);
    final ids = [for (final r in rewards.redeemed) r.$2];
    expect(ids[1], ids[0]);
    expect(ids[2], isNot(ids[1]));
  });

  testWidgets('a reward needs a name and a price', (tester) async {
    final rewards = FakeRewards(empty: true);
    await open(tester, rewards);
    await tester.tap(find.byKey(const Key('shell.add')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('reward.save')));
    await tester.pumpAndSettle();
    expect(find.text('Ponle un nombre'), findsOneWidget);
    expect(find.text('Escribe cuánto XP cuesta'), findsOneWidget);
    await tester.tap(find.text('Noche de cine'));
    await tester.tap(find.byKey(const Key('reward.save')));
    await tester.pumpAndSettle();
    expect(rewards.rewards.single.cost, 300);
  });
}
