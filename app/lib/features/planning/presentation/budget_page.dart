import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:ordo/app/theme.dart';
import 'package:ordo/app/ui/glass.dart';
import 'package:ordo/app/ui/page.dart';
import 'package:ordo/core/data/data_providers.dart';
import 'package:ordo/core/money/money.dart';
import 'package:ordo/core/util/uuid.dart';
import 'package:ordo/features/finance/domain/entities/account.dart';
import 'package:ordo/features/finance/domain/entities/transaction.dart';
import 'package:ordo/features/finance/presentation/add_transaction_sheet.dart';
import 'package:ordo/features/finance/presentation/finance_providers.dart';
import 'package:ordo/features/finance/presentation/transaction_tile.dart';
import 'package:ordo/features/planning/domain/planning.dart';
import 'package:ordo/features/planning/domain/planning_logic.dart';
import 'package:ordo/features/planning/domain/planning_repository.dart';
import 'package:ordo/features/planning/presentation/planning_providers.dart';

String _money(Money m) => m.format(locale: 'es_419');

/// Runs a planning change, telling the user when it fails.
Future<bool> runPlanning(
  BuildContext context,
  Future<void> Function() op,
) async {
  try {
    await op();
    return true;
  } on PlanningFailure catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(e.message)));
    }
    return false;
  }
}

/// This month's spending by category against each budget, and the
/// payments that repeat every month.
class BudgetPage extends ConsumerWidget {
  const BudgetPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final txs = ref.watch(thisMonthMovementsProvider).value ?? const [];
    final categories = ref.watch(categoriesProvider).value ?? const [];
    final limits = ref.watch(budgetLimitsProvider);
    final spend = spendByCategory(txs, Currency.hnl);
    final now = DateTime.now();
    final daysInMonth = DateTime(now.year, now.month + 1, 0).day;

    final rows =
        [
          for (final c in categories) (c, spend[c.id] ?? 0, limits[c.id]),
        ]..sort((a, b) {
          // Budgeted first, then by what was spent.
          final byBudget = (b.$3 == null ? 0 : 1) - (a.$3 == null ? 0 : 1);
          return byBudget != 0 ? byBudget : b.$2.compareTo(a.$2);
        });
    final uncategorized = [
      for (final t in txs)
        if (isCountedSpend(t) &&
            t.categoryId == null &&
            t.amount.currency == Currency.hnl &&
            !t.id.contains('#'))
          t,
    ];
    final totalBudget = limits.values.fold(0, (a, b) => a + b);
    final spentBudgeted = [
      for (final e in limits.entries) spend[e.key] ?? 0,
    ].fold(0, (a, b) => a + b);

    return ShellPage(
      title: 'Presupuesto',
      subtitle:
          'En qué se va tu dinero en '
          '${DateFormat.MMMM('es').format(now)} y tus pagos fijos.',
      action: PageAction(
        key: const Key('budget.addRecurring'),
        label: 'Pago fijo',
        icon: Icons.autorenew,
        onPressed: () => unawaited(_editRecurring(context, null)),
      ),
      children: [
        _Overview(
          budget: totalBudget,
          spent: spentBudgeted,
          monthShare: now.day / daysInMonth,
        ),
        const SizedBox(height: 16),
        ResponsiveColumns(
          minWidth: 420,
          items: [
            GlassCard(
              key: const Key('budget.categories'),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  CardHeader(
                    'Por categoría',
                    icon: Icons.pie_chart_outline,
                    trailing: TextButton.icon(
                      key: const Key('budget.addCategory'),
                      onPressed: () => unawaited(_addCategory(context)),
                      icon: const Icon(Icons.add, size: 18),
                      label: const Text('Categoría'),
                    ),
                  ),
                  const SizedBox(height: 8),
                  if (uncategorized.isNotEmpty)
                    _UncategorizedRow(items: uncategorized),
                  for (final (c, spent, limit) in rows)
                    _CategoryRow(
                      category: c,
                      spent: spent,
                      limit: limit,
                      monthShare: now.day / daysInMonth,
                    ),
                ],
              ),
            ),
            const _RecurringCard(),
          ],
        ),
      ],
    );
  }
}

class _Overview extends StatelessWidget {
  const _Overview({
    required this.budget,
    required this.spent,
    required this.monthShare,
  });

