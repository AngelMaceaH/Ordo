import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:ordo/app/privacy.dart';
import 'package:ordo/app/theme.dart';
import 'package:ordo/app/ui/glass.dart';
import 'package:ordo/app/ui/motion.dart';
import 'package:ordo/core/money/money.dart';
import 'package:ordo/features/auth/domain/session_status.dart';
import 'package:ordo/features/finance/presentation/add_transaction_sheet.dart';
import 'package:ordo/features/finance/presentation/transaction_tile.dart';
import 'package:ordo/features/insights/domain/money_notice.dart';
import 'package:ordo/features/insights/presentation/insight_providers.dart';
import 'package:ordo/features/planning/domain/planning.dart';
import 'package:ordo/features/planning/presentation/recurring_page.dart';
import 'package:ordo/features/reports/presentation/reports_page.dart';

/// What the movements say that is worth knowing now, each with what to do
/// about it. Nothing while all is well.
class NoticesCard extends ConsumerWidget {
  const NoticesCard({this.most = 3, super.key});

  /// Shown at once; hiding one brings the next.
  final int most;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notices = ref.watch(moneyNoticesProvider);
    if (notices.isEmpty) return const SizedBox.shrink();
    final hidden = ref.watch(hideAmountsProvider);
    return Padding(
      padding: const EdgeInsets.only(top: OrdoSpace.md),
      child: GlassCard(
        key: const Key('home.notices'),
        padding: const EdgeInsets.fromLTRB(20, 16, 8, 8),
        child: AnimatedSize(
          duration: motion(context, 250),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const CardHeader('Para tener en cuenta'),
              const SizedBox(height: 4),
              for (final n in notices.take(most))
                _NoticeRow(key: ValueKey(n.id), notice: n, hidden: hidden),
            ],
          ),
        ),
      ),
    );
  }
}

class _NoticeRow extends ConsumerWidget {
  const _NoticeRow({required this.notice, required this.hidden, super.key});

  final MoneyNotice notice;
  final bool hidden;

  void _hide(BuildContext context, WidgetRef ref) {
    final store = ref.read(hiddenNoticesProvider.notifier);
    unawaited(store.hide(notice.id));
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          content: const Text('Aviso oculto'),
          action: SnackBarAction(
            label: 'Deshacer',
            onPressed: () => unawaited(store.show(notice.id)),
          ),
        ),
      );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context).textTheme;
    final (icon, color) = noticeLook(notice);
    final (title, detail) = noticeText(notice, hidden: hidden);
    final (label, act) = _action(context, ref);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          IconTile(icon, color: color),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: theme.titleSmall),
                Text(detail, style: theme.bodySmall),
                TextButton(
                  key: Key('notice.act.${notice.id}'),
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    minimumSize: const Size(44, 44),
                  ),
                  onPressed: act,
                  child: Text(label),
                ),
              ],
            ),
          ),
          IconButton(
            key: Key('notice.hide.${notice.id}'),
            tooltip: 'Ocultar aviso',
            icon: const Icon(Icons.close, size: 18),
            onPressed: () => _hide(context, ref),
          ),
        ],
      ),
    );
  }

  (String, VoidCallback) _action(BuildContext context, WidgetRef ref) =>
      switch (notice) {
        ShortBeforePayday() => (
          'Ver pagos',
          () => context.go(AppRoutes.pending),
        ),
        PossibleDuplicate(:final extra) => (
          'Borrar el repetido',
          () => deleteTransactionWithUndo(context, ref, extra),
        ),
        OverIncomePace() => (
          'Ver reporte',
          () => openMonthReport(context, ref),
        ),
        BudgetRunningOut() => (
          'Ver presupuesto',
          () => context.go(AppRoutes.budget),
        ),
        UnusualSpend(:final movement) => (
          'Revisar',
          () => unawaited(showAddTransactionSheet(context, edit: movement)),
        ),
        UnlistedSubscription(:final last, :final day) => (
          'Agregar a pagos fijos',
          () => unawaited(
            showRecurringDialog(
              context,
              draft: RecurringPayment(
                id: '',
                name: transactionTitle(last),
                direction: last.direction,
                amount: last.amount,
                dayOfMonth: day,
                active: true,
                accountId: last.accountId,
                categoryId: last.categoryId,
              ),
            ),
          ),
        ),
      };
}

(IconData, Color) noticeLook(MoneyNotice n) => switch (n) {
  ShortBeforePayday() => (Icons.warning_amber_rounded, OrdoColors.expense),
  PossibleDuplicate() => (Icons.copy_all_outlined, OrdoColors.warning),
  OverIncomePace() => (Icons.trending_up, OrdoColors.warning),
  BudgetRunningOut() => (Icons.track_changes_outlined, OrdoColors.warning),
  UnusualSpend() => (Icons.priority_high, OrdoColors.peach),
  UnlistedSubscription() => (Icons.autorenew, OrdoColors.accent),
};

/// Headline and detail of [n].
(String, String) noticeText(MoneyNotice n, {required bool hidden}) {
  String money(Money m) => masked(
    m.format(locale: 'es_419'),
    hidden: hidden,
    symbol: m.currency.symbol,
  );
  String day(DateTime d) => DateFormat("d 'de' MMMM", 'es').format(d.toLocal());
  return switch (n) {
    ShortBeforePayday(:final due, :final missing, :final until) => (
      'Te faltan ${money(missing)} para tus pagos',
      'Tienes ${money(due)} por pagar antes de tu ingreso del ${day(until)}.',
    ),
    PossibleDuplicate(:final kept) => (
      '¿${transactionTitle(kept)} está dos veces?',
      'Hay dos movimientos de ${money(kept.amount)} el '
          '${day(kept.occurredAt)}.',
    ),
    OverIncomePace(:final projected, :final over) => (
      'A este ritmo gastas más de lo que te entró',
      'Terminarías el mes en ${money(projected)}, ${money(over)} por encima '
          'de tus ingresos.',
    ),
    BudgetRunningOut(
      :final category,
      :final usedPct,
      :final left,
      :final daysLeft,
    ) =>
      (
        '$category ya va por el $usedPct %',
        'Te quedan ${money(left)} para $daysLeft días.',
      ),
    UnusualSpend(:final movement, :final usual) => (
      '${transactionTitle(movement)}: ${money(movement.amount)}',
      'Allí sueles gastar ${money(usual)}. ¿Está bien el monto?',
    ),
    UnlistedSubscription(:final last, :final day) => (
      '${transactionTitle(last)} se repite cada mes',
      'Son ${money(last.amount)} cerca del día $day. Agrégalo y no se te '
          'pasa.',
    ),
  };
}
