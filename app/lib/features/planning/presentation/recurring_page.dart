import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:ordo/app/privacy.dart';
import 'package:ordo/app/theme.dart';
import 'package:ordo/app/ui/glass.dart';
import 'package:ordo/app/ui/page.dart';
import 'package:ordo/app/ui/segmented_tabs.dart';
import 'package:ordo/app/ui/states.dart';
import 'package:ordo/core/data/data_providers.dart';
import 'package:ordo/core/money/money.dart';
import 'package:ordo/core/util/uuid.dart';
import 'package:ordo/features/auth/domain/session_status.dart';
import 'package:ordo/features/finance/domain/entities/account.dart';
import 'package:ordo/features/finance/presentation/add_transaction_sheet.dart';
import 'package:ordo/features/finance/presentation/finance_providers.dart';
import 'package:ordo/features/planning/domain/planning.dart';
import 'package:ordo/features/planning/presentation/budget_page.dart';
import 'package:ordo/features/planning/presentation/planning_providers.dart';

/// Payments and incomes that repeat every month.
class RecurringPage extends ConsumerWidget {
  const RecurringPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final recurring = ref.watch(recurringProvider);
    final accounts = ref.watch(accountsProvider).value ?? const <Account>[];
    final names = {for (final a in accounts) a.id: a.name};
    return ShellPage(
      title: 'Plan',
      amounts: true,
      tabs: planTabs,
      current: AppRoutes.recurring,
      action: PageAction(
        key: const Key('budget.addRecurring'),
        label: 'Pago fijo',
        icon: Icons.add,
        onPressed: () => unawaited(_editRecurring(context, null)),
      ),
      children: recurring.when(
        loading: () => [const SkeletonList()],
        error: (_, _) => [
          StateView.error(
            title: 'No se pudieron cargar tus pagos fijos',
            onRetry: () => ref.invalidate(recurringProvider),
          ),
        ],
        data: (list) => list.isEmpty
            ? [
                StateView.empty(
                  icon: Icons.autorenew,
                  title: 'Aún no tienes pagos fijos',
                  detail:
                      'Agrega Netflix, la luz o una cuota y no se te pasan.',
                  actionLabel: 'Agregar pago fijo',
                  onAction: () => unawaited(_editRecurring(context, null)),
                ),
              ]
            : [
                _Summary(list: list),
                const SizedBox(height: OrdoSpace.sm),
                RowGroup(
                  key: const Key('budget.recurring'),
                  children: [
                    for (final r in list)
                      _RecurringRow(payment: r, account: names[r.accountId]),
                  ],
                ),
              ],
      ),
    );
  }
}

class _Summary extends StatelessWidget {
  const _Summary({required this.list});

  final List<RecurringPayment> list;

  @override
  Widget build(BuildContext context) {
    final small = Theme.of(context).textTheme.bodySmall;
    final monthly = [
      for (final r in list)
        if (r.active && !r.isIncome && r.amount.currency == Currency.hnl)
          r.amount.minorUnits,
    ].fold(0, (a, b) => a + b);
    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Pagas cada mes', style: small),
          Text(
            moneyText(context, Money(monthly, Currency.hnl)),
            style: sora(28, FontWeight.w600),
          ),
          const SizedBox(height: 4),
          Text(
            'El día de cada pago aparece en Pendientes para que lo confirmes.',
            style: small,
          ),
        ],
      ),
    );
  }
}

class _RecurringRow extends StatelessWidget {
  const _RecurringRow({required this.payment, this.account});

  final RecurringPayment payment;
  final String? account;

  @override
  Widget build(BuildContext context) {
    final r = payment;
    return ListRow(
      key: Key('recurring.${r.name}'),
      onTap: () => unawaited(_editRecurring(context, r)),
      leading: IconTile(
        r.isIncome ? Icons.south_west : Icons.autorenew,
        color: !r.active
            ? OrdoColors.textFaint
            : r.isIncome
            ? OrdoColors.income
            : null,
      ),
      title: r.name,
      subtitle: [
        'El ${r.dayOfMonth} de cada mes',
        ?account,
        if (!r.active) 'Pausado',
      ].join(' · '),
      trailing: Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Text(
            '${r.isIncome ? '+' : ''}${moneyText(context, r.amount)}',
            style: sora(
              14,
              FontWeight.w600,
            ).copyWith(color: r.isIncome ? OrdoColors.income : null),
          ),
          if (r.active)
            Text(
              DateFormat("d 'de' MMM", 'es').format(r.nextDue(DateTime.now())),
              style: Theme.of(context).textTheme.bodySmall,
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

/// Adds a fixed payment that starts from [draft], whose id is not used.
Future<void> showRecurringDialog(
  BuildContext context, {
  required RecurringPayment draft,
}) => showDialog<void>(
  context: context,
  builder: (_) => _RecurringDialog(draft: draft),
);

class _RecurringDialog extends ConsumerStatefulWidget {
  const _RecurringDialog({this.existing, this.draft});

  final RecurringPayment? existing;

  /// What a new one starts with.
  final RecurringPayment? draft;

  RecurringPayment? get start => existing ?? draft;

  @override
  ConsumerState<_RecurringDialog> createState() => _RecurringDialogState();
}

class _RecurringDialogState extends ConsumerState<_RecurringDialog> {
  late final _name = TextEditingController(text: widget.start?.name);
  late final _amount = TextEditingController(
    text: widget.start?.amount.toDecimalString(),
  );
  late bool _income = widget.start?.isIncome ?? false;
  late int _day = widget.start?.dayOfMonth ?? DateTime.now().day;
  late String? _accountId = widget.start?.accountId;
  late String? _categoryId = widget.start?.categoryId;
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
    final categories =
        (ref.watch(categoriesProvider).value ?? const <Category>[]).nested;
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
              SegmentedTabs<bool>(
                maxWidth: double.infinity,
                options: const [(false, 'Gasto'), (true, 'Ingreso')],
                selected: _income,
                onSelected: (v) => setState(() => _income = v),
              ),
              const SizedBox(height: 12),
              TextField(
                key: const Key('recurring.name'),
                controller: _name,
                autofocus: widget.existing == null,
                maxLength: 60,
                textCapitalization: TextCapitalization.sentences,
                decoration: InputDecoration(
                  counterText: '',
                  labelText: _income
                      ? 'Nombre (ej. Salario)'
                      : 'Nombre (ej. Netflix)',
                ),
              ),
              const SizedBox(height: 12),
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
                isExpanded: true,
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
                isExpanded: true,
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
                  isExpanded: true,
                  initialValue: categories.any((c) => c.id == _categoryId)
                      ? _categoryId
                      : null,
                  decoration: const InputDecoration(labelText: 'Categoría'),
                  items: [
                    const DropdownMenuItem(child: Text('Sin categoría')),
                    for (final c in categories)
                      DropdownMenuItem(
                        value: c.id,
                        child: Padding(
                          padding: EdgeInsets.only(
                            left: c.parentId == null ? 0 : 16,
                          ),
                          child: Text(c.name),
                        ),
                      ),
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
              if (widget.existing != null) ...[
                const SizedBox(height: 8),
                TextButton(
                  onPressed: _saving ? null : _delete,
                  child: const Text('Borrar pago fijo'),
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
          key: const Key('recurring.save'),
          onPressed: _saving ? null : () => _save(accounts),
          child: const Text('Guardar'),
        ),
      ],
    );
  }
}