  final int budget;
  final int spent;

  /// Share of the month gone, 0-1.
  final double monthShare;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (budget == 0) {
      return GlassCard(
        tint: OrdoColors.indigo,
        child: Row(
          children: [
            const IconTile(Icons.lightbulb_outline),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                'Toca una categoría para ver sus gastos, o "Tope" para ponerle '
                'un límite mensual. Al cerrar '
                'el mes dentro del presupuesto ganas 150 XP.',
                style: theme.textTheme.bodyMedium,
              ),
            ),
          ],
        ),
      );
    }
    final left = budget - spent;
    final pace = spent / budget;
    final color = pace > 1
        ? OrdoColors.expense
        : pace > monthShare + 0.1
        ? OrdoColors.warning
        : OrdoColors.income;
    return GlassCard(
      key: const Key('budget.overview'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      left >= 0 ? 'Te quedan' : 'Te pasaste por',
                      style: theme.textTheme.bodySmall,
                    ),
                    Text(
                      _money(Money(left.abs(), Currency.hnl)),
                      style: sora(28, FontWeight.w700).copyWith(color: color),
                    ),
                  ],
                ),
              ),
              Text(
                '${_money(Money(spent, Currency.hnl))} de '
                '${_money(Money(budget, Currency.hnl))}',
                style: theme.textTheme.bodySmall,
              ),
            ],
          ),
          const SizedBox(height: 12),
          _Bar(value: pace, marker: monthShare, color: color, height: 12),
          const SizedBox(height: 6),
          Text(
            pace > monthShare + 0.1 && pace <= 1
                ? 'Vas más rápido que el mes: cuida el ritmo.'
                : pace > 1
                ? 'Pasaste el presupuesto de este mes.'
                : 'Vas a buen ritmo.',
            style: theme.textTheme.bodySmall,
          ),
        ],
      ),
    );
  }
}

/// Progress bar with an optional marker (where the month is).
class _Bar extends StatelessWidget {
  const _Bar({
    required this.value,
    required this.color,
    this.marker,
    this.height = 8,
  });

  final double value;
  final double? marker;
  final Color color;
  final double height;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (_, c) => Stack(
      children: [
        Container(
          height: height,
          decoration: BoxDecoration(
            color: OrdoColors.glass,
            borderRadius: BorderRadius.circular(height),
          ),
        ),
        AnimatedContainer(
          duration: const Duration(milliseconds: 600),
          curve: Curves.easeOutCubic,
          height: height,
          width: c.maxWidth * value.clamp(0, 1),
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(height),
          ),
        ),
        if (marker case final m?)
          Positioned(
            left: (c.maxWidth * m.clamp(0, 1)) - 1,
            top: 0,
            bottom: 0,
            child: Container(width: 2, color: OrdoColors.text),
          ),
      ],
    ),
  );
}

class _CategoryRow extends ConsumerWidget {
  const _CategoryRow({
    required this.category,
    required this.spent,
    required this.limit,
    required this.monthShare,
  });

  final Category category;
  final int spent;
  final int? limit;
  final double monthShare;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final limit = this.limit;
    final pace = limit == null ? 0.0 : spent / limit;
    final color = limit == null
        ? OrdoColors.indigoLight
        : pace > 1
        ? OrdoColors.expense
        : pace > monthShare + 0.1
        ? OrdoColors.warning
        : OrdoColors.income;
    return InkWell(
      key: Key('budget.category.${category.name}'),
      borderRadius: BorderRadius.circular(12),
      onTap: () => unawaited(
        showDialog<void>(
          context: context,
          builder: (_) => _CategoryMovementsDialog(category: category),
        ),
      ),
      onLongPress: category.isDefault
          ? null
          : () => unawaited(_deleteCategory(context, ref, category)),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(categoryIcon(category.icon), size: 18, color: color),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    category.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: sora(14, FontWeight.w600),
                  ),
                ),
                const SizedBox(width: 8),
                // The amount keeps its size; the name gives way first.
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 170),
                  child: Text(
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.end,
                    limit == null
                        ? (spent == 0
                              ? 'Sin gastos'
                              : _money(Money(spent, Currency.hnl)))
                        : '${_money(Money(spent, Currency.hnl))} / '
                              '${_money(Money(limit, Currency.hnl))}',
                    style: theme.textTheme.bodySmall,
                  ),
                ),
                const SizedBox(width: 8),
                _LimitButton(
                  key: Key('budget.limit.${category.name}'),
                  hasLimit: limit != null,
                  onPressed: () =>
                      unawaited(_setBudget(context, ref, category, limit)),
                ),
              ],
            ),
            if (limit != null) ...[
              const SizedBox(height: 6),
              _Bar(value: pace, marker: monthShare, color: color),
            ],
          ],
        ),
      ),
    );
  }
}

