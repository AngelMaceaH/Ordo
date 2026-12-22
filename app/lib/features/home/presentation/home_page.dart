import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:ordo/app/appearance.dart';
import 'package:ordo/app/privacy.dart';
import 'package:ordo/app/shell.dart';
import 'package:ordo/app/theme.dart';
import 'package:ordo/app/ui/glass.dart';
import 'package:ordo/app/ui/motion.dart';
import 'package:ordo/app/ui/states.dart';
import 'package:ordo/core/data/data_providers.dart';
import 'package:ordo/core/money/money.dart';
import 'package:ordo/core/util/dates.dart';
import 'package:ordo/features/auth/domain/session_status.dart';
import 'package:ordo/features/auth/presentation/session_providers.dart';
import 'package:ordo/features/finance/domain/account_portfolio.dart';
import 'package:ordo/features/finance/domain/entities/transaction.dart';
import 'package:ordo/features/finance/domain/month_summary.dart';
import 'package:ordo/features/finance/presentation/add_transaction_sheet.dart';
import 'package:ordo/features/finance/presentation/daily_bars.dart';
import 'package:ordo/features/finance/presentation/finance_providers.dart';
import 'package:ordo/features/finance/presentation/month_switcher.dart';
import 'package:ordo/features/finance/presentation/transaction_tile.dart';
import 'package:ordo/features/gamification/domain/user_stats.dart';
import 'package:ordo/features/gamification/presentation/level_avatar.dart';
import 'package:ordo/features/home/presentation/card_room_card.dart';
import 'package:ordo/features/home/presentation/due_row.dart';
import 'package:ordo/features/home/presentation/overview_cards.dart';
import 'package:ordo/features/planning/presentation/month_close_text.dart';
import 'package:ordo/features/planning/presentation/planning_providers.dart';
import 'package:ordo/features/reports/presentation/reports_page.dart';

const String _locale = 'es_419';

/// Greeting for the time of day.
String greeting(DateTime now) => switch (now.hour) {
  < 5 => 'Buenas noches',
  < 12 => 'Buenos días',
  < 19 => 'Buenas tardes',
  _ => 'Buenas noches',
};

/// How the user is doing at a glance: net worth, the month, what needs them
/// and the latest movements. The detail lives in each section.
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
    final wide = MediaQuery.sizeOf(context).width >= wideLayout;
    final side = wide ? OrdoSpace.lg : 20.0;
    return Scaffold(
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: () => ref.read(syncControllerProvider).syncNow(),
          child: ListView(
            padding: EdgeInsets.fromLTRB(
              side,
              wide ? OrdoSpace.lg : OrdoSpace.sm,
              side,
              OrdoSpace.lg,
            ),
            children: [
              _Header(wide: wide),
              const SizedBox(height: OrdoSpace.md),
              LayoutBuilder(
                builder: (_, c) => c.maxWidth >= 820
                    ? _TwoColumns(big: c.maxWidth >= 1400)
                    : _OneColumn(pairs: c.maxWidth >= 560),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TwoColumns extends StatelessWidget {
  const _TwoColumns({required this.big});

  /// Room for the overview beside the lists; otherwise it goes below.
  final bool big;

  @override
  Widget build(BuildContext context) {
    final overview = FadeSlideIn.nth(4, child: const OverviewCards());
    final main = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          flex: big ? 2 : 3,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const _NetWorth(large: true),
              const SizedBox(height: OrdoSpace.lg),
              FadeSlideIn.nth(
                1,
                child: _MonthCard(bars: true, barHeight: big ? 200 : 120),
              ),
              const CardRoomCard(),
              if (big) ...[const SizedBox(height: OrdoSpace.sm), overview],
            ],
          ),
        ),
        const SizedBox(width: 56),
        Expanded(
          flex: big ? 1 : 2,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              FadeSlideIn.nth(2, child: _Pending(upcoming: big ? 4 : 2)),
              const SizedBox(height: OrdoSpace.lg),
              FadeSlideIn.nth(3, child: _Recent(count: big ? 10 : 4)),
            ],
          ),
        ),
      ],
    );
    return big
        ? main
        : Column(
            children: [
              main,
              const SizedBox(height: OrdoSpace.md),
              overview,
            ],
          );
  }
}

class _OneColumn extends StatelessWidget {
  const _OneColumn({required this.pairs});

