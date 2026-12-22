import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:ordo/app/appearance.dart';
import 'package:ordo/app/shell.dart';
import 'package:ordo/app/theme.dart';
import 'package:ordo/app/ui/glass.dart';
import 'package:ordo/app/ui/motion.dart';
import 'package:ordo/app/ui/ordo_logo.dart';
import 'package:ordo/app/ui/progress_ring.dart';
import 'package:ordo/core/data/data_providers.dart';
import 'package:ordo/core/money/money.dart';
import 'package:ordo/features/auth/domain/session_status.dart';
import 'package:ordo/features/auth/presentation/session_providers.dart';
import 'package:ordo/features/finance/domain/entities/account.dart';
import 'package:ordo/features/finance/domain/entities/transaction.dart';
import 'package:ordo/features/finance/domain/month_summary.dart';
import 'package:ordo/features/finance/presentation/add_transaction_sheet.dart';
import 'package:ordo/features/finance/presentation/finance_providers.dart';
import 'package:ordo/features/finance/presentation/transaction_tile.dart';
import 'package:ordo/features/gamification/domain/user_stats.dart';
import 'package:ordo/features/home/presentation/insight_cards.dart';
import 'package:ordo/features/home/presentation/mobile_home.dart';
import 'package:ordo/features/planning/domain/planning.dart';
import 'package:ordo/features/planning/domain/planning_logic.dart';
import 'package:ordo/features/planning/presentation/home_planning_cards.dart';
import 'package:ordo/features/planning/presentation/planning_providers.dart';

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
        content: Row(
          children: [
            Icon(Icons.auto_awesome, color: OrdoColors.mint, size: 20),
            const SizedBox(width: 12),
            Text(
              levelUp
                  ? '¡Subiste a nivel ${next.progress.level}! +$gained XP'
                  : '+$gained XP',
            ),
          ],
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
    final today = ref.watch(todayTransactionsProvider);
    final shownMonth = ref.watch(shownMonthProvider);
    final pending = ref.watch(pendingReviewProvider).value ?? const [];
    final currency = profile?.defaultCurrency ?? Currency.hnl;
    final width = MediaQuery.sizeOf(context).width;
    final wide = width >= wideLayout;

    final level = _LevelCard(stats: stats);
    final month = _MonthCard(
      month: shownMonth,
      totals: summary[currency] ?? CurrencyTotals.zero(currency),
      others: {
        for (final e in summary.entries)
          if (e.key != currency) e.key: e.value,
      },
    );
    final review = pending.isEmpty ? null : _PendingCard(items: pending);
    final movements = _TodayCard(today: today);
    final insights = ref.watch(monthInsightsProvider);
    final due = ref.watch(dueSoonProvider);
    final now = DateTime.now();
    final cardAlerts = [
      for (final d in due)
        if (d.kind == DueKind.card && d.daysLeft(now) <= cardWarningDays)
          CardDueAlert(item: d),
    ];
    final lastMonth = ref.watch(lastMonthMovementsProvider).value ?? const [];
    final close = now.day <= 7 && lastMonth.isNotEmpty
        ? MonthCloseBanner(month: DateTime(now.year, now.month - 1))
        : null;
    final alerts = cardAlerts.isEmpty && close == null
        ? null
        : Column(
            children: [
              for (final (i, w) in [...cardAlerts, ?close].indexed) ...[
                if (i > 0) const SizedBox(height: 12),
                w,
              ],
            ],
          );
    final kpis = insights == null
        ? null
        : KpiStrip(insights: insights, month: shownMonth);
    final daily = insights == null
        ? null
        : DailySpendCard(insights: insights, month: shownMonth);
    final merchants = insights == null
        ? null
        : SpendRankCard(
            key: const Key('home.merchants'),
            title: 'Dónde más gastas',
            icon: Icons.storefront_outlined,
            buckets: insights.topMerchants,
            empty: 'Sin gastos este mes.',
          );
    final byAccount = insights == null
        ? null
        : SpendRankCard(
            key: const Key('home.byAccount'),
            title: 'Gasto por cuenta',
            icon: Icons.credit_card,
            buckets: insights.byAccount,
            empty: 'Sin gastos este mes.',
          );
    final upcoming = due.isEmpty ? null : DueSoonCard(items: due);

    // Interleaves cards with gaps and a staggered entrance.
    var order = 1;
    List<Widget> stack(List<Widget?> items) => [
      for (final w in items.nonNulls) ...[
        if (order > 1) const SizedBox(height: 16),
        FadeSlideIn.nth(order++, child: w),
      ],
    ];
    List<Widget> column(List<Widget?> items) {
      final out = <Widget>[];
      for (final w in items.nonNulls) {
        if (out.isNotEmpty) out.add(const SizedBox(height: 16));
        out.add(FadeSlideIn.nth(order++, child: w));
      }
      return out;
    }

    Widget pair(Widget? a, Widget? b) {
      if (a == null || b == null) return a ?? b ?? const SizedBox.shrink();
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: a),
          const SizedBox(width: 16),
          Expanded(child: b),
        ],
      );
    }

    final List<Widget> cards;
    if (width >= 1180) {
      cards = [
        ...stack([alerts, kpis]),
        const SizedBox(height: 16),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              flex: 3,
              child: Column(
                children: column([month, review, daily, movements]),
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              flex: 2,
              child: Column(
                children: column([level, upcoming, merchants, byAccount]),
              ),
            ),
          ],
        ),
      ];
    } else if (width >= 640) {
      cards = stack([
        alerts,
        if (wide)
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: month),
                const SizedBox(width: 16),
                Expanded(child: level),
              ],
            ),
          ),
        kpis,
        if (!wide) level,
        review,
        upcoming,
        daily,
        pair(merchants, byAccount),
        movements,
      ]);
    } else {
      cards = stack([
        alerts,
        review,
        kpis,
        upcoming,
        daily,
        movements,
        merchants,
        byAccount,
        level,
      ]);
    }

    return Scaffold(
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: () => ref.read(syncControllerProvider).syncNow(),
          child: ListView(
            padding: EdgeInsets.fromLTRB(
              wide ? 28 : 16,
              wide ? 28 : 12,
              wide ? 28 : 16,
              wide ? 32 : 170,
            ),
            children: [
              FadeSlideIn(
                child: wide
                    ? _Header(
                        name: profile?.displayName ?? '',
                        pending: pending.length,
                        stats: stats,
                        wide: wide,
                      )
                    // Phones: banking-style top (net worth, quick actions,
                    // month), which replaces the month card.
                    : MobileHomeTop(name: profile?.displayName ?? ''),
              ),
              const SizedBox(height: 24),
              ...cards,
            ],
          ),
        ),
      ),
    );
  }
}

