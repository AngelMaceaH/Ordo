import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:ordo/core/util/dates.dart';
import 'package:ordo/features/home/presentation/card_room_card.dart';
import 'package:ordo/features/planning/domain/card_room.dart';
import 'package:ordo/features/planning/presentation/planning_providers.dart';

void main() {
  setUpAll(() => initializeDateFormatting('es'));

  CardRoom room(int debt) => CardRoom(
    income: 1000000,
    saving: 0,
    loans: 0,
    offCard: 0,
    debt: debt,
  );

  Future<void> pump(WidgetTester tester, CardRoom room, int days) =>
      tester.pumpWidget(
        ProviderScope(
          overrides: [
            cardRoomProvider.overrideWithValue(room),
            nextPaydayProvider.overrideWithValue(
              addDays(dayOf(DateTime.now()), days),
            ),
          ],
          child: const MaterialApp(home: Scaffold(body: CardRoomCard())),
        ),
      );

  testWidgets('tells how much a day until the salary', (tester) async {
    await pump(tester, room(100000), 9);
    expect(find.text('Unos L1,000.00 al día por 9 días.'), findsOneWidget);
  });

  testWidgets('not the day before, nor once it is over', (tester) async {
    final daily = find.byKey(const Key('home.cardRoom.daily'));
    await pump(tester, room(100000), 1);
    expect(daily, findsNothing);
    await pump(tester, room(1200000), 9);
    expect(daily, findsNothing);
  });
}