  /// Room for the two lists side by side (tablets).
  final bool pairs;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _NetWorth(large: pairs),
      const SizedBox(height: OrdoSpace.md),
      FadeSlideIn.nth(1, child: _MonthCard(bars: pairs)),
      const CardRoomCard(),
      const SizedBox(height: OrdoSpace.md),
      if (pairs)
        const Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: _Pending()),
            SizedBox(width: OrdoSpace.lg),
            Expanded(child: _Recent()),
          ],
        )
      else ...[
        FadeSlideIn.nth(2, child: const _Pending()),
        const SizedBox(height: OrdoSpace.md),
        FadeSlideIn.nth(3, child: const _Recent()),
      ],
      // Phones keep the short version.
      if (pairs) ...[
        const SizedBox(height: OrdoSpace.md),
        const OverviewCards(),
      ],
    ],
  );
}

class _Header extends ConsumerWidget {
  const _Header({required this.wide});

  final bool wide;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context).textTheme;
    final now = ref.watch(clockProvider).value ?? DateTime.now();
    final name = (ref.watch(profileProvider).value?.displayName ?? '')
        .trim()
        .split(RegExp(r'\s+'))
        .first;
    final hello = greeting(now);
    final hidden = ref.watch(hideAmountsProvider);
    final eye = IconButton(
      key: const Key('home.hideAmounts'),
      tooltip: hidden ? 'Mostrar montos' : 'Ocultar montos',
      icon: Icon(
        hidden ? Icons.visibility_off_outlined : Icons.visibility_outlined,
      ),
      onPressed: () => ref.read(hideAmountsProvider.notifier).toggle(),
    );
    // Bigger screens have it in the side bar.
    final chat = IconButton(
      key: const Key('home.advisor'),
      tooltip: 'Chat',
      icon: const Icon(Icons.chat_bubble_outline),
      onPressed: () => context.go(AppRoutes.advisor),
    );
    if (wide) {
      return Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Semantics(
                  header: true,
                  child: Text(
                    name.isEmpty ? hello : '$hello, $name',
                    key: const Key('home.greeting'),
                    style: theme.headlineMedium,
                  ),
                ),
                Text(
                  toBeginningOfSentenceCase(
                    DateFormat("EEEE d 'de' MMMM", 'es').format(now),
                  ),
                  style: theme.bodySmall,
                ),
              ],
            ),
          ),
          eye,
          const SizedBox(width: 12),
          FilledButton.icon(
            key: const Key('home.add'),
            onPressed: () => unawaited(showAddTransactionSheet(context)),
            icon: const Icon(Icons.add, size: 18),
            label: const Text('Registrar'),
          ),
        ],
      );
    }
    return Row(
      children: [
        const LevelAvatar(size: 46),
        const SizedBox(width: 12),
        // Greeting above the name, so neither gets cut on narrow phones.
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                hello,
                key: const Key('home.greeting'),
                style: theme.bodySmall,
              ),
              if (name.isNotEmpty)
                Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.titleLarge,
                ),
            ],
          ),
        ),
        const SyncNotice(compact: true),
        chat,
        eye,
      ],
    );
  }
}

/// The lead figure: what the user has minus what they owe.
class _NetWorth extends ConsumerWidget {
  const _NetWorth({required this.large});

