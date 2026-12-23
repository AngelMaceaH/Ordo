import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ordo/app/privacy.dart';
import 'package:ordo/app/theme.dart';
import 'package:ordo/app/ui/glass.dart';
import 'package:ordo/app/ui/page.dart';
import 'package:ordo/app/ui/stat_tile.dart';
import 'package:ordo/app/ui/states.dart';
import 'package:ordo/core/data/data_providers.dart';
import 'package:ordo/core/money/money.dart';
import 'package:ordo/features/auth/domain/session_status.dart';
import 'package:ordo/features/auth/presentation/session_providers.dart';
import 'package:ordo/features/finance/data/supabase_account_editor.dart';
import 'package:ordo/features/finance/domain/account_balances.dart';
import 'package:ordo/features/finance/domain/account_draft.dart';
import 'package:ordo/features/finance/domain/account_portfolio.dart';
import 'package:ordo/features/finance/domain/entities/account.dart';
import 'package:ordo/features/finance/domain/repositories/account_editor.dart';
import 'package:ordo/features/finance/presentation/account_form_sheet.dart';
import 'package:ordo/features/finance/presentation/account_labels.dart';
import 'package:ordo/features/finance/presentation/finance_providers.dart';
import 'package:ordo/features/finance/presentation/portfolio_cards.dart';

final accountEditorProvider = Provider<AccountEditor>(
  (ref) => SupabaseAccountEditor(ref.watch(supabaseClientProvider)),
);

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

/// Views of the "Cuentas" section.
const List<(String, String)> accountTabs = [
  (AppRoutes.accounts, 'Mis cuentas'),
  (AppRoutes.loans, 'Préstamos'),
];

