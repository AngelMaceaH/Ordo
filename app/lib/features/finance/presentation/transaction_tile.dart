import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:ordo/app/privacy.dart';
import 'package:ordo/app/theme.dart';
import 'package:ordo/app/ui/glass.dart';
import 'package:ordo/core/data/data_providers.dart';
import 'package:ordo/features/finance/domain/entities/transaction.dart';
import 'package:ordo/features/finance/presentation/add_transaction_sheet.dart';
import 'package:ordo/features/planning/domain/planning.dart';
import 'package:ordo/features/planning/presentation/planning_providers.dart';

const String _moneyLocale = 'es_419';

/// Banks write merchants in capitals: "SUPERMERCADO LA COLONIA" reads better
/// as "Supermercado La Colonia". Initials stay (KFC, UNO), and so do names
/// with lowercase letters.
String readableName(String name) {
  if (name != name.toUpperCase()) return name;
  return name
      .split(' ')
      .map(
        (w) => name.length <= 3 || !w.contains(RegExp('[AEIOUÁÉÍÓÚÜY]'))
            ? w
            : w.characters.first + w.substring(1).toLowerCase(),
      )
      .join(' ');
}

/// Title of a movement: its merchant, or its kind when it has none.
String transactionTitle(Transaction tx) => switch (tx.merchant) {
  final m? => readableName(m),
  null => switch (tx.direction) {
    TransactionDirection.expense => 'Gasto',
    TransactionDirection.income => 'Ingreso',
    TransactionDirection.transfer => 'Transferencia entre tus cuentas',
  },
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

/// Icon of a movement: its category, or its direction without one.
class TransactionIcon extends ConsumerWidget {
  const TransactionIcon({required this.tx, super.key});

  final Transaction tx;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (tx.isTransfer) {
      return IconTile(Icons.swap_horiz, color: OrdoColors.textMuted);
    }
    if (tx.direction == TransactionDirection.income) {
      return IconTile(Icons.south_west, color: OrdoColors.income);
    }
    final category = tx.categoryId == null
        ? null
        : (ref.watch(categoriesProvider).value ?? const <Category>[])
              .where((c) => c.id == tx.categoryId)
              .firstOrNull;
    return IconTile(
      category == null
          ? Icons.shopping_bag_outlined
          : categoryIcon(category.icon),
    );
  }
}

/// Signed amount of a movement: expenses with a minus, incomes in mint,
/// transfers unsigned.
class TransactionAmount extends StatelessWidget {
  const TransactionAmount({
    required this.tx,
    this.hidden = false,
    super.key,
  });

  final Transaction tx;

  /// Shows dots instead of the figure.
  final bool hidden;

  @override
  Widget build(BuildContext context) {
    final amount = masked(
      tx.amount.format(locale: _moneyLocale),
      hidden: hidden || AmountPrivacy.hidden(context),
      symbol: tx.amount.currency.symbol,
    );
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
      style: sora(14, FontWeight.w600).copyWith(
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
    this.relativeDate = false,
    super.key,
  });

  final Transaction tx;
  final String? accountName;
  final String? categoryName;
  final String dateFormat;

  /// "Hoy" and "Ayer" for the last two days.
  final bool relativeDate;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    // The year only when it is not this one: more room on phones.
    final format = tx.occurredAt.year == DateTime.now().year
        ? dateFormat.replaceFirst(' y', '')
        : dateFormat;
    final now = DateTime.now();
    final at = tx.occurredAt.toLocal();
    final day = DateTime.utc(at.year, at.month, at.day);
    final ago = DateTime.utc(
      now.year,
      now.month,
      now.day,
    ).difference(day).inDays;
    final date = relativeDate && ago == 0
        ? 'Hoy'
        : relativeDate && ago == 1
        ? 'Ayer'
        : DateFormat(format, 'es').format(tx.occurredAt);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          transactionTitle(tx),
          maxLines: 2,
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
          maxLines: 2,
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
    this.hidden = false,
    this.relativeDate = false,
    super.key,
  });

  final Transaction tx;
  final String? accountName;
  final String dateFormat;
  final bool hidden;
  final bool relativeDate;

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
          borderRadius: BorderRadius.circular(OrdoRadius.sm),
        ),
        child: Icon(Icons.delete_outline, color: OrdoColors.expense),
      ),
      onDismissed: (_) => deleteTransactionWithUndo(context, ref, tx),
      child: InkWell(
        key: Key('home.tx.${tx.id}'),
        borderRadius: BorderRadius.circular(OrdoRadius.sm),
        onTap: () => showAddTransactionSheet(context, edit: tx),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 11),
          child: Row(
            children: [
              TransactionIcon(tx: tx),
              const SizedBox(width: 12),
              Expanded(
                child: TransactionText(
                  tx: tx,
                  accountName: accountName,
                  dateFormat: relativeDate ? 'd MMM' : dateFormat,
                  relativeDate: relativeDate,
                ),
              ),
              const SizedBox(width: 10),
              RowEnd(
                child: TransactionAmount(tx: tx, hidden: hidden),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