  final bool large;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final small = Theme.of(context).textTheme.bodySmall;
    final accounts = ref.watch(accountsProvider);
    if (accounts.hasError) {
      return StateView.error(
        title: 'No se pudieron cargar tus cuentas',
        onRetry: () => ref.invalidate(accountsProvider),
      );
    }
    final list = accounts.value;
    if (list == null) {
      return SkeletonPulse(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Skeleton(width: 110),
            const SizedBox(height: 12),
            Skeleton(width: 240, height: large ? 56 : 42),
            const SizedBox(height: 12),
            const Skeleton(width: 280),
          ],
        ),
      );
    }
    if (list.isEmpty) {
      return StateView.empty(
        icon: Icons.account_balance_outlined,
        title: 'Agrega tu primera cuenta',
        detail: 'Con ella Ordo calcula cuánto tienes y cuánto debes.',
        actionLabel: 'Ir a Cuentas',
        onAction: () => context.go(AppRoutes.accounts),
      );
    }
    final hidden = ref.watch(hideAmountsProvider);
    final currency =
        ref.watch(profileProvider).value?.defaultCurrency ?? Currency.hnl;
    final p = portfolio(list, ref.watch(accountBalancesProvider), currency);
    String money(int minor) => masked(
      minor < 0
          ? '-${Money(-minor, currency).format(locale: _locale)}'
          : Money(minor, currency).format(locale: _locale),
      hidden: hidden,
      symbol: currency.symbol,
    );
    final net = money(p.assets - p.debts);
    // Cents smaller, so the figure reads at a glance.
    final dot = hidden || net.length < 3 ? net.length : net.length - 3;
    final big = sora(
      large ? 56 : 42,
      FontWeight.w600,
      height: 1.2,
      ls: large ? -2 : -1.4,
    );
    Widget figure(String label, int minor) => Text.rich(
      TextSpan(
        text: '$label  ',
        style: small,
        children: [
          TextSpan(text: money(minor), style: sora(13, FontWeight.w600)),
        ],
      ),
    );
    return Column(
      key: const Key('home.netWorth'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Patrimonio neto', style: small),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text.rich(
            TextSpan(
              text: net.substring(0, dot),
              style: big,
              children: [
                TextSpan(
                  text: net.substring(dot),
                  style: big.copyWith(
                    fontSize: large ? 30 : 23,
                    letterSpacing: -0.4,
                    color: OrdoColors.textMuted,
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 20,
          runSpacing: 4,
          children: [
            figure('Disponible', p.liquid),
            if (large) figure('Tienes', p.assets),
            figure('Debes', p.debts),
          ],
        ),
      ],
    );
  }
}

/// Spending against income of the shown month.
class _MonthCard extends ConsumerWidget {
  const _MonthCard({required this.bars, this.barHeight = 120});

  final double barHeight;

  /// Spending per day instead of a single bar.
  final bool bars;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final summary = ref.watch(monthSummaryProvider);
    if (summary.hasError) {
      return GlassCard(
        child: StateView.error(
          title: 'No se pudo cargar el mes',
          onRetry: () => ref.invalidate(allMovementsProvider),
        ),
      );
    }
    final byCurrency = summary.value;
    if (byCurrency == null) {
      return const GlassCard(child: SkeletonList(rows: 2));
    }
    final small = Theme.of(context).textTheme.bodySmall;
    final hidden = ref.watch(hideAmountsProvider);
    final currency =
        ref.watch(profileProvider).value?.defaultCurrency ?? Currency.hnl;
    final totals = byCurrency[currency] ?? CurrencyTotals.zero(currency);
    String money(Money m) => masked(
      m.format(locale: _locale),
      hidden: hidden,
      symbol: m.currency.symbol,
    );
    final spent = totals.expense.minorUnits;
    final earned = totals.income.minorUnits;
    final net = totals.net;
    final insights = ref.watch(monthInsightsProvider);
    Widget figure(String label, Money m, {Color? color}) => Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: small),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              money(m),
              style: sora(
                bars ? 24 : 19,
                FontWeight.w600,
                ls: -0.4,
              ).copyWith(color: color),
            ),
          ),
        ],
      ),
    );
    return GlassCard(
      key: const Key('home.month'),
      padding: EdgeInsets.all(bars ? OrdoSpace.md : 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const MonthSwitcher(),
          const SizedBox(height: 10),
          Row(
            children: [
              figure('Gastaste', totals.expense),
              const SizedBox(width: 12),
              figure('Ingresó', totals.income, color: OrdoColors.income),
            ],
          ),
          const SizedBox(height: 16),
          if (bars && insights != null)
            DailyBars(
              insights: insights,
              from: ref
                  .watch(moneyMonthsProvider)
                  .named(ref.watch(shownMonthProvider))
                  .from,
              hidden: hidden,
              height: barHeight,
            )
          else
            _SpentBar(spent: spent, earned: earned),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Text(
                  spent == 0 && earned == 0
                      ? 'Aún no hay movimientos este mes'
                      : net.minorUnits < 0
                      ? 'Llevas ${money(-net)} más gastado que ingresado'
                      : 'Te quedan ${money(net)} de lo que ingresó',
                  style: small,
                ),
              ),
              TextButton(
                key: const Key('home.analysis'),
                onPressed: () => openMonthReport(context, ref),
                child: const Text('Ver reporte'),
              ),
            ],
          ),
          for (final e in byCurrency.entries)
            if (e.key != currency)
              Text(
                'En ${e.key.code}: gastaste ${money(e.value.expense)}, '
                'ingresó ${money(e.value.income)}',
                style: small,
              ),
        ],
      ),
    );
  }
}

/// Spending as a bar; a mark shows where the income is.
class _SpentBar extends StatelessWidget {
  const _SpentBar({required this.spent, required this.earned});

  final int spent;
  final int earned;