class _UncategorizedRow extends StatelessWidget {
  const _UncategorizedRow({required this.items});

  final List<Transaction> items;

  @override
  Widget build(BuildContext context) {
    final total = items.fold(0, (a, t) => a + t.amount.minorUnits);
    return InkWell(
      key: const Key('budget.uncategorized'),
      borderRadius: BorderRadius.circular(12),
      onTap: () => unawaited(
        showDialog<void>(
          context: context,
          builder: (_) => const _CategoryMovementsDialog(),
        ),
      ),
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: OrdoColors.warning.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          children: [
            Icon(Icons.help_outline, color: OrdoColors.warning),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                '${items.length} '
                '${items.length == 1 ? 'gasto' : 'gastos'} sin categoría '
                '(${_money(Money(total, Currency.hnl))}). Toca para '
                'clasificarlos.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
            const Icon(Icons.chevron_right),
          ],
        ),
      ),
    );
  }
}

/// This month's spending in [category] (or without one when null), largest
/// first; tapping one opens it to edit it or change its category.
class _CategoryMovementsDialog extends ConsumerWidget {
  const _CategoryMovementsDialog({this.category});

  final Category? category;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final category = this.category;
    final accounts = ref.watch(accountsProvider).value ?? const <Account>[];
    final names = {for (final a in accounts) a.id: a.name};
    final items = [
      for (final t
          in ref.watch(thisMonthMovementsProvider).value ??
              const <Transaction>[])
        if (isCountedSpend(t) &&
            t.amount.currency == Currency.hnl &&
            t.categoryId == category?.id &&
            // Installment parts can't be edited one by one.
            (category != null || !t.id.contains('#')))
          t,
    ]..sort((a, b) => b.amount.minorUnits.compareTo(a.amount.minorUnits));
    final total = items.fold(0, (a, t) => a + t.amount.minorUnits);
    final limit = category == null
        ? null
        : ref.watch(budgetLimitsProvider)[category.id];
    final small = Theme.of(context).textTheme.bodySmall;
    return AlertDialog(
      key: const Key('budget.categoryMovements'),
      title: Row(
        children: [
          if (category != null) ...[
            Icon(categoryIcon(category.icon), color: OrdoColors.indigoLight),
            const SizedBox(width: 10),
          ],
          Expanded(child: Text(category?.name ?? 'Gastos sin categoría')),
        ],
      ),
      content: SizedBox(
        width: 520,
        height: 440,
        child: items.isEmpty
            ? Center(
                child: Text(
                  category == null
                      ? '¡Todo clasificado!'
                      : 'Sin gastos en esta categoría este mes.',
                ),
              )
            : ListView(
                children: [
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(
                      '${items.length} '
                      '${items.length == 1 ? 'gasto' : 'gastos'} este mes · '
                      '${_money(Money(total, Currency.hnl))}'
                      '${limit == null ? '' : ' de '
                                '${_money(Money(limit, Currency.hnl))}'}',
                      style: small,
                    ),
                  ),
                  for (final t in items)
                    InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: t.id.contains('#')
                          ? null
                          : () => unawaited(
                              showAddTransactionSheet(context, edit: t),
                            ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Row(
                          children: [
                            TransactionIcon(tx: t),
                            const SizedBox(width: 12),
                            Expanded(
                              child: TransactionText(
                                tx: t,
                                accountName: names[t.accountId],
                                dateFormat: 'd MMM',
                              ),
                            ),
                            TransactionAmount(tx: t),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
      ),
      actions: [
        if (category != null)
          OutlinedButton.icon(
            onPressed: () =>
                unawaited(_setBudget(context, ref, category, limit)),
            icon: const Icon(Icons.speed_outlined, size: 18),
            label: Text(limit == null ? 'Poner tope' : 'Editar tope'),
          ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Listo'),
        ),
      ],
    );
  }
}

/// Small pill on a category row that sets or edits its monthly limit.
class _LimitButton extends StatelessWidget {
  const _LimitButton({
    required this.hasLimit,
    required this.onPressed,
    super.key,
  });

  final bool hasLimit;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final icon = Icon(hasLimit ? Icons.edit_outlined : Icons.add, size: 14);
    final tip = hasLimit ? 'Editar tope mensual' : 'Poner tope mensual';
    // Phones: only the icon, so the amount keeps its room.
    if (MediaQuery.sizeOf(context).width < 600) {
      return IconButton.outlined(
        tooltip: tip,
        onPressed: onPressed,
        visualDensity: VisualDensity.compact,
        constraints: const BoxConstraints.tightFor(width: 30, height: 30),
        padding: EdgeInsets.zero,
        icon: icon,
      );
    }
    return Tooltip(
      message: tip,
      child: OutlinedButton.icon(
        onPressed: onPressed,
        style: OutlinedButton.styleFrom(
          visualDensity: VisualDensity.compact,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          minimumSize: const Size(0, 30),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          textStyle: Theme.of(context).textTheme.labelMedium,
        ),
        icon: icon,
        label: const Text('Tope'),
      ),
    );
  }
}

Future<void> _setBudget(
  BuildContext context,
  WidgetRef ref,
  Category category,
  int? current,
) async {
  final controller = TextEditingController(
    text: current == null ? '' : Money(current, Currency.hnl).toDecimalString(),
  );
  final result = await showDialog<(bool, Money?)>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text('Presupuesto de ${category.name}'),
      content: TextField(
        key: const Key('budget.amount'),
        controller: controller,
        autofocus: true,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        decoration: const InputDecoration(
          labelText: 'Tope mensual',
          prefixText: 'L ',
        ),
      ),
      actions: [
        if (current != null)
          TextButton(
            onPressed: () => Navigator.of(ctx).pop((true, null)),
            child: const Text('Quitar tope'),
          ),
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          key: const Key('budget.save'),
          onPressed: () {
            final m = parseAmount(controller.text, Currency.hnl);
            if (m != null) Navigator.of(ctx).pop((true, m));
          },
          child: const Text('Guardar'),
        ),
      ],
    ),
  );
  controller.dispose();
  if (result == null || !context.mounted) return;
  await runPlanning(
    context,
    () => ref
        .read(planningRepositoryProvider)
        .setBudget(category.id, 'HNL', result.$2?.minorUnits),
  );
}

