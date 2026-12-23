import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:ordo/app/privacy.dart';
import 'package:ordo/app/theme.dart';
import 'package:ordo/app/ui/glass.dart';
import 'package:ordo/app/ui/page.dart';
import 'package:ordo/app/ui/progress_ring.dart';
import 'package:ordo/app/ui/stat_tile.dart';
import 'package:ordo/app/ui/states.dart';
import 'package:ordo/core/data/data_providers.dart';
import 'package:ordo/core/money/money.dart';
import 'package:ordo/core/util/uuid.dart';
import 'package:ordo/features/auth/domain/session_status.dart';
import 'package:ordo/features/finance/domain/entities/account.dart';
import 'package:ordo/features/finance/domain/entities/transaction.dart';
import 'package:ordo/features/finance/presentation/add_transaction_sheet.dart';
import 'package:ordo/features/finance/presentation/finance_providers.dart';
import 'package:ordo/features/gamification/domain/user_stats.dart';
import 'package:ordo/features/planning/domain/planning.dart';
import 'package:ordo/features/planning/domain/planning_logic.dart';
import 'package:ordo/features/planning/presentation/budget_page.dart';
import 'package:ordo/features/planning/presentation/planning_providers.dart';

/// Progress of a goal: the chosen account's balance, or the sum of the
/// savings accounts in its currency.
Money goalProgress(
  SavingsGoal g,
  List<Account> accounts,
  Map<String, Money> balances,
) {
  final id = g.accountId;
  if (id != null) {
    return balances[id] ?? Money(0, g.target.currency);
  }
  return Money(
    goalAccounts(g, accounts).fold(
      0,
      (sum, id) => sum + (balances[id]?.minorUnits ?? 0),
    ),
    g.target.currency,
  );
}

/// The accounts whose money counts for [g].
Set<String> goalAccounts(SavingsGoal g, List<Account> accounts) => {
  if (g.accountId case final id?)
    id
  else
    for (final a in accounts)
      if (a.kind == AccountKind.savings && a.currency == g.target.currency)
        a.id,
};

/// Savings goals, streaks and challenges: where XP for good money habits
/// comes from.
class GoalsPage extends ConsumerStatefulWidget {
  const GoalsPage({super.key});

  @override
  ConsumerState<GoalsPage> createState() => _GoalsPageState();
}

class _GoalsPageState extends ConsumerState<GoalsPage> {
  /// Result of claiming each challenge's last finished period.
  final Map<Challenge, bool> _lastResults = {};
  final Set<String> _claimedGoals = {};

  @override
  void initState() {
    super.initState();
    unawaited(_claimChallenges());
  }

  /// Asks the server to check the last finished period of each challenge
  /// (it awards the XP once). Offline it just shows nothing.
  Future<void> _claimChallenges() async {
    final repo = ref.read(planningRepositoryProvider);
    try {
      // The salaries tell which month was the last one. Listening keeps them
      // loading.
      ref.listenManual(allMovementsProvider, (_, _) {});
      await ref.read(allMovementsProvider.future);
      if (!mounted) return;
      final months = ref.read(moneyMonthsProvider);
      for (final c in Challenge.values) {
        final met = await repo.claimChallenge(c.code, c.lastFinished(months));
        if (mounted) setState(() => _lastResults[c] = met);
      }
    } on Exception {
      return;
    }
  }

