import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:ordo/app/theme.dart';
import 'package:ordo/app/ui/glass.dart';
import 'package:ordo/core/data/data_providers.dart';
import 'package:ordo/features/finance/domain/entities/transaction.dart';
import 'package:ordo/features/finance/presentation/add_transaction_sheet.dart';

const String _moneyLocale = 'es_419';

/// Title of a movement: its merchant, or its kind when it has none.
String transactionTitle(Transaction tx) =>
    tx.merchant ??
    switch (tx.direction) {
      TransactionDirection.expense => 'Gasto',
      TransactionDirection.income => 'Ingreso',
      TransactionDirection.transfer => 'Transferencia entre tus cuentas',
    };

/// "Préstamo a Ana" / "Te pagó Ana", or `null` if it is not a loan.
String? loanLabel(Transaction tx) => switch (tx.loan) {
  LoanRole.lent => 'Préstamo a ${tx.counterparty}',
  LoanRole.repaid => 'Te pagó ${tx.counterparty}',
  null => tx.installments == null ? null : 'En ${tx.installments} cuotas',
};

/// The account of a movement by name; "From → To" for a transfer.
String? transactionAccounts(Transaction tx, Map<String, String> names) {
  final from = names[tx.accountId];
  if (!tx.isTransfer) return from;
  return '${from ?? '?'} → ${names[tx.toAccountId] ?? 'elige destino'}';
}

/// Icon of a movement, colored by direction.
class TransactionIcon extends StatelessWidget {
  const TransactionIcon({required this.tx, super.key});

  final Transaction tx;

  @override
  Widget build(BuildContext context) {
    return switch (tx.direction) {
      TransactionDirection.expense => const IconTile(
        Icons.shopping_bag_outlined,
      ),
      TransactionDirection.income => IconTile(
        Icons.savings_outlined,
        color: OrdoColors.income,
      ),
      TransactionDirection.transfer => IconTile(
        Icons.swap_horiz,
        color: OrdoColors.mint,
      ),
    };
  }
}

/// Signed amount of a movement: expenses with a minus, incomes in mint,
/// transfers unsigned.
class TransactionAmount extends StatelessWidget {
  const TransactionAmount({required this.tx, super.key});

  final Transaction tx;

  @override
  Widget build(BuildContext context) {
    final amount = tx.amount.format(locale: _moneyLocale);
    // Muted when it doesn't count as this month's spending or earning.
    final loan = tx.loan != null || tx.installments != null;
    final (text, color) = switch (tx.direction) {
      TransactionDirection.expense => (
        '-$amount',
        loan ? OrdoColors.textMuted : OrdoColors.text,
      ),
      TransactionDirection.income => (
        '+$amount',
        loan ? OrdoColors.textMuted : OrdoColors.income,
      ),
      TransactionDirection.transfer => (amount, OrdoColors.textMuted),
    };
    return Text(
      text,
      style: sora(15, FontWeight.w700).copyWith(
        color: color,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
    );
  }
}

/// Title and date line of a movement; [accountName], when given, follows
/// the date.
class TransactionText extends StatelessWidget {
  const TransactionText({
    required this.tx,
    this.accountName,
    this.categoryName,
    this.dateFormat = 'd MMM · HH:mm',
    super.key,
  });

  final Transaction tx;
  final String? accountName;
  final String? categoryName;
  final String dateFormat;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    // The year only when it is not this one: more room on phones.
    final format = tx.occurredAt.year == DateTime.now().year
        ? dateFormat.replaceFirst(' y', '')
        : dateFormat;
    final date = DateFormat(format, 'es').format(tx.occurredAt);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          transactionTitle(tx),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.titleSmall,
        ),
        const SizedBox(height: 2),
        Text(
          [
            date,
            ?loanLabel(tx),
            ?categoryName,
            ?accountName,
          ].join(' · '),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.bodySmall,
        ),
      ],
    );
  }
}

/// Deletes [tx] and offers to undo it.
void deleteTransactionWithUndo(
  BuildContext context,
  WidgetRef ref,
  Transaction tx,
) {
  final repo = ref.read(transactionRepositoryProvider);
  final messenger = ScaffoldMessenger.of(context);
  unawaited(repo.delete(tx.id));
  messenger.showSnackBar(
    SnackBar(
      content: const Text('Movimiento eliminado'),
      action: SnackBarAction(
        label: 'Deshacer',
        onPressed: () => unawaited(repo.save(tx)),
      ),
    ),
  );
}

/// A movement in a list: tap to edit, swipe left to delete. [dateFormat]
/// shapes the date line; [accountName], when given, follows it.
class TransactionTile extends ConsumerWidget {
  const TransactionTile({
    required this.tx,
    this.accountName,
    this.dateFormat = 'd MMM · HH:mm',
    super.key,
  });

  final Transaction tx;
  final String? accountName;
  final String dateFormat;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Dismissible(
      key: ValueKey(tx.id),
      direction: DismissDirection.endToStart,
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 20),
        decoration: BoxDecoration(
          color: OrdoColors.expense.withValues(alpha: 0.18),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Icon(Icons.delete_outline, color: OrdoColors.expense),
      ),
      onDismissed: (_) => deleteTransactionWithUndo(context, ref, tx),
      child: InkWell(
        key: Key('home.tx.${tx.id}'),
        borderRadius: BorderRadius.circular(16),
        onTap: () => showAddTransactionSheet(context, edit: tx),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(
            children: [
              TransactionIcon(tx: tx),
              const SizedBox(width: 12),
              Expanded(
                child: TransactionText(
                  tx: tx,
                  accountName: accountName,
                  dateFormat: dateFormat,
                ),
              ),
              const SizedBox(width: 10),
              TransactionAmount(tx: tx),
            ],
          ),
        ),
      ),
    );
  }
}
