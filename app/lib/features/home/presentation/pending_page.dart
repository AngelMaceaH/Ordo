import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:ordo/app/privacy.dart';
import 'package:ordo/app/shell.dart';
import 'package:ordo/app/theme.dart';
import 'package:ordo/app/ui/glass.dart';
import 'package:ordo/app/ui/motion.dart';
import 'package:ordo/app/ui/page.dart';
import 'package:ordo/app/ui/states.dart';
import 'package:ordo/core/data/data_providers.dart';
import 'package:ordo/core/money/money.dart';
import 'package:ordo/features/auth/domain/session_status.dart';
import 'package:ordo/features/auth/presentation/session_providers.dart';
import 'package:ordo/features/finance/domain/account_portfolio.dart';
import 'package:ordo/features/finance/domain/entities/account.dart';
import 'package:ordo/features/finance/domain/entities/transaction.dart';
import 'package:ordo/features/finance/presentation/add_transaction_sheet.dart';
import 'package:ordo/features/finance/presentation/finance_providers.dart';
import 'package:ordo/features/finance/presentation/transaction_tile.dart';
import 'package:ordo/features/home/presentation/due_row.dart';
import 'package:ordo/features/planning/domain/planning.dart';
import 'package:ordo/features/planning/domain/planning_logic.dart';
import 'package:ordo/features/planning/presentation/payment_reminder_card.dart';
import 'package:ordo/features/planning/presentation/planning_providers.dart';

/// What needs the user: movements captured from the banks to confirm or
/// discard, and the payments of the coming month.
class PendingPage extends ConsumerWidget {
  const PendingPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final review = ref.watch(pendingReviewProvider);
    final due = ref.watch(dueSoonProvider);
    return ShellPage(
      title: 'Pendientes',
      amounts: true,
      children: [
        ResponsiveColumns(
          minWidth: 420,
          gap: OrdoSpace.md,
          items: [
            GlassCard(
              key: const Key('pending.review'),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  CardHeader(
                    'Por revisar',
                    trailing: _confirmable(review.value).length < 3
                        ? null
                        : TextButton(
                            key: const Key('pending.confirmAll'),
                            onPressed: () => unawaited(
                              _confirmAll(
                                context,
                                ref,
                                _confirmable(review.value),
                              ),
                            ),
                            child: const Text('Confirmar todos'),
                          ),
                  ),
                  const SizedBox(height: 8),
                  review.when(
                    loading: SkeletonList.new,
                    error: (_, _) => StateView.error(
                      title: 'No se pudieron cargar',
                      onRetry: () => ref.invalidate(pendingReviewProvider),
                    ),
                    data: (items) => items.isEmpty
                        ? const StateView.empty(
                            icon: Icons.check,
                            title: 'Todo al día',
                            detail:
                                'Lo que llegue de tus bancos aparecerá aquí.',
                          )
                        : AnimatedSize(
                            duration: const Duration(milliseconds: 250),
                            curve: Curves.easeOutCubic,
                            alignment: Alignment.topCenter,
                            child: Column(
                              children: [
                                for (final (i, tx) in items.indexed)
                                  FadeSlideIn.nth(
                                    i,
                                    key: ValueKey(tx.id),
                                    child: _PendingRow(tx: tx),
                                  ),
                              ],
                            ),
                          ),
                  ),
                ],
              ),
            ),
            GlassCard(
              key: const Key('pending.due'),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  CardHeader(
                    'Próximos pagos',
                    trailing: TextButton(
                      onPressed: () => context.go(AppRoutes.recurring),
                      child: const Text('Pagos fijos'),
                    ),
                  ),
                  if (due.isEmpty)
                    const StateView.empty(
                      icon: Icons.event_available_outlined,
                      title: 'Sin pagos en el próximo mes',
                    )
                  else ...[
                    _BeforePayday(due: due),
                    RowGroup(children: [for (final d in due) DueRow(item: d)]),
                  ],
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      key: const Key('pending.payday'),
                      onPressed: () => context.go(AppRoutes.payday),
                      icon: const Icon(Icons.payments_outlined, size: 18),
                      label: const Text('Preparar mi día de pago'),
                    ),
                  ),
                ],
              ),
            ),
            if (ref.watch(paymentReminderProvider) != null)
              const PaymentReminderCard(),
          ],
        ),
      ],
    );
  }
}

/// Those that only need a yes: a transfer without its destination needs more.
List<Transaction> _confirmable(List<Transaction>? items) => [
  for (final t in items ?? const <Transaction>[])
    if (!t.isTransfer || t.toAccountId != null) t,
];

Future<void> _confirmAll(
  BuildContext context,
  WidgetRef ref,
  List<Transaction> items,
) async {
  final repo = ref.read(transactionRepositoryProvider);
  final sure = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text('¿Confirmar ${items.length} movimientos?'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final t in items)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(
                  children: [
                    Expanded(child: Text(transactionTitle(t))),
                    const SizedBox(width: 12),
                    TransactionAmount(tx: t),
                  ],
                ),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(false),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          key: const Key('pending.confirmAll.yes'),
          onPressed: () => Navigator.of(ctx).pop(true),
          child: const Text('Confirmar'),
        ),
      ],
    ),
  );
  if (sure != true) return;
  for (final t in items) {
    await repo.confirm(t.id);
  }
}