/// Greeting for the time of day.
String greeting(DateTime now) => switch (now.hour) {
  < 5 => 'Buenas noches',
  < 12 => 'Buenos días',
  < 19 => 'Buenas tardes',
  _ => 'Buenas noches',
};

class _Header extends ConsumerWidget {
  const _Header({
    required this.name,
    required this.pending,
    required this.stats,
    required this.wide,
  });

  final String name;
  final int pending;
  final UserStats stats;
  final bool wide;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final mode = ref.watch(appearanceProvider);
    final now = DateTime.now();
    final date = toBeginningOfSentenceCase(
      DateFormat("EEEE d 'de' MMMM", 'es').format(now),
    );
    final detail = pending == 0
        ? 'Todo al día'
        : '$pending ${pending == 1 ? 'movimiento' : 'movimientos'} por revisar';
    final pills = Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        GlassPill(
          icon: Icons.local_fire_department,
          color: stats.currentStreak > 0 ? OrdoColors.warning : null,
          child: Text(
            '${stats.currentStreak} '
            '${stats.currentStreak == 1 ? 'día' : 'días'}',
          ),
        ),
        GlassPill(
          icon: Icons.bolt,
          color: OrdoColors.mint,
          child: Text('${stats.totalXp} XP'),
        ),
        if (wide) ...[
          FilledButton.icon(
            key: const Key('home.add'),
            onPressed: () => showAddTransactionSheet(context),
            icon: const Icon(Icons.add, size: 18),
            label: const Text('Registrar'),
          ),
          OutlinedButton.icon(
            onPressed: () => context.go(AppRoutes.budget),
            icon: const Icon(Icons.pie_chart_outline, size: 18),
            label: const Text('Ver presupuesto'),
          ),
        ],
      ],
    );
    final title = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          name.isEmpty ? greeting(now) : '${greeting(now)}, $name',
          style: wide
              ? theme.textTheme.displaySmall
              : theme.textTheme.headlineLarge,
        ),
        const SizedBox(height: 6),
        Text(
          '$date · $detail',
          style: theme.textTheme.bodyMedium?.copyWith(
            color: OrdoColors.textMuted,
          ),
        ),
      ],
    );
    if (!wide) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const OrdoMark(size: 34),
              const Spacer(),
              const SyncStatusChip(),
              IconButton(
                tooltip: 'Apariencia: ${mode.label}',
                icon: Icon(mode.icon, size: 20),
                onPressed: () =>
                    ref.read(appearanceProvider.notifier).set(mode.next),
              ),
              IconButton(
                tooltip: 'Cerrar sesión',
                icon: const Icon(Icons.logout, size: 20),
                onPressed: () => ref.read(authRepositoryProvider).signOut(),
              ),
            ],
          ),
          const SizedBox(height: 18),
          title,
          const SizedBox(height: 14),
          pills,
        ],
      );
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Expanded(child: title),
        pills,
      ],
    );
  }
}