  /// Claims milestone XP of goals whose progress moved; once per goal and
  /// visit.
  void _claimGoals(List<SavingsGoal> goals) {
    for (final g in goals) {
      if (!_claimedGoals.add(g.id)) continue;
      unawaited(() async {
        try {
          final pct = await ref
              .read(planningRepositoryProvider)
              .claimGoal(g.id);
          if (pct >= 100 && g.reachedAt == null && mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text('¡Meta cumplida: ${g.name}! 🎉')),
            );
          }
        } on Exception {
          // Offline: try again next visit.
        }
      }());
    }
  }

  @override
  Widget build(BuildContext context) {
    final loaded = ref.watch(goalsProvider);
    final goals = loaded.value ?? const <SavingsGoal>[];
    if (goals.isNotEmpty) _claimGoals(goals);
    final accounts = ref.watch(accountsProvider).value ?? const <Account>[];
    final balances = ref.watch(accountBalancesProvider);
    final recent = ref.watch(recentMovementsProvider).value ?? const [];
    final stats = ref.watch(userStatsProvider).value ?? UserStats.empty;
    final now = DateTime.now();

    return ShellPage(
      title: 'Plan',
      amounts: true,
      tabs: planTabs,
      current: AppRoutes.goals,
      action: PageAction(
        key: const Key('goals.add'),
        label: 'Nueva meta',
        icon: Icons.add,
        onPressed: () => unawaited(_editGoal(context, null)),
      ),
      children: [
        if (loaded.hasError)
          StateView.error(
            title: 'No se pudieron cargar tus metas',
            onRetry: () => ref.invalidate(goalsProvider),
          )
        else if (!loaded.hasValue)
          const SkeletonList(rows: 2)
        else if (goals.isEmpty)
          StateView.empty(
            icon: Icons.flag_outlined,
            title: 'Crea tu primera meta',
            detail:
                'Por ejemplo, un fondo de emergencia de 6 meses de gastos. '
                'Ganas XP al 25, 50, 75 y 100 % de lo que ahorres para ella.',
            actionLabel: 'Nueva meta',
            onAction: () => unawaited(_editGoal(context, null)),
          )
        else
          ResponsiveColumns(
            items: [
              for (final g in goals)
                _GoalCard(
                  goal: g,
                  progress: goalProgress(g, accounts, balances),
                  arrival: reachesTarget(
                    target: g.target,
                    saved: goalProgress(g, accounts, balances),
                    accountIds: goalAccounts(g, accounts),
                    transactions: recent,
                    today: now,
                  ),
                  accountName: accounts
                      .where((a) => a.id == g.accountId)
                      .firstOrNull
                      ?.name,
                ),
            ],
          ),
        const SizedBox(height: OrdoSpace.md),
        _Streaks(
          xpStreak: stats.currentStreak,
          longest: stats.longestStreak,
          noSpend: noSpendStreak(recent.where(isCountedSpend), now),
        ),
        const SizedBox(height: OrdoSpace.md),
        CardHeader(
          'Retos',
          trailing: TextButton(
            key: const Key('goals.monthClose'),
            onPressed: () => context.go(AppRoutes.monthClose),
            child: const Text('Cierre de mes'),
          ),
        ),
        const SizedBox(height: 12),
        _Challenges(lastResults: _lastResults),
      ],
    );
  }
}

class _Streaks extends StatelessWidget {
  const _Streaks({
    required this.xpStreak,
    required this.longest,
    required this.noSpend,
  });

  final int xpStreak;
  final int longest;
  final int noSpend;

  @override
  Widget build(BuildContext context) {
    String days(int n) => '$n ${n == 1 ? 'día' : 'días'}';
    return KpiGrid(
      maxPerRow: 2,
      tiles: [
        StatTile(
          label: 'Racha registrando',
          value: days(xpStreak),
          caption: 'récord: ${days(longest)}',
        ),
        StatTile(
          label: 'Sin gastar',
          value: noSpend >= 60 ? '60+ días' : days(noSpend),
          caption: 'seguidos',
        ),
      ],
    );
  }
}

class _GoalCard extends ConsumerWidget {
  const _GoalCard({
    required this.goal,
    required this.progress,
    this.arrival,
    this.accountName,
  });

  final SavingsGoal goal;
  final Money progress;

