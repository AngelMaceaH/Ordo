import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:ordo/app/privacy.dart';
import 'package:ordo/app/theme.dart';
import 'package:ordo/app/ui/glass.dart';
import 'package:ordo/core/money/money.dart';
import 'package:ordo/core/util/dates.dart';
import 'package:ordo/features/planning/presentation/planning_providers.dart';

/// What is left to spend with the credit card without touching the savings.
/// Nothing until there is a card, a fixed income and budgets.
class CardRoomCard extends ConsumerWidget {
  const CardRoomCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final room = ref.watch(cardRoomProvider);
    if (room == null) return const SizedBox.shrink();
    final hidden = ref.watch(hideAmountsProvider);
    final small = Theme.of(context).textTheme.bodySmall;
    String money(int minor) => masked(
      Money(minor.abs(), Currency.hnl).format(locale: 'es_419'),
      hidden: hidden,
      symbol: Currency.hnl.symbol,
    );
    final over = room.left < 0;
    final payday = ref.watch(nextPaydayProvider);
    final until = payday == null
        ? ''
        : ' hasta el ${DateFormat("d 'de' MMMM", 'es').format(payday)}';
    // The payday itself already has its own money.
    final days = payday == null ? 0 : daysBetween(DateTime.now(), payday);
    final owed = 'Debes ${money(room.debt)} de ${money(room.limit)}.';
    return Padding(
      padding: const EdgeInsets.only(top: OrdoSpace.md),
      child: GlassCard(
        key: const Key('home.cardRoom'),
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              over
                  ? 'Te pasaste en la tarjeta por'
                  : 'Puedes usar en la tarjeta$until',
              style: small,
            ),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                money(room.left),
                style: sora(24, FontWeight.w600, ls: -0.4).copyWith(
                  color: over ? OrdoColors.expense : null,
                ),
              ),
            ),
            if (!over && days > 1 && room.left > 0)
              Text(
                'Unos ${money(room.left ~/ days)} al día por $days días.',
                key: const Key('home.cardRoom.daily'),
                style: small,
              ),
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(OrdoRadius.full),
              child: ExcludeSemantics(
                child: LinearProgressIndicator(
                  value: room.limit == 0
                      ? 1
                      : (room.debt / room.limit).clamp(0, 1).toDouble(),
                  minHeight: 8,
                  color: over ? OrdoColors.expense : null,
                ),
              ),
            ),
            const SizedBox(height: 10),
            Text(
              over
                  ? '$owed Lo que te pasaste saldrá de tu ahorro.'
                  : '$owed Así te quedan ${money(room.saving)} para ahorrar.',
              style: small,
            ),
          ],
        ),
      ),
    );
  }
}