Future<void> _addCategory(BuildContext context) => showDialog<void>(
  context: context,
  builder: (_) => const _CategoryDialog(),
);

Future<void> _deleteCategory(
  BuildContext context,
  WidgetRef ref,
  Category category,
) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text('¿Borrar la categoría ${category.name}?'),
      content: const Text(
        'Sus gastos quedan sin categoría y se quita su presupuesto.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(false),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(ctx).pop(true),
          child: const Text('Borrar'),
        ),
      ],
    ),
  );
  if (ok != true || !context.mounted) return;
  await runPlanning(context, () async {
    final repo = ref.read(planningRepositoryProvider);
    await repo.setBudget(category.id, 'HNL', null);
    await repo.remove('categories', category.id);
  });
}

class _CategoryDialog extends ConsumerStatefulWidget {
  const _CategoryDialog();

  @override
  ConsumerState<_CategoryDialog> createState() => _CategoryDialogState();
}

class _CategoryDialogState extends ConsumerState<_CategoryDialog> {
  final _name = TextEditingController();
  String _icon = 'tag';
  bool _saving = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    if (name.isEmpty || name.length > 40 || _saving) return;
    setState(() => _saving = true);
    final ok = await runPlanning(
      context,
      () => ref.read(planningRepositoryProvider).save('categories', {
        'id': uuidV4(),
        'user_id': ref.read(currentUserIdProvider),
        'name': name,
        'icon': _icon,
        'direction': 'expense',
      }),
    );
    if (!mounted) return;
    if (ok) {
      Navigator.of(context).pop();
    } else {
      setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Nueva categoría'),
    content: SizedBox(
      width: 400,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            key: const Key('category.name'),
            controller: _name,
            autofocus: true,
            maxLength: 40,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(labelText: 'Nombre'),
          ),
          const SizedBox(height: 8),
          IconPicker(value: _icon, onChanged: (i) => setState(() => _icon = i)),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('Cancelar'),
      ),
      FilledButton(
        key: const Key('category.save'),
        onPressed: _saving ? null : _save,
        child: const Text('Guardar'),
      ),
    ],
  );
}

