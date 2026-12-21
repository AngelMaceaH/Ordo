import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ordo/app/theme.dart';
import 'package:ordo/app/ui/glass.dart';
import 'package:ordo/app/ui/motion.dart';
import 'package:ordo/app/ui/page.dart';
import 'package:ordo/app/ui/progress_ring.dart';
import 'package:ordo/app/ui/stat_tile.dart';
import 'package:ordo/core/data/data_providers.dart';
import 'package:ordo/core/money/money.dart';
import 'package:ordo/features/auth/presentation/session_providers.dart';
import 'package:ordo/features/finance/data/supabase_account_editor.dart';
import 'package:ordo/features/finance/domain/account_balances.dart';
import 'package:ordo/features/finance/domain/account_draft.dart';
import 'package:ordo/features/finance/domain/account_portfolio.dart';
import 'package:ordo/features/finance/domain/entities/account.dart';
import 'package:ordo/features/finance/domain/personal_loans.dart';
import 'package:ordo/features/finance/domain/repositories/account_editor.dart';
import 'package:ordo/features/finance/presentation/account_form_sheet.dart';
import 'package:ordo/features/finance/presentation/account_labels.dart';
import 'package:ordo/features/finance/presentation/finance_providers.dart';
import 'package:ordo/features/finance/presentation/personal_loans_card.dart';
import 'package:ordo/features/finance/presentation/portfolio_cards.dart';

final accountEditorProvider = Provider<AccountEditor>(
  (ref) => SupabaseAccountEditor(ref.watch(supabaseClientProvider)),
);

const _moneyLocale = 'es_419';

/// Group title for accounts without an institution.
const cashGroupTitle = 'Efectivo y otras';

/// Groups accounts by institution: known banks in a fixed order, then any
/// other institution alphabetically, then accounts without one (cash).
/// Institutions in [first] go ahead of everything, in that order.
List<(String, List<Account>)> groupByInstitution(
  List<Account> accounts, {
  List<String> first = const [],
}) {
  final groups = <String, List<Account>>{};
  for (final a in accounts) {
    groups.putIfAbsent(a.institution ?? '', () => []).add(a);
  }
  int rank(String k) {
    if (k.isEmpty) return 1 << 20;
    final f = first.indexOf(k);
    if (f >= 0) return f - first.length;
    final i = knownInstitutions.indexOf(k);
    return i >= 0 ? i : knownInstitutions.length;
  }

  final keys = groups.keys.toList()
    ..sort((a, b) {
      final r = rank(a).compareTo(rank(b));
      return r != 0 ? r : a.compareTo(b);
    });
  return [
    for (final k in keys) (k.isEmpty ? cashGroupTitle : k, groups[k]!),
  ];
}

class AccountsPage extends ConsumerWidget {
  const AccountsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final accounts = ref.watch(accountsProvider);
    final balances = ref.watch(accountBalancesProvider);
    final count = accounts.value?.length ?? 0;
    return ShellPage(
      title: 'Mis cuentas',
      subtitle: count == 0
          ? 'Ordénalas por banco'
          : '$count ${count == 1 ? 'cuenta' : 'cuentas'} organizadas por banco',
      action: PageAction(
        label: 'Agregar cuenta',
        icon: Icons.add,
        onPressed: () => unawaited(showAccountForm(context)),
      ),
      children: [
        ...accounts.when(
          loading: () => [const Center(child: CircularProgressIndicator())],
          error: (_, _) => [const Text('No se pudieron cargar.')],
          data: (list) {
            if (list.isEmpty) {
              return [
                const GlassCard(
                  child: Text(
                    'Agrega tus cuentas para organizar tus movimientos.',
                  ),
                ),
              ];
            }
            final byId = {for (final a in list) a.id: a};
            final main =
                ref.watch(profileProvider).value?.defaultCurrency ??
                Currency.hnl;
            final p = portfolio(list, balances, main);
            final groups = groupByInstitution(list);
            final loans =
                ref.watch(personalLoansProvider).value ??
                const <PersonalLoan>[];
            return [
              _NetWorthStrip(balances: balances, portfolio: p),
              const SizedBox(height: 16),
              // Charts go first so the shortest columns are left for the
              // banks, and the columns end close to level.
              ResponsiveColumns(
                minWidth: 420,
                weights: [
                  2.5 + p.assetsByInstitution.length * 0.6,
                  3.2 + _holdingsShown(p) * 0.5,
                  if (loans.isNotEmpty)
                    1.6 + loans.where((l) => !l.isSettled).length * 1.1,
                  for (final (_, g) in groups) 1.4 + g.length,
                ],
                items: [
                  WhereYourMoneyCard(portfolio: p),
                  CompositionCard(portfolio: p),
                  if (loans.isNotEmpty) OwedToYouCard(loans: loans),
                  for (final (title, group) in groups)
                    _InstitutionCard(
                      title: title,
                      accounts: group,
                      byId: byId,
                      balances: balances,
                    ),
                ],
              ),
            ];
          },
        ),
      ],
    );
  }
}

