import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:ordo/app/privacy.dart';
import 'package:ordo/app/theme.dart';
import 'package:ordo/app/ui/glass.dart';
import 'package:ordo/app/ui/motion.dart';
import 'package:ordo/app/ui/page.dart';
import 'package:ordo/app/ui/states.dart';
import 'package:ordo/core/data/data_providers.dart';
import 'package:ordo/core/money/money.dart';
import 'package:ordo/core/util/dates.dart';
import 'package:ordo/core/util/uuid.dart';
import 'package:ordo/features/auth/domain/session_status.dart';
import 'package:ordo/features/finance/domain/entities/account.dart';
import 'package:ordo/features/finance/domain/entities/transaction.dart';
import 'package:ordo/features/finance/presentation/add_transaction_sheet.dart';
import 'package:ordo/features/finance/presentation/finance_providers.dart';
import 'package:ordo/features/finance/presentation/transaction_tile.dart';
import 'package:ordo/features/planning/domain/category_budget.dart';
import 'package:ordo/features/planning/domain/planning.dart';
import 'package:ordo/features/planning/domain/planning_logic.dart';
import 'package:ordo/features/planning/domain/planning_repository.dart';
import 'package:ordo/features/planning/presentation/budget_suggestions_dialog.dart';
import 'package:ordo/features/planning/presentation/month_close_text.dart';
import 'package:ordo/features/planning/presentation/planning_providers.dart';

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

/// Views of the "Plan" section.
const List<(String, String)> planTabs = [
  (AppRoutes.budget, 'Presupuesto'),
  (AppRoutes.recurring, 'Pagos fijos'),
  (AppRoutes.goals, 'Metas'),
];

/// Budgets are always in lempiras.
String _lempiras(BuildContext context, int minor) =>
    moneyText(context, Money(minor, Currency.hnl));

/// This month's spending by category against each budget.
class BudgetPage extends ConsumerWidget {
  const BudgetPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final movements = ref.watch(thisMonthMovementsProvider);
    final txs = movements.value ?? const [];
    final categories = ref.watch(categoriesProvider).value ?? const [];
    final limits = ref.watch(budgetLimitsProvider);
    final spend = spendByCategory(txs, Currency.hnl);
    final months = ref.watch(moneyMonthsProvider);
    final month = months.current;

    final rows = categoryBudgets(
      categories: categories,
      limits: limits,
      spend: spend,
    );
    final open = ref.watch(openCategoriesProvider);
    final monthShare = (daysBetween(month.from, months.today) + 1) / month.days;
    final uncategorized = [
      for (final t in txs)
        if (isCountedSpend(t) &&
            t.categoryId == null &&
            t.amount.currency == Currency.hnl &&
            !t.id.contains('#'))
          t,
    ];
    final totalBudget = rows.fold(0, (sum, r) => sum + (r.limit ?? 0));
    final spentBudgeted = rows.fold(0, (sum, r) => sum + r.covered);

