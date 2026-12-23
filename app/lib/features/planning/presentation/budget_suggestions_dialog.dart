import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ordo/app/privacy.dart';
import 'package:ordo/app/theme.dart';
import 'package:ordo/core/data/data_providers.dart';
import 'package:ordo/core/money/money.dart';
import 'package:ordo/features/finance/presentation/add_transaction_sheet.dart';
import 'package:ordo/features/finance/presentation/finance_providers.dart';
import 'package:ordo/features/planning/domain/planning.dart';
import 'package:ordo/features/planning/presentation/budget_page.dart';
import 'package:ordo/features/planning/presentation/planning_providers.dart';

String _money(BuildContext context, int minor) =>
    moneyText(context, Money(minor, Currency.hnl));

/// Proposes a budget for every category from the monthly income; nothing is
/// saved until the user accepts.
Future<void> showBudgetSuggestions(BuildContext context) => showDialog<void>(
  context: context,
  builder: (_) => const _WhenLoaded(),
);

/// Waits for what the suggestions are made from: the salary, the loans and
/// the spending. What fails to load is left out.
class _WhenLoaded extends ConsumerWidget {
  const _WhenLoaded();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final loading = [
      ref.watch(categoriesProvider),
      ref.watch(budgetsProvider),
      ref.watch(recurringProvider),
      ref.watch(accountsProvider),
      ref.watch(thisMonthMovementsProvider),
      ref.watch(lastMonthMovementsProvider),
    ].any((v) => !v.hasValue && !v.hasError);
    return loading
        ? const Center(child: CircularProgressIndicator())
        : const _BudgetSuggestionsDialog();
  }
}

class _BudgetSuggestionsDialog extends ConsumerStatefulWidget {
  const _BudgetSuggestionsDialog();

  @override
  ConsumerState<_BudgetSuggestionsDialog> createState() =>
      _BudgetSuggestionsDialogState();
}

class _BudgetSuggestionsDialogState
    extends ConsumerState<_BudgetSuggestionsDialog> {
  final _income = TextEditingController();
  final _amounts = <String, TextEditingController>{};
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final income = ref.read(fixedIncomeProvider);
    if (income > 0) _income.text = _plain(income);
    _suggest();
  }

  @override
  void dispose() {
    _income.dispose();
    for (final c in _amounts.values) {
      c.dispose();
    }
    super.dispose();
  }

  /// Without ".00", so it fits on a phone.
  static String _plain(int minor) => Money(
    minor,
    Currency.hnl,
  ).toDecimalString().replaceFirst(RegExp(r'\.00$'), '');

  int get _incomeMinor =>
      parseAmount(_income.text, Currency.hnl)?.minorUnits ?? 0;

  /// Fills every amount from the income, over what was typed.
  void _suggest() {
    final suggested = ref.read(suggestedBudgetsProvider(_incomeMinor));
    final categories = ref.read(categoriesProvider).value ?? const <Category>[];
    for (final c in categories.budgetable(ref.read(budgetLimitsProvider))) {
      final v = suggested[c.id];
      (_amounts[c.id] ??= TextEditingController()).text = v == null
          ? ''
          : _plain(v);
    }
  }

  int? _amount(String id) =>
      parseAmount(_amounts[id]?.text ?? '', Currency.hnl)?.minorUnits;

  /// Something typed that is not an amount.
  bool _invalid(String id) =>
      (_amounts[id]?.text.trim().isNotEmpty ?? false) && _amount(id) == null;

  Future<void> _save() async {
    if (_saving) return;
    setState(() => _saving = true);
    final repo = ref.read(planningRepositoryProvider);
    final current = ref.read(budgetLimitsProvider);
    final ok = await runPlanning(context, () async {
      for (final id in _amounts.keys) {
        final v = _amount(id);
        if (v != current[id]) await repo.setBudget(id, 'HNL', v);
      }
    });
    if (!mounted) return;
    if (ok) {
      Navigator.of(context).pop();
    } else {
      setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final narrow = MediaQuery.sizeOf(context).width < 600;
    final small = Theme.of(context).textTheme.bodySmall;
    final typical = ref.watch(typicalSpendProvider);
    final categories = [
      for (final c in ref.watch(categoriesProvider).value ?? const <Category>[])
        if (_amounts.containsKey(c.id)) c,
    ];
    final total = [
      for (final c in categories) _amount(c.id) ?? 0,
    ].fold(0, (a, b) => a + b);
    final income = _incomeMinor;
    final left = income - total;
    // The keyboard leaves no room to keep it in sight.
    final writing = MediaQuery.viewInsetsOf(context).bottom > 0;
    final summary = Text(
      income == 0
          ? 'Escribe tu ingreso para calcular los topes.'
          : left >= 0
          ? 'Topes: ${_money(context, total)}. Te quedan '
                '${_money(context, left)} al mes para ahorrar.'
          : 'Topes: ${_money(context, total)}. Pasan tu ingreso por '
                '${_money(context, -left)}.',
      key: const Key('budget.suggestedTotal'),
      style: small?.copyWith(
        color: income > 0 && left < 0 ? OrdoColors.expense : null,
      ),
    );
    return AlertDialog(
      key: const Key('budget.suggestions'),
      title: const Text('Topes sugeridos'),
      content: SizedBox(
        width: 520,
        height: 520,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: ListView(
                children: [
                  TextField(
                    key: const Key('budget.income'),
                    controller: _income,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: const InputDecoration(
                      labelText: 'Tu ingreso mensual',
                      prefixText: 'L ',
                    ),
                    onChanged: (_) => setState(_suggest),
                  ),
                  if (writing) ...[const SizedBox(height: 10), summary],
                  const SizedBox(height: 6),
                  for (final c in categories)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Row(
                        children: [
                          Icon(
                            categoryIcon(c.icon),
                            size: 20,
                            color: OrdoColors.accent,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(c.name, style: sora(14, FontWeight.w600)),
                                Text(
                                  switch (typical[c.id]) {
                                    final v? => 'Gastas ${_money(context, v)}',
                                    null => 'Sin gastos',
                                  },
                                  style: small,
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          SizedBox(
                            width: narrow ? 120 : 130,
                            child: TextField(
                              key: Key('budget.suggested.${c.name}'),
                              controller: _amounts[c.id],
                              textAlign: TextAlign.end,
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                    decimal: true,
                                  ),
                              decoration: InputDecoration(
                                isDense: true,
                                prefixText: 'L ',
                                hintText: 'Sin tope',
                                error: _invalid(c.id)
                                    ? const SizedBox.shrink()
                                    : null,
                              ),
                              onChanged: (_) => setState(() {}),
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
            if (!writing) ...[const SizedBox(height: 10), summary],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          key: const Key('budget.applySuggested'),
          onPressed:
              _saving || total == 0 || categories.any((c) => _invalid(c.id))
              ? null
              : _save,
          child: Text(_saving ? 'Guardando…' : 'Poner estos topes'),
        ),
      ],
    );
  }
}