class _InstitutionCard extends StatelessWidget {
  const _InstitutionCard({
    required this.title,
    required this.accounts,
    required this.byId,
    required this.balances,
  });

  final String title;
  final List<Account> accounts;
  final Map<String, Account> byId;
  final Map<String, Money> balances;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return GlassCard(
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: OrdoColors.isLight
                        ? [
                            OrdoColors.palette.heroStart,
                            OrdoColors.palette.heroEnd,
                          ]
                        : [OrdoColors.indigo, const Color(0xFF6D28D9)],
                  ),
                  borderRadius: BorderRadius.circular(13),
                ),
                child: Text(
                  title.characters.first.toUpperCase(),
                  style: sora(
                    17,
                    FontWeight.w700,
                  ).copyWith(color: Colors.white),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: theme.textTheme.titleLarge),
                    Text(
                      '${accounts.length} '
                      '${accounts.length == 1 ? 'cuenta' : 'cuentas'}',
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              if (_bankTotal(accounts, balances) case final total?)
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      _signed(total),
                      style: sora(17, FontWeight.w700).copyWith(
                        color: total.minorUnits < 0
                            ? OrdoColors.expense
                            : OrdoColors.text,
                      ),
                    ),
                    Text('neto', style: theme.textTheme.bodySmall),
                  ],
                ),
            ],
          ),
          const SizedBox(height: 12),
          for (final a in accounts)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: _AccountTile(
                account: a,
                subtitle: _subtitle(a, byId),
                balance: balances[a.id],
              ),
            ),
        ],
      ),
    );
  }
}

class _AccountTile extends StatelessWidget {
  const _AccountTile({
    required this.account,
    required this.subtitle,
    required this.balance,
  });

  final Account account;
  final String subtitle;
  final Money? balance;

  @override
  Widget build(BuildContext context) {
    final color = _kindColor(account.kind);
    final b = balance;
    final small = Theme.of(context).textTheme.bodySmall;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        key: Key('account.${account.id}'),
        borderRadius: BorderRadius.circular(18),
        onTap: () => unawaited(showAccountForm(context, existing: account)),
        child: Ink(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            gradient: LinearGradient(
              colors: [
                color.withValues(alpha: OrdoColors.isLight ? 0.07 : 0.12),
                OrdoColors.card,
              ],
            ),
            border: Border.all(color: color.withValues(alpha: 0.22)),
          ),
          child: Row(
            children: [
              IconTile(accountKindIcon(account.kind), color: color),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      account.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: sora(14, FontWeight.w600),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: small,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              if (b == null)
                Text(
                  'Agregar saldo',
                  style: sora(13, FontWeight.w600).copyWith(
                    color: OrdoColors.mint,
                  ),
                )
              else
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    TweenAnimationBuilder<double>(
                      tween: Tween(begin: 0, end: 1),
                      duration: const Duration(milliseconds: 600),
                      builder: (_, t, child) =>
                          Opacity(opacity: t, child: child),
                      child: Text(
                        _signed(b),
                        style: sora(16, FontWeight.w700).copyWith(
                          color: b.minorUnits < 0
                              ? OrdoColors.expense
                              : OrdoColors.text,
                        ),
                      ),
                    ),
                    Text(
                      account.kind == AccountKind.loan
                          ? 'pendiente'
                          : account.isDebt
                          ? 'por pagar'
                          : 'disponible',
                      style: small,
                    ),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Signed amount: debts show a minus sign.
String _signed(Money m) => m.minorUnits < 0
    ? '-${Money(-m.minorUnits, m.currency).format(locale: _moneyLocale)}'
    : m.format(locale: _moneyLocale);

/// Net of the bank's balances in its most common currency; null when none
/// of its accounts has a balance.
Money? _bankTotal(List<Account> accounts, Map<String, Money> balances) {
  final known = [for (final a in accounts) ?balances[a.id]];
  if (known.isEmpty) return null;
  final c = known.first.currency;
  return Money(
    known.where((m) => m.currency == c).fold(0, (sum, m) => sum + m.minorUnits),
    c,
  );
}

/// Net worth, assets and debts in the main currency (others below).
class _NetWorthStrip extends ConsumerWidget {
  const _NetWorthStrip({required this.balances, required this.portfolio});

  final Map<String, Money> balances;
  final Portfolio portfolio;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final main =
        ref.watch(profileProvider).value?.defaultCurrency ?? Currency.hnl;
    final worth = netWorth(balances);
    final w = worth[main] ?? NetWorth(Money.zero(main), Money.zero(main));
    final others = [
      for (final e in worth.entries)
        if (e.key != main) '${e.key.code} ${_signed(e.value.net)}',
    ].join(' · ');
    final tiles = [
      StatTile(
        key: const Key('accounts.net'),
        icon: Icons.diamond_outlined,
        color: OrdoColors.mint,
        label: 'Patrimonio neto',
        value: _signed(w.net),
        valueColor: w.net.minorUnits < 0 ? OrdoColors.expense : null,
        caption: others.isEmpty ? 'lo que tienes menos lo que debes' : others,
      ),
      StatTile(
        key: const Key('accounts.assets'),
        icon: Icons.account_balance_wallet_outlined,
        color: OrdoColors.income,
        label: 'Lo que tienes',
        value: _signed(w.assets),
        valueColor: OrdoColors.income,
        caption: 'débito, ahorro y efectivo',
      ),
      StatTile(
        key: const Key('accounts.debts'),
        icon: Icons.credit_card,
        color: OrdoColors.expense,
        label: 'Lo que debes',
        value: w.debts.minorUnits == 0
            ? _signed(w.debts)
            : '-${w.debts.format(locale: _moneyLocale)}',
        valueColor: w.debts.minorUnits == 0 ? null : OrdoColors.expense,
        caption: switch (portfolio.debtRatio) {
          final r? when w.debts.minorUnits > 0 =>
            '${(r * 100).round()}% de lo que tienes',
          _ => 'tarjetas y préstamos',
        },
      ),
      _CushionTile(portfolio: portfolio),
    ];
    return LayoutBuilder(
      builder: (_, c) {
        final perRow = c.maxWidth >= 1100
            ? 4
            : c.maxWidth >= 560
            ? 2
            : 1;
        const gap = 16.0;
        final width = (c.maxWidth - gap * (perRow - 1)) / perRow;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            for (final (i, t) in tiles.indexed)
              SizedBox(
                width: width,
                child: FadeSlideIn.nth(i, child: t),
              ),
          ],
        );
      },
    );
  }
}

/// Holdings with money, one legend row each in the composition card.
int _holdingsShown(Portfolio p) =>
    Holding.values.where((h) => p.of(h) > 0).length;

/// How many months of the usual spending the money to spend and the savings
/// would cover, against a six-month goal.
class _CushionTile extends ConsumerWidget {
  const _CushionTile({required this.portfolio});