class _LevelCard extends StatelessWidget {
  const _LevelCard({required this.stats});

  final UserStats stats;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = stats.progress;
    final best = stats.longestStreak;
    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const CardHeader('Tu progreso', icon: Icons.auto_awesome),
          const SizedBox(height: 20),
          Center(
            child: ProgressRing(
              value: p.fraction,
              size: 168,
              stroke: 18,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'NIVEL',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: OrdoColors.textMuted,
                      letterSpacing: 2,
                    ),
                  ),
                  Text(
                    '${p.level}',
                    style: sora(48, FontWeight.w700, height: 1),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 20),
          Center(
            child: Text(
              '${p.xpIntoLevel} / ${p.xpForLevel} XP',
              style: theme.textTheme.titleMedium,
            ),
          ),
          Center(
            child: Text(
              'para llegar al nivel ${p.level + 1}',
              style: theme.textTheme.bodySmall,
            ),
          ),
          const SizedBox(height: 20),
          Row(
            children: [
              Expanded(
                child: _Stat(
                  label: 'Racha',
                  value: '${stats.currentStreak}',
                  icon: Icons.local_fire_department,
                  color: OrdoColors.warning,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _Stat(
                  label: 'Mejor racha',
                  value: '$best',
                  icon: Icons.emoji_events_outlined,
                  color: OrdoColors.indigoLight,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
  });

  final String label;
  final String value;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: OrdoColors.glass,
      borderRadius: BorderRadius.circular(18),
      border: Border.all(color: OrdoColors.glassBorder),
    ),
    child: Row(
      children: [
        Icon(icon, color: color, size: 20),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(value, style: sora(20, FontWeight.w700)),
              Text(label, style: Theme.of(context).textTheme.bodySmall),
            ],
          ),
        ),
      ],
    ),
  );
}

class _MonthCard extends StatelessWidget {
  const _MonthCard({
    required this.month,
    required this.totals,
    required this.others,
  });

  final DateTime month;
  final CurrencyTotals totals;
  final Map<Currency, CurrencyTotals> others;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final now = DateTime.now();
    final name = DateFormat.MMMM('es').format(month);
    final label = month.year == now.year ? name : '$name ${month.year}';
    final spent = totals.expense.minorUnits;
    final earned = totals.income.minorUnits;
    final total = spent + earned;
    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CardHeader(
            'Gastos de $label',
            icon: Icons.insights,
            trailing: const _MonthPicker(),
          ),
          const SizedBox(height: 22),
          _BigAmount(totals.expense),
          const SizedBox(height: 22),
          ClipRRect(
            borderRadius: BorderRadius.circular(99),
            child: SizedBox(
              height: 10,
              child: TweenAnimationBuilder<double>(
                tween: Tween(end: total == 0 ? 0.5 : spent / total),
                duration: const Duration(milliseconds: 1200),
                curve: Curves.easeOutCubic,
                builder: (_, f, _) => Row(
                  children: [
                    Expanded(
                      flex: (f * 1000).round().clamp(1, 999),
                      child: Container(color: OrdoColors.expense),
                    ),
                    const SizedBox(width: 3),
                    Expanded(
                      flex: ((1 - f) * 1000).round().clamp(1, 999),
                      child: Container(color: OrdoColors.income),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 18,
            runSpacing: 6,
            children: [
              _Legend(
                color: OrdoColors.expense,
                text: 'Gastos ${totals.expense.format(locale: _moneyLocale)}',
              ),
              _Legend(
                color: OrdoColors.income,
                text: 'Ingresos ${totals.income.format(locale: _moneyLocale)}',
              ),
            ],
          ),
          for (final e in others.entries) ...[
            const SizedBox(height: 8),
            Text(
              '${e.key.code}: gastos '
              '${e.value.expense.format(locale: _moneyLocale)} · ingresos '
              '${e.value.income.format(locale: _moneyLocale)}',
              style: theme.textTheme.bodySmall,
            ),
          ],
        ],
      ),
    );
  }
}

class _Legend extends StatelessWidget {
  const _Legend({required this.color, required this.text});