  /// Month it is reached at the pace of the last months; null when unknown.
  final DateTime? arrival;
  final String? accountName;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final share = goal.target.minorUnits == 0
        ? 0.0
        : (progress.minorUnits / goal.target.minorUnits).clamp(0.0, 1.0);
    final now = DateTime.now();
    final perMonth = monthlyToReach(
      goal.target,
      progress,
      goal.targetDate,
      now,
    );
    final reached = progress.minorUnits >= goal.target.minorUnits;
    return GlassCard(
      key: Key('goal.${goal.name}'),
      tint: reached ? OrdoColors.mint : null,
      onTap: () => unawaited(_editGoal(context, goal)),
      child: Row(
        children: [
          ProgressRing(
            value: share,
            size: 72,
            stroke: 6,
            color: reached ? OrdoColors.mint : OrdoColors.accent,
            child: Icon(categoryIcon(goal.icon), size: 24),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(goal.name, style: sora(16, FontWeight.w700)),
                const SizedBox(height: 2),
                Text(
                  '${moneyText(context, progress)} de '
                  '${moneyText(context, goal.target)} · '
                  '${(share * 100).floor()}%',
                  style: theme.textTheme.bodySmall,
                ),
                Text(
                  accountName ?? 'Todas tus cuentas de ahorro',
                  style: theme.textTheme.bodySmall,
                ),
                const SizedBox(height: 6),
                if (reached)
                  GlassPill(
                    color: OrdoColors.mint,
                    icon: Icons.emoji_events_outlined,
                    child: const Text('¡Cumplida!'),
                  )
                else if (perMonth != null)
                  Text(
                    'Ahorra ${moneyText(context, perMonth)}/mes hasta '
                    '${DateFormat("MMM y", 'es').format(goal.targetDate!)}',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: OrdoColors.warning,
                      fontWeight: FontWeight.w600,
                    ),
                  )
                else
                  Text(
                    'Te faltan ${moneyText(context, goal.target - progress)}',
                    style: theme.textTheme.bodySmall,
                  ),
                if (arrival case final at? when !reached)
                  Text(
                    'A tu ritmo llegas en '
                    '${DateFormat("MMMM 'de' y", 'es').format(at)}',
                    key: Key('goal.arrival.${goal.name}'),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color:
                          goal.targetDate != null &&
                              at.isAfter(goal.targetDate!)
                          ? OrdoColors.warning
                          : OrdoColors.income,
                    ),
                  ),
              ],
            ),
          ),
          if (!reached && goal.accountId != null)
            IconButton(
              tooltip: 'Depositar',
              icon: const Icon(Icons.add_circle_outline),
              onPressed: () => unawaited(
                showAddTransactionSheet(context, transferTo: goal.accountId),
              ),
            ),
        ],
      ),
    );
  }
}

class _Challenges extends ConsumerWidget {
  const _Challenges({required this.lastResults});

  final Map<Challenge, bool> lastResults;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = DateTime.now();
    final accounts = ref.watch(accountsProvider).value ?? const <Account>[];
    final recent = [
      for (final t
          in ref.watch(recentMovementsProvider).value ?? const <Transaction>[])
        if (t.status == TransactionStatus.confirmed) t,
    ];
    final month = ref.watch(thisMonthMovementsProvider).value ?? const [];
    final budgets = ref.watch(budgetLimitsProvider);
    final creditIds = {
      for (final a in accounts)
        if (a.kind == AccountKind.credit) a.id,
    };
    final savingsIds = {
      for (final a in accounts)
        if (a.kind == AccountKind.savings || a.kind == AccountKind.contribution)
          a.id,
    };
    return ResponsiveColumns(
      minWidth: 300,
      items: [
        for (final c in Challenge.values)
          _ChallengeCard(
            challenge: c,
            progress: challengeProgress(
              c,
              today: now,
              periodTxs: c.weekly
                  ? [
                      for (final t in recent)
                        if (!t.occurredAt.toLocal().isBefore(weekStart(now))) t,
                    ]
                  : month,
              creditIds: creditIds,
              savingsIds: savingsIds,
              budgets: budgets,
              wholeOf: {
                for (final e
                    in (ref.watch(categoriesProvider).value ??
                            const <Category>[])
                        .wholes
                        .entries)
                  e.key: e.value.id,
              },
            ),
            last: lastResults[c],
          ),
      ],
    );
  }
}

