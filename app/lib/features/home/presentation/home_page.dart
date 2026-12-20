import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:ordo/core/data/data_providers.dart';
import 'package:ordo/core/data/sync/sync_engine.dart';
import 'package:ordo/core/money/money.dart';
import 'package:ordo/features/auth/domain/session_status.dart';
import 'package:ordo/features/auth/presentation/session_providers.dart';
import 'package:ordo/features/finance/domain/entities/transaction.dart';
import 'package:ordo/features/finance/domain/month_summary.dart';
import 'package:ordo/features/finance/presentation/add_transaction_sheet.dart';
import 'package:ordo/features/finance/presentation/finance_providers.dart';
import 'package:ordo/features/gamification/domain/user_stats.dart';

const String _moneyLocale = 'es_419';

class HomePage extends ConsumerStatefulWidget {
  const HomePage({super.key});

  @override
  ConsumerState<HomePage> createState() => _HomePageState();
}

class _HomePageState extends ConsumerState<HomePage> {
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      onResume: () => ref.read(syncControllerProvider).syncNow(),
    );
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  void _celebrate(UserStats? previous, UserStats next) {
    if (previous == null || next.totalXp <= previous.totalXp) return;
    final gained = next.totalXp - previous.totalXp;
    final levelUp = next.progress.level > previous.progress.level;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          levelUp
              ? '¡Subiste a nivel ${next.progress.level}! +$gained XP'
              : '+$gained XP',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(
      userStatsProvider,
      (prev, next) => next.whenData((s) => _celebrate(prev?.value, s)),
    );

    final profile = ref.watch(profileProvider).value;
    final stats = ref.watch(userStatsProvider).value ?? UserStats.empty;
    final summary = ref.watch(monthSummaryProvider).value ?? const {};
    final recent = ref.watch(recentTransactionsProvider);
    final pending = ref.watch(pendingReviewProvider).value ?? const [];
    final currency = profile?.defaultCurrency ?? Currency.hnl;

    return Scaffold(
      appBar: AppBar(
        title: Text(profile == null ? 'Ordo' : 'Hola, ${profile.displayName}'),
        actions: [
          IconButton(
            tooltip: 'Mis cuentas',
            icon: const Icon(Icons.account_balance_outlined),
            onPressed: () => context.push(AppRoutes.accounts),
          ),
          IconButton(
            tooltip: 'Captura automática',
            icon: const Icon(Icons.forward_to_inbox_outlined),
            onPressed: () => context.push(AppRoutes.capture),
          ),
          const _SyncButton(),
          IconButton(
            tooltip: 'Cerrar sesión',
            icon: const Icon(Icons.logout),
            onPressed: () => ref.read(authRepositoryProvider).signOut(),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        key: const Key('home.add'),
        onPressed: () => showAddTransactionSheet(context),
        icon: const Icon(Icons.add),
        label: const Text('Registrar'),
      ),
      body: RefreshIndicator(
        onRefresh: () => ref.read(syncControllerProvider).syncNow(),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
          children: [
            _XpCard(stats: stats),
            const SizedBox(height: 12),
            _MonthCard(
              totals: summary[currency] ?? CurrencyTotals.zero(currency),
              others: {
                for (final e in summary.entries)
                  if (e.key != currency) e.key: e.value,
              },
            ),
            if (pending.isNotEmpty) ...[
              const SizedBox(height: 24),
              Text(
                'Por revisar (${pending.length})',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 4),
              const Text('Capturados de tus correos. Confírmalos y gana XP.'),
              const SizedBox(height: 8),
              for (final tx in pending) _PendingTile(tx: tx),
            ],
            const SizedBox(height: 24),
            Text('Movimientos', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            ...recent.when(
              data: (txs) => txs.isEmpty
                  ? [const _EmptyState()]
                  : [for (final tx in txs) _TransactionTile(tx: tx)],
              loading: () => [
                const Center(child: CircularProgressIndicator()),
              ],
              error: (_, _) => [
                const Text('No se pudieron cargar los movimientos.'),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _SyncButton extends ConsumerWidget {
  const _SyncButton();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final phase = ref.watch(syncPhaseProvider).value ?? SyncPhase.idle;
    final (icon, tooltip) = switch (phase) {
      SyncPhase.idle => (Icons.cloud_done_outlined, 'Sincronizado'),
      SyncPhase.syncing => (Icons.sync, 'Sincronizando…'),
      SyncPhase.failed => (
        Icons.cloud_off_outlined,
        'Sin conexión. Tus datos están guardados en este dispositivo.',
      ),
    };
    return IconButton(
      tooltip: tooltip,
      icon: Icon(icon),
      onPressed: () => ref.read(syncControllerProvider).syncNow(),
    );
  }
}

class _XpCard extends StatelessWidget {
  const _XpCard({required this.stats});

  final UserStats stats;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = stats.progress;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text('Nivel ${p.level}', style: theme.textTheme.headlineSmall),
                const Spacer(),
                if (stats.currentStreak > 0)
                  Text(
                    '🔥 ${stats.currentStreak} '
                    '${stats.currentStreak == 1 ? 'día' : 'días'}',
                    style: theme.textTheme.titleMedium,
                  ),
              ],
            ),
            const SizedBox(height: 12),
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: LinearProgressIndicator(value: p.fraction, minHeight: 10),
            ),
            const SizedBox(height: 8),
            Text(
              '${p.xpIntoLevel} / ${p.xpForLevel} XP para el nivel '
              '${p.level + 1}',
              style: theme.textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}

class _MonthCard extends StatelessWidget {
  const _MonthCard({required this.totals, required this.others});

  final CurrencyTotals totals;
  final Map<Currency, CurrencyTotals> others;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final month = DateFormat.MMMM('es').format(DateTime.now());
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Gastos de $month', style: theme.textTheme.bodyMedium),
            const SizedBox(height: 4),
            Text(
              totals.expense.format(locale: _moneyLocale),
              style: theme.textTheme.headlineMedium,
            ),
            const SizedBox(height: 4),
            Text(
              'Ingresos: ${totals.income.format(locale: _moneyLocale)}',
              style: theme.textTheme.bodySmall,
            ),
            for (final e in others.entries)
              Text(
                '${e.key.code}: gastos '
                '${e.value.expense.format(locale: _moneyLocale)}, ingresos '
                '${e.value.income.format(locale: _moneyLocale)}',
                style: theme.textTheme.bodySmall,
              ),
          ],
        ),
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState();

  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.symmetric(vertical: 32),
    child: Text(
      'Aún no hay movimientos.\nRegistra tu primer gasto y gana 10 XP.',
      textAlign: TextAlign.center,
    ),
  );
}

class _TransactionTile extends ConsumerWidget {
  const _TransactionTile({required this.tx});

  final Transaction tx;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final isExpense = tx.direction == TransactionDirection.expense;
    final amount = tx.amount.format(locale: _moneyLocale);
    return Dismissible(
      key: ValueKey(tx.id),
      direction: DismissDirection.endToStart,
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 16),
        color: theme.colorScheme.errorContainer,
        child: const Icon(Icons.delete_outline),
      ),
      onDismissed: (_) => _delete(context, ref),
      child: ListTile(
        contentPadding: EdgeInsets.zero,
        leading: CircleAvatar(
          child: Icon(isExpense ? Icons.shopping_bag_outlined : Icons.savings),
        ),
        title: Text(tx.merchant ?? (isExpense ? 'Gasto' : 'Ingreso')),
        subtitle: Text(DateFormat.MMMd('es').add_jm().format(tx.occurredAt)),
        trailing: Text(
          isExpense ? '-$amount' : '+$amount',
          style: theme.textTheme.titleMedium?.copyWith(
            color: isExpense ? null : Colors.green.shade600,
          ),
        ),
      ),
    );
  }

  void _delete(BuildContext context, WidgetRef ref) {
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
}

class _PendingTile extends ConsumerWidget {
  const _PendingTile({required this.tx});

  final Transaction tx;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final isExpense = tx.direction == TransactionDirection.expense;
    final repo = ref.read(transactionRepositoryProvider);
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    tx.merchant ?? (isExpense ? 'Gasto' : 'Ingreso'),
                    style: theme.textTheme.titleMedium,
                  ),
                ),
                Text(
                  '${isExpense ? '-' : '+'}'
                  '${tx.amount.format(locale: _moneyLocale)}',
                  style: theme.textTheme.titleMedium,
                ),
              ],
            ),
            Text(
              DateFormat.MMMd('es').add_jm().format(tx.occurredAt),
              style: theme.textTheme.bodySmall,
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: () => unawaited(repo.delete(tx.id)),
                  child: const Text('Descartar'),
                ),
                FilledButton.tonal(
                  onPressed: () => unawaited(repo.confirm(tx.id)),
                  child: const Text('Confirmar'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