    return ShellPage(
      title: 'Plan',
      amounts: true,
      tabs: planTabs,
      current: AppRoutes.budget,
      action: PageAction(
        key: const Key('budget.addCategory'),
        label: 'Categoría',
        icon: Icons.add,
        onPressed: () => unawaited(_addCategory(context)),
      ),
      children: [
        if (movements.hasError)
          StateView.error(
            title: 'No se pudo cargar tu presupuesto',
            onRetry: () => ref.invalidate(thisMonthMovementsProvider),
          )
        else if (!movements.hasValue)
          const SkeletonList(rows: 6)
        else ...[
          _Overview(
            budget: totalBudget,
            spent: spentBudgeted,
            monthShare: monthShare,
          ),
          const SizedBox(height: OrdoSpace.md),
          if (uncategorized.isNotEmpty) _UncategorizedRow(items: uncategorized),
          CardHeader(
            'Gasto de ${closeMonthName(month.month)} por categoría',
            trailing: TextButton.icon(
              key: const Key('budget.suggest'),
              onPressed: () => unawaited(showBudgetSuggestions(context)),
              icon: const Icon(Icons.auto_awesome_outlined, size: 18),
              label: const Text('Sugerir topes'),
            ),
          ),
          if (month.paid)
            Text(
              'Desde tu salario del '
              '${DateFormat("d 'de' MMMM", 'es').format(month.from)}. '
              'El mes se cierra cuando registres el próximo.',
              key: const Key('budget.since'),
              style: Theme.of(context).textTheme.bodySmall,
            ),
          const SizedBox(height: 8),
          RowGroup(
            key: const Key('budget.categories'),
            children: [
              for (final r in rows) ...[
                _CategoryRow(row: r, monthShare: monthShare),
                if (r.parts.isNotEmpty && open.contains(r.category.id)) ...[
                  for (final p in r.parts)
                    Padding(
                      padding: const EdgeInsets.only(left: 24),
                      child: _CategoryRow(row: p, monthShare: monthShare),
                    ),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Padding(
                      padding: const EdgeInsets.only(left: 40),
                      child: TextButton.icon(
                        key: Key('budget.addPart.${r.category.name}'),
                        onPressed: () => unawaited(
                          _addCategory(context, parent: r.category),
                        ),
                        icon: const Icon(Icons.add, size: 18),
                        label: const Text('Agregar subcategoría'),
                      ),
                    ),
                  ),
                ],
              ],
            ],
          ),
        ],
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
        tint: OrdoColors.accent,
        child: Row(
          children: [
            const IconTile(Icons.lightbulb_outline),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                'Toca "Sugerir topes" y Ordo propone un límite mensual para '
                'cada categoría según tu ingreso. Al cerrar el mes dentro del '
                'presupuesto ganas 150 XP.',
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
          Text(
            left >= 0 ? 'Te quedan' : 'Te pasaste por',
            style: theme.textTheme.bodySmall,
          ),
          SizedBox(
            width: double.infinity,
            // In two lines when they don't fit in one.
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.end,
              spacing: 12,
              children: [
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    _lempiras(context, left.abs()),
                    style: sora(
                      28,
                      FontWeight.w600,
                    ).copyWith(color: left < 0 ? color : null),
                  ),
                ),
                Text(
                  '${_lempiras(context, spent)} de '
                  '${_lempiras(context, budget)}',
                  style: theme.textTheme.bodySmall,
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          _Bar(value: pace, marker: monthShare, color: color, height: 10),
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
    this.height = 6,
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
          duration: motion(context, 600),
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
  const _CategoryRow({required this.row, required this.monthShare});

  final CategoryBudget row;
  final double monthShare;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final CategoryBudget(:category, :spent, :limit, :parts) = row;
    final open = ref.watch(openCategoriesProvider).contains(category.id);
    final pace = limit == null ? 0.0 : spent / limit;
    final color = limit == null
        ? OrdoColors.accent
        : pace > 1
        ? OrdoColors.expense
        : pace > monthShare + 0.1
        ? OrdoColors.warning
        : OrdoColors.income;
    return InkWell(
      key: Key('budget.category.${category.name}'),
      borderRadius: BorderRadius.circular(OrdoRadius.sm),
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
                // Same room without subcategories, so the names line up.
                SizedBox.square(
                  dimension: 32,
                  child: parts.isEmpty
                      ? null
                      : IconButton(
                          key: Key('budget.open.${category.name}'),
                          tooltip: open
                              ? 'Ocultar subcategorías'
                              : 'Ver subcategorías',
                          padding: EdgeInsets.zero,
                          onPressed: () => ref
                              .read(openCategoriesProvider.notifier)
                              .toggle(category.id),
                          icon: AnimatedRotation(
                            turns: open ? 0.25 : 0,
                            duration: motion(context, 200),
                            child: const Icon(Icons.chevron_right, size: 22),
                          ),
                        ),
                ),
                const SizedBox(width: 4),
                Icon(
                  categoryIcon(category.icon),
                  size: 20,
                  color: OrdoColors.accent,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(category.name, style: sora(14, FontWeight.w600)),
                      Text(
                        limit == null
                            ? (spent == 0
                                  ? 'Sin gastos'
                                  : moneyText(
                                      context,
                                      Money(spent, Currency.hnl),
                                    ))
                            : '${_lempiras(context, spent)} de '
                                  '${_lempiras(context, limit)}',
                        style: theme.textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                // Without its own limit it adds up its subcategories'.
                if (parts.isEmpty || row.hasOwnLimit) ...[
                  const SizedBox(width: 8),
                  _LimitButton(
                    key: Key('budget.limit.${category.name}'),
                    hasLimit: limit != null,
                    onPressed: () =>
                        unawaited(_setBudget(context, ref, category, limit)),
                  ),
                ],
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
      borderRadius: BorderRadius.circular(OrdoRadius.sm),
      onTap: () => unawaited(
        showDialog<void>(
          context: context,
          builder: (_) => const _CategoryMovementsDialog(),
        ),
      ),
      child: Container(
        margin: const EdgeInsets.only(bottom: OrdoSpace.md),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: OrdoColors.warning.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(OrdoRadius.sm),
        ),
        child: Row(
          children: [
            Icon(Icons.help_outline, color: OrdoColors.warning),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                '${items.length} '
                '${items.length == 1 ? 'gasto' : 'gastos'} sin categoría '
                '(${_lempiras(context, total)}). Toca para '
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
    final parts = category == null
        ? const <Category>[]
        : (ref.watch(categoriesProvider).value ?? const <Category>[]).partsOf(
            category,
          );
    final ids = {category?.id, for (final p in parts) p.id};
    final accounts = ref.watch(accountsProvider).value ?? const <Account>[];
    final names = {for (final a in accounts) a.id: a.name};
    final items = [
      for (final t
          in ref.watch(thisMonthMovementsProvider).value ??
              const <Transaction>[])
        if (isCountedSpend(t) &&
            t.amount.currency == Currency.hnl &&
            ids.contains(t.categoryId) &&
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
            Icon(categoryIcon(category.icon), color: OrdoColors.accent),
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
                      '${_lempiras(context, total)}'
                      '${limit == null ? '' : ' de '
                                '${_lempiras(context, limit)}'}',
                      style: small,
                    ),
                  ),
                  for (final t in items)
                    InkWell(
                      borderRadius: BorderRadius.circular(OrdoRadius.sm),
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
        if (category != null && category.parentId == null)
          TextButton.icon(
            key: const Key('budget.addPart'),
            onPressed: () => unawaited(_addCategory(context, parent: category)),
            icon: const Icon(Icons.add, size: 18),
            label: const Text('Subcategoría'),
          ),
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
      scrollable: true,
      title: Text('Presupuesto de ${category.name}'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            key: const Key('budget.amount'),
            controller: controller,
            autofocus: true,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(
              labelText: 'Tope mensual',
              prefixText: 'L ',
            ),
          ),
          if (current != null) ...[
            const SizedBox(height: 8),
            TextButton(
              onPressed: () => Navigator.of(ctx).pop((true, null)),
              child: const Text('Quitar tope'),
            ),
          ],
        ],
      ),
      actions: [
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

/// Creates a category, inside [parent] when given.
Future<void> _addCategory(BuildContext context, {Category? parent}) =>
    showDialog<void>(
      context: context,
      builder: (_) => _CategoryDialog(parent: parent),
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
  const _CategoryDialog({this.parent});

  final Category? parent;

  @override
  ConsumerState<_CategoryDialog> createState() => _CategoryDialogState();
}

class _CategoryDialogState extends ConsumerState<_CategoryDialog> {
  final _name = TextEditingController();
  late String _icon = widget.parent?.icon ?? 'tag';
  late String? _parentId = widget.parent?.id;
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
        'parent_id': _parentId,
      }),
    );
    if (!mounted) return;
    if (ok) {
      if (_parentId case final id?) {
        ref.read(openCategoriesProvider.notifier).open(id);
      }
      Navigator.of(context).pop();
    } else {
      setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    // Shorter than its fields with the keyboard open.
    scrollable: true,
    title: Text(
      _parentId == null ? 'Nueva categoría' : 'Nueva subcategoría',
    ),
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
            decoration: const InputDecoration(
              counterText: '',
              labelText: 'Nombre',
            ),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String?>(
            key: const Key('category.parent'),
            isExpanded: true,
            menuMaxHeight: 320,
            initialValue: _parentId,
            decoration: const InputDecoration(labelText: 'Dentro de'),
            items: [
              const DropdownMenuItem(child: Text('Ninguna, es principal')),
              for (final c
                  in (ref.watch(categoriesProvider).value ?? const <Category>[])
                      .main)
                DropdownMenuItem(value: c.id, child: Text(c.name)),
            ],
            onChanged: (id) => setState(() => _parentId = id),
          ),
          const SizedBox(height: 12),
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
  const IconPicker({
    required this.value,
    required this.onChanged,
    this.icons = pickableIcons,
    super.key,
  });

  final List<String> icons;
  final String value;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 6,
    runSpacing: 6,
    children: [
      for (final key in icons)
        IconButton(
          isSelected: key == value,
          style: IconButton.styleFrom(
            backgroundColor: key == value
                ? OrdoColors.accent
                : OrdoColors.glass,
            foregroundColor: key == value
                ? OrdoColors.onAccent
                : OrdoColors.textMuted,
          ),
          onPressed: () => onChanged(key),
          icon: Icon(categoryIcon(key), size: 20),
        ),
    ],
  );
}

// ---------------------------------------------------------------------------
// Recurring payments
// ---------------------------------------------------------------------------
