import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:ordo/app/appearance.dart';
import 'package:ordo/app/privacy.dart';
import 'package:ordo/app/shell.dart';
import 'package:ordo/app/theme.dart';
import 'package:ordo/app/ui/glass.dart';
import 'package:ordo/core/money/money.dart';
import 'package:ordo/features/auth/presentation/session_providers.dart';
import 'package:ordo/features/finance/domain/account_portfolio.dart';
import 'package:ordo/features/finance/domain/entities/account.dart';
import 'package:ordo/features/finance/domain/entities/transaction.dart';
import 'package:ordo/features/finance/domain/month_summary.dart';
import 'package:ordo/features/finance/presentation/add_transaction_sheet.dart';
import 'package:ordo/features/finance/presentation/finance_providers.dart';
import 'package:ordo/features/home/presentation/home_page.dart';

const String _locale = 'es_419';

/// Top of the home page on phones, in the style of a banking app: greeting
/// with the privacy eye, net worth card, quick actions and the month.
class MobileHomeTop extends ConsumerWidget {
  const MobileHomeTop({required this.name, super.key});

  final String name;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _Greeting(name: name),
      const SizedBox(height: 18),
      const _NetWorthCard(),
      const SizedBox(height: 16),
      const _QuickActions(),
      const SizedBox(height: 22),
      const _MonthSection(),
    ],
  );
}

class _Greeting extends ConsumerWidget {
  const _Greeting({required this.name});

  final String name;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hidden = ref.watch(hideAmountsProvider);
    final mode = ref.watch(appearanceProvider);
    final first = name.split(' ').first;
    final hello = greeting(ref.watch(clockProvider).value ?? DateTime.now());
    return Row(
      children: [
        // Greeting above the name, so neither gets cut on narrow phones.
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                first.isEmpty ? hello : '$hello,',
                key: const Key('home.greeting'),
                style: Theme.of(
                  context,
                ).textTheme.bodyMedium?.copyWith(color: OrdoColors.textMuted),
              ),
              if (first.isNotEmpty)
                Text(
                  first,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
            ],
          ),
        ),
        IconButton(
          key: const Key('home.hideAmounts'),
          tooltip: hidden ? 'Mostrar montos' : 'Ocultar montos',
          icon: Icon(
            hidden ? Icons.visibility_off_outlined : Icons.visibility_outlined,
          ),
          onPressed: () => ref.read(hideAmountsProvider.notifier).toggle(),
        ),
        IconButton(
          tooltip: 'Apariencia: ${mode.label}',
          icon: Icon(mode.icon),
          onPressed: () => ref.read(appearanceProvider.notifier).set(mode.next),
        ),
        const SyncStatusChip(compact: true),
      ],
    );
  }
}