  final Color color;
  final String text;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: 8,
        height: 8,
        decoration: BoxDecoration(color: color, shape: BoxShape.circle),
      ),
      const SizedBox(width: 8),
      Text(text, style: Theme.of(context).textTheme.bodySmall),
    ],
  );
}

class _PendingCard extends StatelessWidget {
  const _PendingCard({required this.items});

  final List<Transaction> items;

  @override
  Widget build(BuildContext context) => GlassCard(
    tint: OrdoColors.mint,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        CardHeader(
          'Por revisar',
          icon: Icons.mark_email_unread_outlined,
          trailing: GlassPill(
            color: OrdoColors.mint,
            child: Text('${items.length}'),
          ),
        ),
        const SizedBox(height: 4),
        Text(
          'Capturados de tus bancos. Confírmalos para tener tus cuentas '
          'al día.',
          style: Theme.of(context).textTheme.bodySmall,
        ),
        const SizedBox(height: 12),
        AnimatedSize(
          duration: const Duration(milliseconds: 300),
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
      ],
    ),
  );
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
                child: TransactionText(
                  tx: tx,
                  accountName: transactionAccounts(tx, names),
                  categoryName: category,
                ),
              ),
              TransactionAmount(tx: tx),
              const SizedBox(width: 8),
              _RoundAction(
                tooltip: 'Descartar',
                icon: Icons.close,
                color: OrdoColors.textMuted,
                onTap: () => unawaited(_resolve(confirm: false)),
              ),
              const SizedBox(width: 6),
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
  Widget build(BuildContext context) => Tooltip(
    message: tooltip,
    child: InkResponse(
      onTap: onTap,
      radius: 24,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 250),
        width: 36,
        height: 36,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: filled ? color : Colors.transparent,
          border: Border.all(color: color.withValues(alpha: 0.7), width: 1.5),
        ),
        child: Icon(icon, size: 18, color: filled ? OrdoColors.ink : color),
      ),
    ),
  );
}

/// Today's movements, with a way to every movement.
class _TodayCard extends StatelessWidget {
  const _TodayCard({required this.today});

  final AsyncValue<List<Transaction>> today;

  @override
  Widget build(BuildContext context) => GlassCard(
    padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        CardHeader(
          'Movimientos de hoy',
          icon: Icons.receipt_long_outlined,
          trailing: TextButton.icon(
            key: const Key('home.allMovements'),
            onPressed: () => context.go(AppRoutes.movements),
            iconAlignment: IconAlignment.end,
            icon: const Icon(Icons.arrow_forward, size: 16),
            label: const Text('Ver todos'),
          ),
        ),
        const SizedBox(height: 8),
        ...today.when(
          data: (txs) =>
              txs.isEmpty ? [const _EmptyState()] : [_MovementsList(txs: txs)],
          loading: () => [
            const Padding(
              padding: EdgeInsets.all(24),
              child: Center(child: CircularProgressIndicator()),
            ),
          ],
          error: (_, _) => [
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text('No se pudieron cargar los movimientos.'),
            ),
          ],
        ),
      ],
    ),
  );
}

/// Movements in a box of fixed height that scrolls on its own,
/// so a long month doesn't stretch the card down the page.
class _MovementsList extends StatefulWidget {
  const _MovementsList({required this.txs});

  final List<Transaction> txs;

  /// About nine rows; the half row at the bottom hints there is more.
  static const maxHeight = 520.0;

  @override
  State<_MovementsList> createState() => _MovementsListState();
}

class _MovementsListState extends State<_MovementsList> {
  final _controller = ScrollController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(maxHeight: _MovementsList.maxHeight),
    child: Scrollbar(
      controller: _controller,
      thumbVisibility: true,
      // Not lazy on purpose: a month holds a few dozen rows, and a lazy list
      // would replay each row's entry animation every time it scrolls back in.
      child: SingleChildScrollView(
        controller: _controller,
        padding: const EdgeInsets.only(right: 12),
        child: Column(
          children: [
            for (final (i, tx) in widget.txs.indexed)
              FadeSlideIn.nth(
                i,
                key: ValueKey(tx.id),
                child: TransactionTile(tx: tx, dateFormat: 'HH:mm'),
              ),
          ],
        ),
      ),
    ),
  );
}