/// Grid of [pickableIcons].
class IconPicker extends StatelessWidget {
  const IconPicker({required this.value, required this.onChanged, super.key});

  final String value;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 6,
    runSpacing: 6,
    children: [
      for (final key in pickableIcons)
        IconButton.filledTonal(
          isSelected: key == value,
          onPressed: () => onChanged(key),
          icon: Icon(categoryIcon(key), size: 20),
        ),
    ],
  );
}

// ---------------------------------------------------------------------------
// Recurring payments
// ---------------------------------------------------------------------------

class _RecurringCard extends ConsumerWidget {
  const _RecurringCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final list = ref.watch(recurringProvider).value ?? const [];
    final accounts = ref.watch(accountsProvider).value ?? const <Account>[];
    final names = {for (final a in accounts) a.id: a.name};
    final monthly = [
      for (final r in list)
        if (r.active && !r.isIncome && r.amount.currency == Currency.hnl)
          r.amount.minorUnits,
    ].fold(0, (a, b) => a + b);
    final now = DateTime.now();
    return GlassCard(
      key: const Key('budget.recurring'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CardHeader(
            'Pagos fijos',
            icon: Icons.autorenew,
            trailing: monthly == 0
                ? null
                : GlassPill(
                    child: Text('${_money(Money(monthly, Currency.hnl))}/mes'),
                  ),
          ),
          const SizedBox(height: 4),
          Text(
            'El día de cada pago aparece en Hoy como "Por revisar" para que '
            'lo confirmes.',
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: 8),
          if (list.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: Center(
                child: TextButton.icon(
                  onPressed: () => unawaited(_editRecurring(context, null)),
                  icon: const Icon(Icons.add),
                  label: const Text(
                    'Agrega tu primer pago fijo (Netflix, luz, cuota…)',
                  ),
                ),
              ),
            ),
          for (final r in list)
            InkWell(
              key: Key('recurring.${r.name}'),
              borderRadius: BorderRadius.circular(12),
              onTap: () => unawaited(_editRecurring(context, r)),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
                child: Row(
                  children: [
                    IconTile(
                      r.isIncome ? Icons.south_west : Icons.autorenew,
                      color: !r.active
                          ? OrdoColors.textFaint
                          : r.isIncome
                          ? OrdoColors.income
                          : OrdoColors.warning,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(r.name, style: sora(14, FontWeight.w600)),
                          Text(
                            [
                              'El ${r.dayOfMonth} de cada mes',
                              ?names[r.accountId],
                              if (!r.active) 'Pausado',
                            ].join(' · '),
                            style: theme.textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          '${r.isIncome ? '+' : ''}${_money(r.amount)}',
                          style: sora(14, FontWeight.w700),
                        ),
                        if (r.active)
                          Text(
                            DateFormat(
                              "d 'de' MMM",
                              'es',
                            ).format(r.nextDue(now)),
                            style: theme.textTheme.bodySmall,
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

Future<void> _editRecurring(BuildContext context, RecurringPayment? r) =>
    showDialog<void>(
      context: context,
      builder: (_) => _RecurringDialog(existing: r),
    );

class _RecurringDialog extends ConsumerStatefulWidget {
  const _RecurringDialog({this.existing});

  final RecurringPayment? existing;

  @override
  ConsumerState<_RecurringDialog> createState() => _RecurringDialogState();
}

class _RecurringDialogState extends ConsumerState<_RecurringDialog> {
  late final _name = TextEditingController(text: widget.existing?.name);
  late final _amount = TextEditingController(
    text: widget.existing?.amount.toDecimalString(),
  );
  late bool _income = widget.existing?.isIncome ?? false;
  late int _day = widget.existing?.dayOfMonth ?? DateTime.now().day;
  late String? _accountId = widget.existing?.accountId;
  late String? _categoryId = widget.existing?.categoryId;
  late bool _active = widget.existing?.active ?? true;
  String? _error;
  bool _saving = false;

  @override
  void dispose() {
    _name.dispose();
    _amount.dispose();
    super.dispose();
  }

  Future<void> _save(List<Account> accounts) async {
    final name = _name.text.trim();
    final account = accounts.where((a) => a.id == _accountId).firstOrNull;
    final currency = account?.currency ?? Currency.hnl;
    final amount = parseAmount(_amount.text, currency);
    if (name.isEmpty || name.length > 60) {
      setState(() => _error = 'Ponle un nombre');
      return;
    }
    if (amount == null) {
      setState(() => _error = 'Monto no válido');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    final ok = await runPlanning(
      context,
      () => ref.read(planningRepositoryProvider).save('recurring_payments', {
        'id': widget.existing?.id ?? uuidV4(),
        'user_id': ref.read(currentUserIdProvider),
        'name': name,
        'direction': _income ? 'income' : 'expense',
        'amount_minor': amount.minorUnits,
        'currency': currency.code,
        'account_id': _accountId,
        'category_id': _income ? null : _categoryId,
        'day_of_month': _day,
        'active': _active,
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
      () =>
          ref.read(planningRepositoryProvider).remove('recurring_payments', id),
    );
    if (ok && mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final accounts = [
      for (final a in ref.watch(accountsProvider).value ?? const <Account>[])
        if (a.kind != AccountKind.loan) a,
    ];
    final categories = ref.watch(categoriesProvider).value ?? const [];
    return AlertDialog(
      title: Text(
        widget.existing == null ? 'Nuevo pago fijo' : 'Editar pago fijo',
      ),
      content: SizedBox(
        width: 440,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SegmentedButton<bool>(
                segments: const [
                  ButtonSegment(value: false, label: Text('Gasto')),
                  ButtonSegment(value: true, label: Text('Ingreso')),
                ],
                selected: {_income},
                onSelectionChanged: (s) => setState(() => _income = s.single),
              ),
              const SizedBox(height: 12),
              TextField(
                key: const Key('recurring.name'),
                controller: _name,
                autofocus: widget.existing == null,
                maxLength: 60,
                textCapitalization: TextCapitalization.sentences,
                decoration: InputDecoration(
                  labelText: _income
                      ? 'Nombre (ej. Salario)'
                      : 'Nombre (ej. Netflix)',
                ),
              ),
              TextField(
                key: const Key('recurring.amount'),
                controller: _amount,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: const InputDecoration(labelText: 'Monto'),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<int>(
                initialValue: _day,
                menuMaxHeight: 320,
                decoration: const InputDecoration(labelText: 'Día del mes'),
                items: [
                  for (var d = 1; d <= 31; d++)
                    DropdownMenuItem(value: d, child: Text('El $d')),
                ],
                onChanged: (d) => setState(() => _day = d ?? _day),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String?>(
                initialValue: accounts.any((a) => a.id == _accountId)
                    ? _accountId
                    : null,
                decoration: const InputDecoration(labelText: 'Cuenta'),
                items: [
                  const DropdownMenuItem(child: Text('Sin especificar')),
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
              if (!_income && categories.isNotEmpty) ...[
                const SizedBox(height: 12),
                DropdownButtonFormField<String?>(
                  initialValue: categories.any((c) => c.id == _categoryId)
                      ? _categoryId
                      : null,
                  decoration: const InputDecoration(labelText: 'Categoría'),
                  items: [
                    const DropdownMenuItem(child: Text('Sin categoría')),
                    for (final c in categories)
                      DropdownMenuItem(value: c.id, child: Text(c.name)),
                  ],
                  onChanged: (v) => setState(() => _categoryId = v),
                ),
              ],
              if (widget.existing != null)
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Activo'),
                  value: _active,
                  onChanged: (v) => setState(() => _active = v),
                ),
              if (_error != null) ...[
                const SizedBox(height: 8),
                Text(
                  _error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        if (widget.existing != null)
          TextButton(
            onPressed: _saving ? null : _delete,
            child: const Text('Borrar'),
          ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          key: const Key('recurring.save'),
          onPressed: _saving ? null : () => _save(accounts),
          child: const Text('Guardar'),
        ),
      ],
    );
  }
}