/// What has to be paid before the next income, next to what there is.
class _BeforePayday extends ConsumerWidget {
  const _BeforePayday({required this.due});

  final List<DueItem> due;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final currency =
        ref.watch(profileProvider).value?.defaultCurrency ?? Currency.hnl;
    final before = dueBeforeIncome(due, currency);
    if (before == null || before.total.isZero) return const SizedBox.shrink();
    final liquid = Money(
      portfolio(
        ref.watch(accountsProvider).value ?? const <Account>[],
        ref.watch(accountBalancesProvider),
        currency,
      ).liquid,
      currency,
    );
    final short = liquid.compareTo(before.total) < 0;
    final theme = Theme.of(context).textTheme;
    final day = DateFormat("d 'de' MMMM", 'es').format(before.until);
    return Padding(
      key: const Key('pending.beforePayday'),
      padding: const EdgeInsets.only(top: 4, bottom: OrdoSpace.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Por pagar antes del $day', style: theme.bodySmall),
          Text(
            moneyText(context, before.total),
            style: sora(
              24,
              FontWeight.w700,
            ).copyWith(color: short ? OrdoColors.expense : null),
          ),
          Text(
            'Tienes ${moneyText(context, liquid)}'
            '${short ? ', no alcanza todavía' : ''}.',
            style: theme.bodySmall,
          ),
        ],
      ),
    );
  }
}

class _PendingRow extends ConsumerStatefulWidget {
  const _PendingRow({required this.tx});

  final Transaction tx;

  @override
  ConsumerState<_PendingRow> createState() => _PendingRowState();
}

class _PendingRowState extends ConsumerState<_PendingRow> {
  bool? _confirmed;

  Future<void> _resolve({required bool confirm}) async {
    if (_confirmed != null) return;
    // A transfer needs its destination before it can count.
    if (confirm && widget.tx.isTransfer && widget.tx.toAccountId == null) {
      return showAddTransactionSheet(context, edit: widget.tx, confirm: true);
    }
    final repo = ref.read(transactionRepositoryProvider);
    setState(() => _confirmed = confirm);
    await Future<void>.delayed(const Duration(milliseconds: 420));
    await (confirm ? repo.confirm(widget.tx.id) : repo.delete(widget.tx.id));
  }

  @override
  Widget build(BuildContext context) {
    final tx = widget.tx;
    final done = _confirmed;
    final names = {
      for (final a in ref.watch(accountsProvider).value ?? const <Account>[])
        a.id: a.name,
    };
    // Often suggested by the server: shown so confirming it is a choice.
    final category = tx.categoryId == null
        ? null
        : (ref.watch(categoriesProvider).value ?? const <Category>[])
              .where((c) => c.id == tx.categoryId)
              .firstOrNull
              ?.name;
    // On phones the amount goes below, so the name has room.
    final narrow = MediaQuery.sizeOf(context).width < wideLayout;
    final text = TransactionText(
      tx: tx,
      accountName: transactionAccounts(tx, names),
      categoryName: category,
    );
    return AnimatedOpacity(
      opacity: done == null ? 1 : 0,
      duration: const Duration(milliseconds: 380),
      child: AnimatedSlide(
        offset: done == null ? Offset.zero : Offset(done ? 0.15 : -0.15, 0),
        duration: const Duration(milliseconds: 380),
        curve: Curves.easeInCubic,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(
            children: [
              switch (tx.direction) {
                TransactionDirection.expense => IconTile(
                  Icons.north_east,
                  color: OrdoColors.expense,
                ),
                TransactionDirection.income => IconTile(
                  Icons.south_west,
                  color: OrdoColors.income,
                ),
                TransactionDirection.transfer => IconTile(
                  Icons.swap_horiz,
                  color: OrdoColors.mint,
                ),
              },
              const SizedBox(width: 12),
              Expanded(
                child: narrow
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          text,
                          TransactionAmount(tx: tx),
                        ],
                      )
                    : text,
              ),
              if (!narrow) TransactionAmount(tx: tx),
              const SizedBox(width: 8),
              _RoundAction(
                tooltip: 'Descartar',
                icon: Icons.close,
                color: OrdoColors.textMuted,
                onTap: () => unawaited(_resolve(confirm: false)),
              ),
              const SizedBox(width: 4),
              _RoundAction(
                tooltip: 'Confirmar',
                icon: Icons.check,
                color: OrdoColors.mint,
                filled: done ?? false,
                onTap: () => unawaited(_resolve(confirm: true)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Round 44 px button of a row.
class _RoundAction extends StatelessWidget {
  const _RoundAction({
    required this.tooltip,
    required this.icon,
    required this.color,
    required this.onTap,
    this.filled = false,
  });

  final String tooltip;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;
  final bool filled;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: tooltip,
    onPressed: onTap,
    style: IconButton.styleFrom(
      fixedSize: const Size.square(44),
      backgroundColor: filled ? color : OrdoColors.glass,
      foregroundColor: filled ? OrdoColors.ink : color,
    ),
    icon: Icon(icon, size: 19),
  );
}