class AccountsPage extends ConsumerWidget {
  const AccountsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final accounts = ref.watch(accountsProvider);
    final balances = ref.watch(accountBalancesProvider);
    return ShellPage(
      title: 'Cuentas',
      amounts: true,
      tabs: accountTabs,
      current: AppRoutes.accounts,
      action: PageAction(
        key: const Key('accounts.add'),
        label: 'Agregar cuenta',
        icon: Icons.add,
        onPressed: () => unawaited(showAccountForm(context)),
      ),
      children: [
        ...accounts.when(
          loading: () => [const SkeletonList(rows: 6)],
          error: (_, _) => [
            StateView.error(
              title: 'No se pudieron cargar tus cuentas',
              onRetry: () => ref.invalidate(accountsProvider),
            ),
          ],
          data: (list) {
            if (list.isEmpty) {
              return [
                StateView.empty(
                  icon: Icons.account_balance_outlined,
                  title: 'Aún no tienes cuentas',
                  detail: 'Agrégalas para ver cuánto tienes en cada banco.',
                  actionLabel: 'Agregar cuenta',
                  onAction: () => unawaited(showAccountForm(context)),
                ),
              ];
            }
            final byId = {for (final a in list) a.id: a};
            final main =
                ref.watch(profileProvider).value?.defaultCurrency ??
                Currency.hnl;
            final p = portfolio(list, balances, main);
            final groups = groupByInstitution(list);
            return [
              _NetWorthStrip(
                balances: {
                  for (final a in list)
                    if (!_locked(a)) a.id: ?balances[a.id],
                },
                portfolio: p,
              ),
              const SizedBox(height: 16),
              ResponsiveColumns(
                minWidth: 420,
                weights: [
                  for (final (_, g) in groups) 1.4 + g.length,
                  2.5 + p.assetsByInstitution.length * 0.6,
                  3.2 + _holdingsShown(p) * 0.5,
                ],
                items: [
                  for (final (title, group) in groups)
                    _InstitutionCard(
                      title: title,
                      accounts: group,
                      byId: byId,
                      balances: balances,
                    ),
                  WhereYourMoneyCard(portfolio: p),
                  CompositionCard(portfolio: p),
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
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: theme.textTheme.titleMedium),
                    Text(
                      '${accounts.length} '
                      '${accounts.length == 1 ? 'cuenta' : 'cuentas'}',
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              if (_bankTotal(accounts, balances) case final total?)
                RowEnd(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        _signed(context, total),
                        style: sora(16, FontWeight.w600).copyWith(
                          color: total.minorUnits < 0
                              ? OrdoColors.expense
                              : OrdoColors.text,
                        ),
                      ),
                      Text('neto', style: theme.textTheme.bodySmall),
                    ],
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          RowGroup(
            children: [
              for (final a in accounts)
                _AccountTile(
                  account: a,
                  subtitle: _subtitle(context, a, byId, balances[a.id]),
                  balance: balances[a.id],
                ),
            ],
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
    final b = balance;
    final small = Theme.of(context).textTheme.bodySmall;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        key: Key('account.${account.id}'),
        borderRadius: BorderRadius.circular(OrdoRadius.sm),
        onTap: () => unawaited(showAccountForm(context, existing: account)),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Row(
            children: [
              IconTile(
                _locked(account)
                    ? Icons.lock_outline
                    : accountKindIcon(account.kind),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      account.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: sora(14, FontWeight.w600),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: small,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              RowEnd(
                child: b == null
                    ? Text(
                        'Agregar saldo',
                        style: sora(13, FontWeight.w600).copyWith(
                          color: OrdoColors.accent,
                        ),
                      )
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          TweenAnimationBuilder<double>(
                            tween: Tween(begin: 0, end: 1),
                            duration: const Duration(milliseconds: 600),
                            builder: (_, t, child) =>
                                Opacity(opacity: t, child: child),
                            child: Text(
                              _signed(context, b),
                              style: sora(14, FontWeight.w600).copyWith(
                                color: b.minorUnits < 0
                                    ? OrdoColors.expense
                                    : OrdoColors.text,
                              ),
                            ),
                          ),
                          Text(
                            account.kind == AccountKind.loan
                                ? 'pendiente'
                                : _locked(account)
                                ? 'bloqueado'
                                : account.isDebt
                                ? 'por pagar'
                                : 'disponible',
                            style: small,
                          ),
                        ],
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Signed amount: debts show a minus sign.
String _signed(BuildContext context, Money m) => m.minorUnits < 0
    ? '-${moneyText(context, Money(-m.minorUnits, m.currency))}'
    : moneyText(context, m);

/// Money the user owns but can't use.
bool _locked(Account a) => Holding.of(a.kind).isLocked;

/// Net of the bank's balances, without what is locked, in its most common
/// currency; null when none of its accounts has a balance.
Money? _bankTotal(List<Account> accounts, Map<String, Money> balances) {
  final known = [
    for (final a in accounts)
      if (!_locked(a)) ?balances[a.id],
  ];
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
        if (e.key != main) '${e.key.code} ${_signed(context, e.value.net)}',
    ].join(' · ');
    final tiles = [
      StatTile(
        key: const Key('accounts.net'),
        label: 'Patrimonio neto',
        value: _signed(context, w.net),
        valueColor: w.net.minorUnits < 0 ? OrdoColors.expense : null,
        caption: others.isEmpty ? 'lo que tienes menos lo que debes' : others,
      ),
      StatTile(
        key: const Key('accounts.assets'),
        label: 'Lo que tienes',
        value: _signed(context, w.assets),
        caption: 'débito, ahorro y efectivo',
      ),
      StatTile(
        key: const Key('accounts.debts'),
        label: 'Lo que debes',
        value: w.debts.minorUnits == 0
            ? _signed(context, w.debts)
            : '-${moneyText(context, w.debts)}',
        valueColor: w.debts.minorUnits == 0 ? null : OrdoColors.expense,
        caption: switch (portfolio.debtRatio) {
          final r? when w.debts.minorUnits > 0 =>
            '${(r * 100).round()}% de lo que tienes',
          _ => 'tarjetas y préstamos',
        },
      ),
      _CushionTile(portfolio: portfolio),
    ];
    return KpiGrid(tiles: tiles);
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
    final share = months == null
        ? ''
        : ' · ${(months / goalMonths * 100).clamp(0, 100).round()}% de la '
              'meta de $goalMonths meses';
    return StatTile(
      key: const Key('accounts.cushion'),
      label: 'Colchón',
      value: months == null
          ? '—'
          : '${months.toStringAsFixed(1)} ${months == 1 ? 'mes' : 'meses'}',
      caption: spend == null
          ? 'aún no hay gastos para medirlo'
          : 'gastas ${moneyText(context, spend)} al mes$share',
    );
  }
}

String _subtitle(
  BuildContext context,
  Account a,
  Map<String, Account> byId,
  Money? balance,
) {
  final parts = <String>[accountKindLabel(a.kind), a.currency.code];
  if (a.matchLast4.isNotEmpty) {
    parts.add(a.matchLast4.map((d) => '••$d').join(', '));
  }
  final installment = a.loanInstallment;
  if (a.kind == AccountKind.loan && installment != null) {
    final from = byId[a.payFromAccountId]?.name;
    parts.add(
      'Cuota ${moneyText(context, installment)} el día ${a.paymentDay}'
      '${from == null ? '' : ' desde $from'}',
    );
  }
  if (_locked(a) && balance != null && balance.minorUnits > 0) {
    parts.add(
      'Te prestan hasta ${moneyText(context, loanAgainst(balance))} '
      '($contributionLoanPercent%)',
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