/// Year and month pickers that only offer months with data.
class _MonthPicker extends ConsumerWidget {
  const _MonthPicker();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final months = ref.watch(activeMonthsProvider).value ?? const <DateTime>[];
    if (months.isEmpty) return const SizedBox.shrink();
    final shown = ref.watch(shownMonthProvider);
    final notifier = ref.read(selectedMonthProvider.notifier);
    final years = {for (final m in months) m.year}.toList();
    final inYear = [
      for (final m in months)
        if (m.year == shown.year) m,
    ];
    String monthName(DateTime m) {
      final n = DateFormat.MMMM('es').format(m);
      return n[0].toUpperCase() + n.substring(1);
    }

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _PickerPill<int>(
          key: const Key('home.year'),
          label: '${shown.year}',
          options: [for (final y in years) (y, '$y')],
          selected: shown.year,
          // Jump to the latest month with data in that year.
          onSelected: (y) =>
              notifier.select(months.firstWhere((m) => m.year == y)),
        ),
        const SizedBox(width: 6),
        _PickerPill<DateTime>(
          key: const Key('home.month'),
          label: monthName(shown),
          options: [for (final m in inYear) (m, monthName(m))],
          selected: shown,
          onSelected: notifier.select,
        ),
      ],
    );
  }
}

class _PickerPill<T> extends StatelessWidget {
  const _PickerPill({
    required this.label,
    required this.options,
    required this.selected,
    required this.onSelected,
    super.key,
  });

  final String label;
  final List<(T, String)> options;
  final T selected;
  final ValueChanged<T> onSelected;

  @override
  Widget build(BuildContext context) {
    final single = options.length < 2;
    final pill = Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: OrdoColors.glass,
        borderRadius: BorderRadius.circular(99),
        border: Border.all(color: OrdoColors.glassBorder),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(label, style: sora(13, FontWeight.w600)),
          if (!single) ...[
            const SizedBox(width: 4),
            Icon(
              Icons.expand_more,
              size: 16,
              color: OrdoColors.textMuted,
            ),
          ],
        ],
      ),
    );
    if (single) return pill;
    return PopupMenuButton<T>(
      tooltip: '',
      initialValue: selected,
      onSelected: onSelected,
      color: OrdoColors.sheet,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      itemBuilder: (_) => [
        for (final (value, text) in options)
          PopupMenuItem(value: value, child: Text(text)),
      ],
      child: pill,
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState();

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 32),
    child: Center(
      child: Column(
        children: [
          const ProgressRing(value: 0.05, size: 64, stroke: 8),
          const SizedBox(height: 16),
          Text(
            'Hoy no has registrado movimientos.\n'
            'Registra uno y gana XP.',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: OrdoColors.textMuted,
            ),
          ),
        ],
      ),
    ),
  );
}

/// Headline amount: the symbol small and muted, the figure large with
/// even-width digits; counts up when it changes.
class _BigAmount extends StatelessWidget {
  const _BigAmount(this.amount);

  final Money amount;

  @override
  Widget build(BuildContext context) {
    final c = amount.currency;
    return TweenAnimationBuilder<double>(
      key: const Key('home.monthTotal'),
      tween: Tween(end: amount.minorUnits.toDouble()),
      duration: const Duration(milliseconds: 900),
      curve: Curves.easeOutCubic,
      builder: (context, v, _) {
        final text = Money(v.round(), c).format(locale: _moneyLocale);
        final i = text.indexOf(c.symbol);
        final figure = i < 0
            ? text
            : (text.substring(0, i) + text.substring(i + c.symbol.length))
                  .trim();
        const digits = [FontFeature.tabularFigures()];
        return FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: '${c.symbol} ',
                  style: sora(26, FontWeight.w500).copyWith(
                    color: OrdoColors.textMuted,
                    fontFeatures: digits,
                  ),
                ),
                TextSpan(
                  text: figure,
                  style: sora(
                    54,
                    FontWeight.w700,
                    height: 1.05,
                    ls: -1.8,
                  ).copyWith(fontFeatures: digits),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