  static const goalMonths = 6;

  final Portfolio portfolio;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final spend = ref.watch(monthlySpendProvider);
    final months = spend == null || spend.minorUnits == 0
        ? null
        : portfolio.liquid / spend.minorUnits;
    return StatTile(
      key: const Key('accounts.cushion'),
      icon: Icons.shield_outlined,
      color: OrdoColors.indigoLight,
      label: 'Colchón',
      value: months == null
          ? '—'
          : '${months.toStringAsFixed(1)} ${months == 1 ? 'mes' : 'meses'}',
      caption: spend == null
          ? 'aún no hay gastos para medirlo'
          : 'gastas ${spend.format(locale: _moneyLocale)} al mes',
      trailing: months == null
          ? null
          : ProgressRing(
              value: months / goalMonths,
              size: 54,
              stroke: 7,
              color: OrdoColors.indigoLight,
              child: Text(
                '${(months / goalMonths * 100).clamp(0, 100).round()}%',
                style: sora(11, FontWeight.w700),
              ),
            ),
    );
  }
}

Color _kindColor(AccountKind kind) => switch (kind) {
  AccountKind.cash => OrdoColors.warning,
  AccountKind.debit => OrdoColors.indigoLight,
  AccountKind.credit => OrdoColors.expense,
  AccountKind.savings => OrdoColors.mint,
  AccountKind.contribution => OrdoColors.lavender,
  AccountKind.loan => OrdoColors.peach,
};

String _subtitle(Account a, Map<String, Account> byId) {
  final parts = <String>[accountKindLabel(a.kind), a.currency.code];
  if (a.matchLast4.isNotEmpty) {
    parts.add(a.matchLast4.map((d) => '••$d').join(', '));
  }
  final installment = a.loanInstallment;
  if (a.kind == AccountKind.loan && installment != null) {
    final from = byId[a.payFromAccountId]?.name;
    parts.add(
      'Cuota ${installment.format(locale: _moneyLocale)} el día ${a.paymentDay}'
      '${from == null ? '' : ' desde $from'}',
    );
  }
  return parts.join(' · ');
}

/// Saves through [AccountEditor], then pulls so the list reflects it.
Future<String?> saveAccount(
  WidgetRef ref,
  AccountDraft draft, {
  String? id,
}) async {
  final problem = draft.validate();
  if (problem != null) return problem;
  final editor = ref.read(accountEditorProvider);
  try {
    if (id == null) {
      await editor.create(draft);
    } else {
      await editor.update(id, draft);
    }
    ref.read(syncControllerProvider).requestSync();
    return null;
  } on AccountEditFailure catch (e) {
    return switch (e.reason) {
      AccountEditFailureReason.invalid => 'Revisa los datos de la cuenta.',
      AccountEditFailureReason.network =>
        'Necesitas conexión para guardar cuentas.',
    };
  }
}