  @override
  Widget build(BuildContext context) {
    final top = spent > earned ? spent : earned;
    final share = top == 0 ? 0.0 : spent / top;
    final mark = top == 0 ? null : earned / top;
    return ExcludeSemantics(
      child: SizedBox(
        height: 16,
        child: LayoutBuilder(
          builder: (_, c) => Stack(
            alignment: Alignment.centerLeft,
            children: [
              Container(
                height: 8,
                decoration: BoxDecoration(
                  color: OrdoColors.glass,
                  borderRadius: BorderRadius.circular(OrdoRadius.full),
                ),
              ),
              Container(
                height: 8,
                width: c.maxWidth * share,
                decoration: BoxDecoration(
                  color: OrdoColors.accent,
                  borderRadius: BorderRadius.circular(OrdoRadius.full),
                ),
              ),
              if (mark != null && earned > 0)
                Positioned(
                  left: (c.maxWidth * mark - 5).clamp(0, c.maxWidth - 7),
                  child: Container(
                    width: 7,
                    height: 16,
                    decoration: BoxDecoration(
                      color: OrdoColors.income,
                      borderRadius: BorderRadius.circular(4),
                      border: Border.all(color: OrdoColors.card, width: 2),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.title, {this.route});

  final String title;
  final String? route;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(minHeight: 44),
    child: CardHeader(
      title,
      trailing: route == null
          ? null
          : TextButton(
              key: Key('home.all.$title'),
              onPressed: () => context.go(route!),
              child: const Text('Ver todos'),
            ),
    ),
  );
}

/// Movements to review and the next payments, the most urgent first.
class _Pending extends ConsumerWidget {
  const _Pending({this.upcoming = 2});

  /// Payments shown when none is urgent.
  final int upcoming;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hidden = ref.watch(hideAmountsProvider);
    final count = ref.watch(pendingReviewProvider).value?.length ?? 0;
    final due = ref.watch(dueSoonProvider);
    final now = DateTime.now();
    final months = ref.watch(moneyMonthsProvider);
    final current = months.current;
    final closed = ref
        .watch(monthClosesProvider)
        .where((c) => c.period == months.previous(current))
        .firstOrNull;
    final urgent = due.where((d) => d.daysLeft(now) <= dueWarningDays).length;
    final rows = [
      if (count > 0)
        ListRow(
          key: const Key('home.review'),
          leading: Container(
            width: 38,
            height: 38,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: OrdoColors.accent,
              shape: BoxShape.circle,
            ),
            child: Text(
              count > 99 ? '99+' : '$count',
              style: sora(
                count > 99 ? 11 : 14,
                FontWeight.w700,
              ).copyWith(color: OrdoColors.onAccent),
            ),
          ),
          title: count == 1
              ? 'Movimiento por revisar'
              : 'Movimientos por revisar',
          subtitle: 'De tus bancos',
          trailing: Icon(Icons.chevron_right, color: OrdoColors.textMuted),
          onTap: () => context.go(AppRoutes.pending),
        ),
      // During the first week of a month, the close of the last one.
      if (closed != null && daysBetween(current.from, months.today) < 7)
        ListRow(
          key: const Key('home.monthClose'),
          title: 'Cierre de ${closeMonthName(closed.period.month)}',
          subtitle: closed.stars == null
              ? 'Mira cómo te fue'
              : '${closed.stars} de 5 estrellas',
          trailing: Icon(Icons.chevron_right, color: OrdoColors.textMuted),
          onTap: () {
            ref.read(shownCloseProvider.notifier).show(closed.period.month);
            context.go(AppRoutes.monthClose);
          },
        ),
      // Everything urgent, or else the next ones.
      for (final d in due.take(urgent > upcoming ? urgent : upcoming))
        DueRow(item: d, hidden: hidden),
    ];
    return Column(
      key: const Key('home.pending'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _SectionTitle(
          'Pendientes',
          route: rows.isEmpty ? null : AppRoutes.pending,
        ),
        if (rows.isEmpty)
          Text(
            'Todo al día',
            style: Theme.of(context).textTheme.bodySmall,
          )
        else
          RowGroup(children: rows),
      ],
    );
  }
}

/// The latest movements.
class _Recent extends ConsumerWidget {
  const _Recent({this.count = 4});

  final int count;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hidden = ref.watch(hideAmountsProvider);
    final now = DateTime.now();
    return Column(
      key: const Key('home.recent'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _SectionTitle('Recientes', route: AppRoutes.movements),
        ref
            .watch(recentMovementsProvider)
            .when(
              loading: SkeletonList.new,
              error: (_, _) => StateView.error(
                title: 'No se pudieron cargar',
                onRetry: () => ref.invalidate(recentMovementsProvider),
              ),
              data: (all) {
                // Newest first already.
                final txs = all
                    .where(
                      (t) =>
                          t.status == TransactionStatus.confirmed &&
                          !t.occurredAt.isAfter(now),
                    )
                    .take(count);
                return txs.isEmpty
                    ? StateView.empty(
                        icon: Icons.receipt_long_outlined,
                        title: 'Aún no hay movimientos',
                        detail: 'Registra el primero y gana XP.',
                        actionLabel: 'Registrar',
                        onAction: () =>
                            unawaited(showAddTransactionSheet(context)),
                      )
                    : RowGroup(
                        children: [
                          for (final t in txs)
                            TransactionTile(
                              key: ValueKey(t.id),
                              tx: t,
                              hidden: hidden,
                              relativeDate: true,
                            ),
                        ],
                      );
              },
            ),
      ],
    );
  }
}
