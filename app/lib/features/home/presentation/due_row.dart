import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:ordo/app/privacy.dart';
import 'package:ordo/app/shell.dart';
import 'package:ordo/app/theme.dart';
import 'package:ordo/app/ui/glass.dart';
import 'package:ordo/features/finance/presentation/add_transaction_sheet.dart';
import 'package:ordo/features/planning/domain/planning_logic.dart';

/// Days before a due date when a payment starts to stand out.
const dueWarningDays = 5;

String _when(DateTime due, int days) => switch (days) {
  < 0 => 'Venció el ${DateFormat("d 'de' MMMM", 'es').format(due)}',
  0 => 'Vence hoy',
  1 => 'Vence mañana',
  <= dueWarningDays => 'Vence en $days días',
  _ => DateFormat("d 'de' MMMM", 'es').format(due),
};

/// A payment coming up: a loan installment, a card statement (which can be
/// paid from here) or a recurring payment.
class DueRow extends StatelessWidget {
  const DueRow({required this.item, this.hidden = false, super.key});

  final DueItem item;
  final bool hidden;

  @override
  Widget build(BuildContext context) {
    final days = item.daysLeft(DateTime.now());
    final amount = masked(
      item.amount.format(locale: 'es_419'),
      hidden: hidden || AmountPrivacy.hidden(context),
      symbol: item.amount.currency.symbol,
    );
    final card = item.kind == DueKind.card;
    return ListRow(
      title: card ? 'Tarjeta ${item.label}' : item.label,
      subtitle: _when(item.due, days),
      subtitleColor: !item.income && days <= dueWarningDays
          ? OrdoColors.warning
          : null,
      // On a phone the button goes under the amount, both at full size.
      trailing: Flex(
        direction: MediaQuery.sizeOf(context).width < wideLayout
            ? Axis.vertical
            : Axis.horizontal,
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: MediaQuery.sizeOf(context).width < wideLayout
            ? CrossAxisAlignment.end
            : CrossAxisAlignment.center,
        children: [
          Text(
            item.income ? '+$amount' : amount,
            style: sora(
              14,
              FontWeight.w600,
            ).copyWith(color: item.income ? OrdoColors.income : null),
          ),
          if (card) ...[
            const SizedBox(width: 4),
            TextButton(
              key: Key('home.pay.${item.accountId}'),
              onPressed: () => unawaited(
                showAddTransactionSheet(
                  context,
                  transferTo: item.accountId,
                  amount: item.amount,
                ),
              ),
              child: const Text('Pagar'),
            ),
          ],
        ],
      ),
    );
  }
}