class _NetWorthCard extends ConsumerWidget {
  const _NetWorthCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hidden = ref.watch(hideAmountsProvider);
    final currency =
        ref.watch(profileProvider).value?.defaultCurrency ?? Currency.hnl;
    final accounts = ref.watch(accountsProvider).value ?? const <Account>[];
    final p = portfolio(
      accounts,
      ref.watch(accountBalancesProvider),
      currency,
    );
    String money(int minor) => masked(
      Money(minor, currency).format(locale: _locale),
      hidden: hidden,
      symbol: currency.symbol,
    );
    final palette = OrdoColors.palette;
    const label = TextStyle(color: Colors.white70);
    return ClipRRect(
      key: const Key('home.netWorth'),
      borderRadius: BorderRadius.circular(OrdoTheme.radius + 4),
      child: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [palette.heroStart, palette.heroEnd],
          ),
        ),
        child: Stack(
          children: [
            // Soft disc in the corner, as on bank cards.
            Positioned(
              right: -60,
              top: -70,
              child: Container(
                width: 200,
                height: 200,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.white.withValues(alpha: 0.07),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(22, 20, 22, 22),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Patrimonio neto',
                    style: Theme.of(
                      context,
                    ).textTheme.bodyMedium?.merge(label),
                  ),
                  const SizedBox(height: 6),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      money(p.assets - p.debts),
                      style: sora(34, FontWeight.w700, ls: -1).copyWith(
                        color: Colors.white,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),
                  Row(
                    children: [
                      _HeroFigure('Disponible', money(p.liquid)),
                      _HeroFigure('Activos', money(p.assets)),
                      _HeroFigure('Deudas', money(p.debts)),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _HeroFigure extends StatelessWidget {
  const _HeroFigure(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Expanded(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: Theme.of(
            context,
          ).textTheme.bodySmall?.copyWith(color: Colors.white70),
        ),
        const SizedBox(height: 2),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            value,
            style: sora(15, FontWeight.w600).copyWith(color: Colors.white),
          ),
        ),
      ],
    ),
  );
}

class _QuickActions extends StatelessWidget {
  const _QuickActions();

  @override
  Widget build(BuildContext context) {
    final actions = [
      (
        'Gasto',
        Icons.north_east,
        OrdoColors.expense,
        () => showAddTransactionSheet(
          context,
          direction: TransactionDirection.expense,
        ),
      ),
      (
        'Ingreso',
        Icons.south_west,
        OrdoColors.income,
        () => showAddTransactionSheet(
          context,
          direction: TransactionDirection.income,
        ),
      ),
      (
        'Transferir',
        Icons.swap_horiz,
        OrdoColors.sky,
        () => showAddTransactionSheet(
          context,
          direction: TransactionDirection.transfer,
        ),
      ),
      (
        'Prestar',
        Icons.handshake_outlined,
        OrdoColors.warning,
        () => showAddTransactionSheet(context, loan: LoanRole.lent),
      ),
    ];
    return Row(
      children: [
        for (final (i, (label, icon, color, onTap)) in actions.indexed) ...[
          if (i > 0) const SizedBox(width: 10),
          Expanded(
            child: GlassCard(
              key: Key('home.quick.$label'),
              blur: false,
              padding: const EdgeInsets.symmetric(vertical: 14),
              onTap: () => unawaited(onTap()),
              child: Column(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: color.withValues(alpha: 0.16),
                    ),
                    child: Icon(icon, size: 20, color: color),
                  ),
                  const SizedBox(height: 8),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      label,
                      style: Theme.of(context).textTheme.labelLarge,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _MonthSection extends ConsumerWidget {
  const _MonthSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hidden = ref.watch(hideAmountsProvider);
    final currency =
        ref.watch(profileProvider).value?.defaultCurrency ?? Currency.hnl;
    final totals =
        ref.watch(monthSummaryProvider).value?[currency] ??
        CurrencyTotals.zero(currency);
    // Newest first.
    final months = ref.watch(activeMonthsProvider).value ?? const <DateTime>[];
    final shown = ref.watch(shownMonthProvider);
    final i = months.indexOf(shown);
    final notifier = ref.read(selectedMonthProvider.notifier);
    final older = i >= 0 && i + 1 < months.length ? months[i + 1] : null;
    final newer = i > 0 ? months[i - 1] : null;
    String money(Money m) => masked(
      m.format(locale: _locale),
      hidden: hidden,
      symbol: currency.symbol,
    );
    final net = totals.net;
    final income = totals.income.minorUnits;
    final rate = income == 0 ? null : (net.minorUnits * 100 / income).round();
    final title = toBeginningOfSentenceCase(
      DateFormat("MMMM 'de' y", 'es').format(shown),
    );
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            _RoundButton(
              icon: Icons.chevron_left,
              tooltip: 'Mes anterior',
              onTap: older == null ? null : () => notifier.select(older),
            ),
            Expanded(
              child: Text(
                title,
                key: const Key('home.monthTitle'),
                textAlign: TextAlign.center,
                style: theme.textTheme.titleLarge,
              ),
            ),
            _RoundButton(
              icon: Icons.chevron_right,
              tooltip: 'Mes siguiente',
              onTap: newer == null ? null : () => notifier.select(newer),
            ),
          ],
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            Expanded(
              child: _Figure(
                'Ingresos',
                money(totals.income),
                OrdoColors.income,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _Figure(
                'Gastos',
                money(totals.expense),
                OrdoColors.expense,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        GlassCard(
          blur: false,
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
          child: Row(
            children: [
              Expanded(
                child: Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text('Balance del mes', style: theme.textTheme.bodyMedium),
                    if (rate != null)
                      // Shrinks rather than overflowing on narrow phones.
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: GlassPill(
                          color: rate >= 0
                              ? OrdoColors.income
                              : OrdoColors.expense,
                          child: Text(
                            rate >= 0
                                ? 'Ahorras $rate%'
                                : 'Gastas ${-rate}% de más',
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Text(
                money(net),
                style: sora(15, FontWeight.w700).copyWith(
                  color: net.minorUnits >= 0
                      ? OrdoColors.income
                      : OrdoColors.expense,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _Figure extends StatelessWidget {
  const _Figure(this.label, this.value, this.color);

  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) => GlassCard(
    blur: false,
    padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: Theme.of(context).textTheme.bodySmall),
        const SizedBox(height: 6),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            value,
            style: sora(20, FontWeight.w700).copyWith(color: color),
          ),
        ),
      ],
    ),
  );
}

class _RoundButton extends StatelessWidget {
  const _RoundButton({required this.icon, required this.tooltip, this.onTap});

  final IconData icon;
  final String tooltip;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => IconButton.filledTonal(
    tooltip: tooltip,
    onPressed: onTap,
    style: IconButton.styleFrom(
      backgroundColor: OrdoColors.glass,
      disabledBackgroundColor: Colors.transparent,
    ),
    icon: Icon(icon),
  );
}
