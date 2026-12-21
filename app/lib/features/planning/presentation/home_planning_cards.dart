import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:ordo/app/theme.dart';
import 'package:ordo/app/ui/glass.dart';
import 'package:ordo/core/money/money.dart';
import 'package:ordo/features/auth/domain/session_status.dart';
import 'package:ordo/features/finance/presentation/add_transaction_sheet.dart';
import 'package:ordo/features/planning/domain/planning_logic.dart';

String _money(Money m) => m.format(locale: 'es_419');

String _when(int days) => switch (days) {
  0 => 'Hoy',
  1 => 'Mañana',
  final d => 'En $d días',
};

String _kindLabel(DueKind k) => switch (k) {
  DueKind.card => 'Tarjeta',
  DueKind.loan => 'Cuota',
  DueKind.recurring => 'Pago fijo',
};

/// Days before a card's due date when Hoy starts warning about it.
const cardWarningDays = 5;

/// Loan installments, credit card statements and recurring payments of the
/// coming month. Cards can be paid from here.
class DueSoonCard extends StatelessWidget {
  const DueSoonCard({required this.items, super.key});

  final List<DueItem> items;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final shown = items.take(6).toList();
    return GlassCard(
      key: const Key('home.upcoming'),
      tint: OrdoColors.warning,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CardHeader(
            'Próximos pagos',
            icon: Icons.event_note_outlined,
            trailing: TextButton(
              onPressed: () => context.go(AppRoutes.budget),
              child: const Text('Pagos fijos'),
            ),
          ),
          const SizedBox(height: 8),
          for (final p in shown)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(
                children: [
                  IconTile(
                    switch (p.kind) {
                      DueKind.card => Icons.credit_card,
                      DueKind.loan => Icons.request_quote_outlined,
                      DueKind.recurring =>
                        p.income ? Icons.south_west : Icons.autorenew,
                    },
                    color: p.income ? OrdoColors.income : OrdoColors.warning,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          p.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: sora(14, FontWeight.w600),
                        ),
                        Text(
                          '${_kindLabel(p.kind)} · '
                          '${DateFormat("EEE d 'de' MMM", 'es').format(p.due)}',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        '${p.income ? '+' : ''}${_money(p.amount)}',
                        style: sora(14, FontWeight.w700),
                      ),
                      const SizedBox(height: 4),
                      GlassPill(
                        color: p.daysLeft(now) <= 3
                            ? OrdoColors.expense
                            : OrdoColors.warning,
                        child: Text(_when(p.daysLeft(now))),
                      ),
                    ],
                  ),
                  if (p.kind == DueKind.card)
                    IconButton(
                      key: Key('home.pay.${p.accountId}'),
                      tooltip: 'Pagar tarjeta',
                      icon: const Icon(Icons.payments_outlined),
                      onPressed: () => unawaited(
                        showAddTransactionSheet(
                          context,
                          transferTo: p.accountId,
                          amount: p.amount,
                        ),
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// Warning for a credit card due within [cardWarningDays] days.
class CardDueAlert extends StatelessWidget {
  const CardDueAlert({required this.item, super.key});

  final DueItem item;

  @override
  Widget build(BuildContext context) {
    final days = item.daysLeft(DateTime.now());
    return GlassCard(
      key: Key('home.cardAlert.${item.accountId}'),
      tint: OrdoColors.expense,
      child: Row(
        children: [
          const IconTile(Icons.notifications_active, color: OrdoColors.expense),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Paga tu tarjeta ${item.label}',
                  style: sora(15, FontWeight.w700),
                ),
                Text(
                  '${_money(item.amount)} · vence el '
                  '${DateFormat("EEEE d 'de' MMMM", 'es').format(item.due)} '
                  '(${_when(days).toLowerCase()})',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          FilledButton.icon(
            onPressed: () => unawaited(
              showAddTransactionSheet(
                context,
                transferTo: item.accountId,
                amount: item.amount,
              ),
            ),
            icon: const Icon(Icons.payments_outlined, size: 18),
            label: const Text('Pagar'),
          ),
        ],
      ),
    );
  }
}

/// During the first week of a month, invites to see last month's close.
class MonthCloseBanner extends StatelessWidget {
  const MonthCloseBanner({required this.month, super.key});

  /// The month that closed.
  final DateTime month;

  @override
  Widget build(BuildContext context) => GlassCard(
    key: const Key('home.monthClose'),
    tint: OrdoColors.mint,
    onTap: () => context.go(AppRoutes.monthClose),
    child: Row(
      children: [
        const IconTile(Icons.celebration_outlined, color: OrdoColors.mint),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Tu cierre de ${DateFormat.MMMM('es').format(month)} '
                'está listo',
                style: sora(15, FontWeight.w700),
              ),
              Text(
                'Cuánto ganaste, gastaste y ahorraste, y tus logros.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ),
        ),
        const Icon(Icons.chevron_right),
      ],
    ),
  );
}
