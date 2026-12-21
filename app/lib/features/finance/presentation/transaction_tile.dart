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
    (tx.direction == TransactionDirection.expense ? 'Gasto' : 'Ingreso');

/// Icon of a movement, colored by direction.
class TransactionIcon extends StatelessWidget {
  const TransactionIcon({required this.tx, super.key});

  final Transaction tx;

  @override
  Widget build(BuildContext context) {
    final isExpense = tx.direction == TransactionDirection.expense;
    return IconTile(
      isExpense ? Icons.shopping_bag_outlined : Icons.savings_outlined,
      color: isExpense ? OrdoColors.indigoLight : OrdoColors.income,
    );
  }
}

/// Signed amount of a movement: expenses with a minus, incomes in mint.
class TransactionAmount extends StatelessWidget {
  const TransactionAmount({required this.tx, super.key});

  final Transaction tx;

  @override
  Widget build(BuildContext context) {
    final isExpense = tx.direction == TransactionDirection.expense;
    final amount = tx.amount.format(locale: _moneyLocale);
    return Text(
      isExpense ? '-$amount' : '+$amount',
      style: sora(15, FontWeight.w700).copyWith(
        color: isExpense ? OrdoColors.text : OrdoColors.income,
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
    this.dateFormat = 'd MMM · HH:mm',
    super.key,
  });

  final Transaction tx;
  final String? accountName;
  final String dateFormat;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final date = DateFormat(dateFormat, 'es').format(tx.occurredAt);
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
          accountName == null ? date : '$date · $accountName',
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
        child: const Icon(Icons.delete_outline, color: OrdoColors.expense),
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