class _ChallengeCard extends StatelessWidget {
  const _ChallengeCard({
    required this.challenge,
    required this.progress,
    this.last,
  });

  final Challenge challenge;
  final ChallengeProgress progress;
  final bool? last;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = challenge;
    final color = progress.failed
        ? OrdoColors.expense
        : progress.met
        ? OrdoColors.mint
        : OrdoColors.accent;
    final unit = switch (c) {
      Challenge.noCardWeek => 'días',
      Challenge.noSpend3 => 'días',
      Challenge.save10 => '%',
      Challenge.underBudget => 'categorías',
      Challenge.savings4 => 'depósitos',
    };
    return GlassCard(
      key: Key('challenge.${c.code}'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(c.title, style: sora(15, FontWeight.w700)),
              ),
              GlassPill(child: Text('+${c.xp} XP')),
            ],
          ),
          const SizedBox(height: 4),
          Text(c.description, style: theme.textTheme.bodySmall),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(OrdoRadius.full),
            child: LinearProgressIndicator(
              value: progress.failed ? 1 : progress.fraction,
              minHeight: 6,
              color: color,
              backgroundColor: OrdoColors.glass,
            ),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: Text(
                  progress.failed
                      ? (c == Challenge.underBudget && progress.goal == 0
                            ? 'Ponle presupuesto a alguna categoría'
                            : 'Esta ${c.weekly ? 'semana' : 'vez'} no se pudo')
                      : '${progress.value} de ${progress.goal} $unit · '
                            '${c.weekly ? 'esta semana' : 'este mes'}',
                  style: theme.textTheme.bodySmall?.copyWith(color: color),
                ),
              ),
              if (last != null)
                Tooltip(
                  message: c.weekly ? 'Semana pasada' : 'Mes pasado',
                  child: Icon(
                    last! ? Icons.check_circle : Icons.cancel_outlined,
                    size: 18,
                    color: last! ? OrdoColors.mint : OrdoColors.textFaint,
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

Future<void> _editGoal(BuildContext context, SavingsGoal? goal) =>
    showDialog<void>(
      context: context,
      builder: (_) => _GoalDialog(existing: goal),
    );

class _GoalDialog extends ConsumerStatefulWidget {
  const _GoalDialog({this.existing});

  final SavingsGoal? existing;

  @override
  ConsumerState<_GoalDialog> createState() => _GoalDialogState();
}

class _GoalDialogState extends ConsumerState<_GoalDialog> {
  late final _name = TextEditingController(text: widget.existing?.name);
  late final _target = TextEditingController(
    text: widget.existing?.target.toDecimalString(),
  );
  late String _icon = widget.existing?.icon ?? 'savings';
  late String? _accountId = widget.existing?.accountId;
  late DateTime? _date = widget.existing?.targetDate;
  String? _error;
  bool _saving = false;

  @override
  void dispose() {
    _name.dispose();
    _target.dispose();
    super.dispose();
  }

  Future<void> _save(List<Account> accounts) async {
    final name = _name.text.trim();
    final account = accounts.where((a) => a.id == _accountId).firstOrNull;
    final currency = account?.currency ?? Currency.hnl;
    final target = parseAmount(_target.text, currency);
    if (name.isEmpty || name.length > 60) {
      setState(() => _error = 'Ponle un nombre');
      return;
    }
    if (target == null) {
      setState(() => _error = 'Monto no válido');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    final d = _date;
    final ok = await runPlanning(
      context,
      () => ref.read(planningRepositoryProvider).save('savings_goals', {
        'id': widget.existing?.id ?? uuidV4(),
        'user_id': ref.read(currentUserIdProvider),
        'name': name,
        'icon': _icon,
        'target_minor': target.minorUnits,
        'currency': currency.code,
        'account_id': _accountId,
        'target_date': d == null ? null : DateFormat('yyyy-MM-dd').format(d),
      }),
    );
    if (!mounted) return;
    if (ok) {
      Navigator.of(context).pop();
    } else {
      setState(() => _saving = false);
    }
  }

  Future<void> _delete() async {
    final id = widget.existing?.id;
    if (id == null) return;
    final ok = await runPlanning(
      context,
      () => ref.read(planningRepositoryProvider).remove('savings_goals', id),
    );
    if (ok && mounted) Navigator.of(context).pop();
  }

  /// Fills the target with [months] of the average monthly spending.
  void _emergencyFund(int months) {
    final spend = ref.read(monthlySpendProvider);
    if (spend == null) return;
    setState(() {
      _target.text = Money(
        spend.minorUnits * months,
        spend.currency,
      ).toDecimalString();
      if (_name.text.trim().isEmpty) _name.text = 'Fondo de emergencia';
      _icon = 'shield';
    });
  }

  @override
  Widget build(BuildContext context) {
    final accounts = [
      for (final a in ref.watch(accountsProvider).value ?? const <Account>[])
        if (a.kind == AccountKind.savings ||
            a.kind == AccountKind.contribution ||
            a.kind == AccountKind.debit)
          a,
    ];
    final spend = ref.watch(monthlySpendProvider);
    return AlertDialog(
      title: Text(widget.existing == null ? 'Nueva meta' : 'Editar meta'),
      content: SizedBox(
        width: 440,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                key: const Key('goal.name'),
                controller: _name,
                autofocus: widget.existing == null,
                maxLength: 60,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  counterText: '',
                  labelText: 'Nombre (ej. Viaje, Carro, Emergencias)',
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                key: const Key('goal.target'),
                controller: _target,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: const InputDecoration(labelText: 'Meta'),
              ),
              if (spend != null && widget.existing == null) ...[
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  children: [
                    for (final m in [3, 6])
                      ActionChip(
                        avatar: const Icon(Icons.shield_outlined, size: 16),
                        label: Text('$m meses de gastos'),
                        onPressed: () => _emergencyFund(m),
                      ),
                  ],
                ),
              ],
              const SizedBox(height: 12),
              DropdownButtonFormField<String?>(
                isExpanded: true,
                initialValue: accounts.any((a) => a.id == _accountId)
                    ? _accountId
                    : null,
                decoration: const InputDecoration(labelText: 'Dónde ahorras'),
                items: [
                  const DropdownMenuItem(
                    child: Text('Todos mis ahorros'),
                  ),
                  for (final a in accounts)
                    DropdownMenuItem(
                      value: a.id,
                      child: Text(
                        a.institution == null
                            ? a.name
                            : '${a.institution} · ${a.name}',
                      ),
                    ),
                ],
                onChanged: (v) => setState(() => _accountId = v),
              ),
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  key: const Key('goal.date'),
                  onPressed: () async {
                    final now = DateTime.now();
                    final picked = await showDatePicker(
                      context: context,
                      initialDate:
                          _date ?? DateTime(now.year + 1, now.month, now.day),
                      firstDate: now,
                      lastDate: DateTime(now.year + 30),
                      helpText: 'Fecha meta',
                    );
                    if (picked != null) setState(() => _date = picked);
                  },
                  icon: const Icon(Icons.event, size: 18),
                  label: Text(
                    _date == null
                        ? 'Fecha meta (opcional)'
                        : 'Para el ${DateFormat.yMMMd('es').format(_date!)}',
                  ),
                ),
              ),
              const SizedBox(height: 8),
              IconPicker(
                value: _icon,
                onChanged: (i) => setState(() => _icon = i),
              ),
              if (_error != null) ...[
                const SizedBox(height: 8),
                Text(
                  _error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ],
              if (widget.existing != null) ...[
                const SizedBox(height: 8),
                TextButton(
                  onPressed: _saving ? null : _delete,
                  child: const Text('Borrar meta'),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          key: const Key('goal.save'),
          onPressed: _saving ? null : () => _save(accounts),
          child: const Text('Guardar'),
        ),
      ],
    );
  }
}
