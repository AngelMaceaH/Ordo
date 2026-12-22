import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:ordo/app/theme.dart';
import 'package:ordo/app/ui/glass.dart';
import 'package:ordo/app/ui/page.dart';
import 'package:ordo/app/ui/stat_tile.dart';
import 'package:ordo/core/data/data_providers.dart';
import 'package:ordo/core/money/money.dart';
import 'package:ordo/core/util/uuid.dart';
import 'package:ordo/features/auth/presentation/session_providers.dart';
import 'package:ordo/features/finance/domain/entities/account.dart';
import 'package:ordo/features/finance/domain/entities/transaction.dart';
import 'package:ordo/features/finance/domain/movement_filter.dart';
import 'package:ordo/features/finance/domain/personal_loans.dart';
import 'package:ordo/features/finance/presentation/add_transaction_sheet.dart';
import 'package:ordo/features/finance/presentation/finance_providers.dart';
import 'package:ordo/features/finance/presentation/transaction_tile.dart';
import 'package:url_launcher/url_launcher.dart';

const String _moneyLocale = 'es_419';

/// Name of the movement that records a debt from before the user started
/// tracking it.
const String previousDebtName = 'Deuda anterior';

/// The people who owe the user money: what each one owes, what they have
/// paid back, and the history with them.
class LoansPage extends ConsumerWidget {
  const LoansPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final loans = ref.watch(personalLoansProvider);
    return ShellPage(
      title: 'Préstamos',
      subtitle: 'Quién te debe, cuánto te ha pagado y cuánto falta.',
      action: PageAction(
        key: const Key('loans.add'),
        label: 'Agregar deuda',
        icon: Icons.person_add_alt_1,
        onPressed: () => unawaited(_addDebt(context)),
      ),
      children: [
        loans.when(
          loading: () => const GlassCard(
            child: Center(child: CircularProgressIndicator()),
          ),
          error: (_, _) =>
              const GlassCard(child: Text('No se pudieron cargar.')),
          data: (list) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _Totals(loans: list),
              const SizedBox(height: 16),
              if (list.isEmpty)
                GlassCard(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 20),
                    child: Text(
                      'Nadie te debe por ahora.\nUsa "Agregar deuda" para '
                      'anotar lo que te deben, o marca un gasto como préstamo.',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                  ),
                )
              else
                ResponsiveColumns(
                  minWidth: 420,
                  weights: [for (final l in list) 2.0 + l.movements.length],
                  items: [for (final l in list) _PersonCard(loan: l)],
                ),
            ],
          ),
        ),
      ],
    );
  }
}

Future<void> _addDebt(BuildContext context) => showDialog<void>(
  context: context,
  builder: (_) => const _AddDebtDialog(),
);

class _Totals extends StatelessWidget {
  const _Totals({required this.loans});

  final List<PersonalLoan> loans;

  @override
  Widget build(BuildContext context) {
    // Main figures in the currency most loans use; amounts in other
    // currencies are never added in.
    final currency = loans.isEmpty ? Currency.hnl : loans.first.lent.currency;
    final same = loans.where((l) => l.lent.currency == currency);
    int sum(int Function(PersonalLoan) f) =>
        same.fold(0, (total, l) => total + f(l));
    final pending = sum((l) => l.pending.minorUnits);
    final lent = sum((l) => l.lent.minorUnits);
    final repaid = sum((l) => l.repaid.minorUnits);
    final owing = same.where((l) => !l.isSettled).length;
    String money(int minor) =>
        Money(minor, currency).format(locale: _moneyLocale);
    final tiles = [
      StatTile(
        icon: Icons.handshake_outlined,
        color: OrdoColors.mint,
        label: 'Te deben',
        value: money(pending),
        valueColor: OrdoColors.mint,
        caption: owing == 1 ? '1 persona' : '$owing personas',
      ),
      StatTile(
        icon: Icons.north_east,
        color: OrdoColors.indigoLight,
        label: 'Has prestado',
        value: money(lent),
        caption: 'en total',
      ),
      StatTile(
        icon: Icons.south_west,
        color: OrdoColors.income,
        label: 'Te han devuelto',
        value: money(repaid),
        caption: lent == 0
            ? '—'
            : '${(repaid * 100 / lent).round()}% de lo prestado',
      ),
    ];
    return KpiGrid(tiles: tiles, maxPerRow: 3);
  }
}

class _PersonCard extends ConsumerWidget {
  const _PersonCard({required this.loan});

  final PersonalLoan loan;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final lent = loan.lent.minorUnits;
    final back = lent == 0 ? 1.0 : (loan.repaid.minorUnits / lent).clamp(0, 1);
    return GlassCard(
      key: Key('loans.person.${loan.person}'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 20,
                backgroundColor: loan.isSettled
                    ? OrdoColors.glass
                    : OrdoColors.indigo,
                child: Text(
                  loan.person.characters.first.toUpperCase(),
                  style: sora(16, FontWeight.w700).copyWith(
                    color: loan.isSettled ? OrdoColors.text : Colors.white,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(loan.person, style: theme.textTheme.titleMedium),
                    Text(
                      loan.isSettled ? 'Ya te pagó todo' : 'Te debe',
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              Text(
                loan.pending.format(locale: _moneyLocale),
                style: sora(20, FontWeight.w700).copyWith(
                  color: loan.isSettled
                      ? OrdoColors.textMuted
                      : OrdoColors.mint,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(99),
            child: LinearProgressIndicator(
              value: back.toDouble(),
              minHeight: 8,
              backgroundColor: OrdoColors.glass,
              color: OrdoColors.mint,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Te devolvió ${loan.repaid.format(locale: _moneyLocale)} de '
            '${loan.lent.format(locale: _moneyLocale)}',
            style: theme.textTheme.bodySmall,
          ),
          if (!loan.isSettled) _DueLine(loan: loan),
          const SizedBox(height: 8),
          for (final t in loan.movements) _HistoryRow(tx: t),
          const SizedBox(height: 8),
          if (MediaQuery.sizeOf(context).width < 600)
            _PhoneActions(loan: loan)
          else
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (!loan.isSettled)
                  FilledButton.icon(
                    key: Key('loans.repay.${loan.person}'),
                    onPressed: () => unawaited(
                      showAddTransactionSheet(
                        context,
                        loan: LoanRole.repaid,
                        loanWith: loan.person,
                      ),
                    ),
                    icon: const Icon(Icons.south_west, size: 18),
                    label: const Text('Registrar pago'),
                  ),
                OutlinedButton.icon(
                  onPressed: () => unawaited(
                    showAddTransactionSheet(
                      context,
                      loan: LoanRole.lent,
                      loanWith: loan.person,
                    ),
                  ),
                  icon: const Icon(Icons.north_east, size: 18),
                  label: const Text('Prestar más'),
                ),
                TextButton.icon(
                  key: Key('loans.link.${loan.person}'),
                  onPressed: () => unawaited(
                    _linkMovement(context, loan.person, LoanRole.repaid),
                  ),
                  icon: const Icon(Icons.link, size: 18),
                  label: const Text('Vincular un ingreso'),
                ),
                TextButton.icon(
                  onPressed: () => unawaited(
                    _linkMovement(context, loan.person, LoanRole.lent),
                  ),
                  icon: const Icon(Icons.link, size: 18),
                  label: const Text('Vincular un gasto'),
                ),
                if (!loan.isSettled)
                  TextButton.icon(
                    key: Key('loans.whatsapp.${loan.person}'),
                    onPressed: () => unawaited(_remind(context, loan)),
                    icon: const Icon(Icons.chat_outlined, size: 18),
                    label: const Text('Recordar por WhatsApp'),
                  ),
                TextButton.icon(
                  key: Key('loans.delete.${loan.person}'),
                  style: TextButton.styleFrom(
                    foregroundColor: OrdoColors.expense,
                  ),
                  onPressed: () =>
                      unawaited(_confirmDeleteLoan(context, ref, loan)),
                  icon: const Icon(Icons.delete_outline, size: 18),
                  label: const Text('Eliminar préstamo'),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

class _HistoryRow extends ConsumerWidget {
  const _HistoryRow({required this.tx});

  final Transaction tx;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lent = tx.loan == LoanRole.lent;
    final small = Theme.of(context).textTheme.bodySmall;
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: () => unawaited(showAddTransactionSheet(context, edit: tx)),
      onLongPress: () => deleteTransactionWithUndo(context, ref, tx),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
        child: Row(
          children: [
            Icon(
              lent ? Icons.north_east : Icons.south_west,
              size: 16,
              color: lent ? OrdoColors.indigoLight : OrdoColors.income,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                '${DateFormat('d MMM y', 'es').format(tx.occurredAt)} · '
                '${lent ? (tx.merchant ?? 'Préstamo') : 'Pago'}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: small,
              ),
            ),
            const SizedBox(width: 8),
            Text(
              '${lent ? '' : '-'}${tx.amount.format(locale: _moneyLocale)}',
              style: sora(13, FontWeight.w600),
            ),
            PopupMenuButton<bool>(
              key: Key('loans.row.${tx.id}'),
              tooltip: 'Opciones',
              icon: const Icon(Icons.more_vert, size: 18),
              padding: EdgeInsets.zero,
              onSelected: (unlink) => unlink
                  ? unawaited(_removeFromLoan(context, ref, [tx]))
                  : deleteTransactionWithUndo(context, ref, tx),
              itemBuilder: (_) => [
                // A bank movement stays as a plain expense or income.
                if (tx.accountId != null)
                  const PopupMenuItem(
                    value: true,
                    child: Text('Quitar del préstamo'),
                  ),
                const PopupMenuItem(
                  value: false,
                  child: Text('Eliminar movimiento'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Loan actions on phones: the two common ones as buttons, the rest in a
/// menu, instead of a column of six buttons.
class _PhoneActions extends ConsumerWidget {
  const _PhoneActions({required this.loan});

  final PersonalLoan loan;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    void add(LoanRole role) => unawaited(
      showAddTransactionSheet(context, loan: role, loanWith: loan.person),
    );
    final options = <(String, IconData, VoidCallback)>[
      (
        'Vincular un ingreso',
        Icons.link,
        () => unawaited(_linkMovement(context, loan.person, LoanRole.repaid)),
      ),
      (
        'Vincular un gasto',
        Icons.link,
        () => unawaited(_linkMovement(context, loan.person, LoanRole.lent)),
      ),
      if (!loan.isSettled)
        (
          'Recordar por WhatsApp',
          Icons.chat_outlined,
          () => unawaited(_remind(context, loan)),
        ),
      (
        'Eliminar préstamo',
        Icons.delete_outline,
        () => unawaited(_confirmDeleteLoan(context, ref, loan)),
      ),
    ];
    return Row(
      children: [
        if (!loan.isSettled) ...[
          Expanded(
            child: FilledButton.icon(
              key: Key('loans.repay.${loan.person}'),
              onPressed: () => add(LoanRole.repaid),
              icon: const Icon(Icons.south_west, size: 18),
              label: const Text('Pago', maxLines: 1),
            ),
          ),
          const SizedBox(width: 8),
        ],
        Expanded(
          child: OutlinedButton.icon(
            onPressed: () => add(LoanRole.lent),
            icon: const Icon(Icons.north_east, size: 18),
            label: const Text('Prestar', maxLines: 1),
          ),
        ),
        PopupMenuButton<int>(
          key: Key('loans.more.${loan.person}'),
          tooltip: 'Más opciones',
          icon: const Icon(Icons.more_vert),
          onSelected: (i) => options[i].$3(),
          itemBuilder: (_) => [
            for (final (i, (label, icon, _)) in options.indexed)
              PopupMenuItem(
                value: i,
                child: Row(
                  children: [
                    Icon(
                      icon,
                      size: 18,
                      color: i == options.length - 1
                          ? OrdoColors.expense
                          : null,
                    ),
                    const SizedBox(width: 12),
                    Text(
                      label,
                      style: i == options.length - 1
                          ? TextStyle(color: OrdoColors.expense)
                          : null,
                    ),
                  ],
                ),
              ),
          ],
        ),
      ],
    );
  }
}

/// [t] as a plain movement, no longer a loan.
Transaction _unlinked(Transaction t) => Transaction(
  id: t.id,
  userId: t.userId,
  direction: t.direction,
  amount: t.amount,
  occurredAt: t.occurredAt,
  source: t.source,
  status: t.status,
  accountId: t.accountId,
  categoryId: t.categoryId,
  merchant: t.merchant,
  note: t.note,
  externalRef: t.externalRef,
);

/// Takes [movements] out of their loan: the ones with an account stay as
/// plain expenses or incomes; the ones without (debts recorded by hand,
/// which never touched a balance) are deleted. Offers to undo.
Future<void> _removeFromLoan(
  BuildContext context,
  WidgetRef ref,
  List<Transaction> movements,
) async {
  final repo = ref.read(transactionRepositoryProvider);
  final messenger = ScaffoldMessenger.of(context);
  for (final t in movements) {
    await (t.accountId == null ? repo.delete(t.id) : repo.save(_unlinked(t)));
  }
  messenger.showSnackBar(
    SnackBar(
      content: Text(
        movements.length == 1 ? 'Quitado del préstamo' : 'Préstamo eliminado',
      ),
      action: SnackBarAction(
        label: 'Deshacer',
        onPressed: () async {
          for (final t in movements) {
            await repo.save(t);
          }
        },
      ),
    ),
  );
}

/// Asks before removing the whole loan with [loan]'s person.
Future<void> _confirmDeleteLoan(
  BuildContext context,
  WidgetRef ref,
  PersonalLoan loan,
) async {
  final banked = loan.movements.where((t) => t.accountId != null).length;
  final ok = await showDialog<bool>(
    context: context,
    builder: (dialog) => AlertDialog(
      title: Text('¿Eliminar el préstamo con ${loan.person}?'),
      content: Text(
        banked == 0
            ? 'Se borran sus ${loan.movements.length} registros.'
            : 'Los $banked movimientos de tus cuentas se quedan como gastos '
                  'o ingresos normales; solo dejan de contar como préstamo. '
                  'Los registros sin cuenta se borran.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialog).pop(false),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          key: const Key('loans.delete.confirm'),
          style: FilledButton.styleFrom(backgroundColor: OrdoColors.expense),
          onPressed: () => Navigator.of(dialog).pop(true),
          child: const Text('Eliminar'),
        ),
      ],
    ),
  );
  if ((ok ?? false) && context.mounted) {
    await _removeFromLoan(context, ref, loan.movements);
  }
}

/// Records a debt from before the user tracked it: a loan with no account,
/// so no balance changes.
class _AddDebtDialog extends ConsumerStatefulWidget {
  const _AddDebtDialog();

  @override
  ConsumerState<_AddDebtDialog> createState() => _AddDebtDialogState();
}

class _AddDebtDialogState extends ConsumerState<_AddDebtDialog> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _amount = TextEditingController();
  DateTime? _dueOn;
  bool _saving = false;

  @override
  void dispose() {
    _name.dispose();
    _amount.dispose();
    super.dispose();
  }

  Currency get _currency =>
      ref.read(profileProvider).value?.defaultCurrency ?? Currency.hnl;

  Future<void> _save() async {
    if (_saving || !(_form.currentState?.validate() ?? false)) return;
    setState(() => _saving = true);
    try {
      await ref
          .read(transactionRepositoryProvider)
          .save(
            Transaction(
              id: uuidV4(),
              userId: ref.read(currentUserIdProvider),
              direction: TransactionDirection.expense,
              amount: parseAmount(_amount.text, _currency)!,
              occurredAt: DateTime.now(),
              source: TransactionSource.manual,
              status: TransactionStatus.confirmed,
              merchant: previousDebtName,
              loan: LoanRole.lent,
              counterparty: _name.text.trim(),
              loanDueOn: _dueOn,
            ),
          );
      if (mounted) Navigator.of(context).pop();
    } on Object {
      if (mounted) {
        setState(() => _saving = false);
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('No se pudo guardar.')));
      }
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Agregar deuda'),
    content: Form(
      key: _form,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextFormField(
            key: const Key('loans.debt.name'),
            controller: _name,
            autofocus: true,
            decoration: const InputDecoration(labelText: '¿Quién te debe?'),
            textCapitalization: TextCapitalization.words,
            maxLength: 80,
            validator: (v) =>
                (v ?? '').trim().isEmpty ? 'Escribe un nombre' : null,
          ),
          TextFormField(
            key: const Key('loans.debt.amount'),
            controller: _amount,
            decoration: InputDecoration(
              labelText: '¿Cuánto te debe?',
              prefixText: '${_currency.symbol} ',
            ),
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            validator: (v) => parseAmount(v ?? '', _currency) == null
                ? 'Monto no válido'
                : null,
            onFieldSubmitted: (_) => unawaited(_save()),
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              key: const Key('loans.debt.due'),
              onPressed: () async {
                final picked = await _pickDue(context, _dueOn);
                if (picked != null) setState(() => _dueOn = picked);
              },
              icon: const Icon(Icons.event_available, size: 18),
              label: Text(
                _dueOn == null
                    ? 'Fecha estimada de pago (opcional)'
                    : 'Te paga el ${_date(_dueOn!)}',
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Es dinero que ya prestaste antes: no cambia el saldo de tus '
            'cuentas ni cuenta como gasto.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('Cancelar'),
      ),
      FilledButton(
        key: const Key('loans.debt.save'),
        onPressed: _saving ? null : _save,
        child: const Text('Guardar'),
      ),
    ],
  );
}

/// Recent confirmed movements that could be a loan ([LoanRole.lent]: an
/// expense) or a repayment ([LoanRole.repaid]: an income), newest first.
final _linkableIncomes = StreamProvider<List<Transaction>>(
  (ref) => _watchLinkable(ref, TransactionDirection.income),
);

final _linkableExpenses = StreamProvider<List<Transaction>>(
  (ref) => _watchLinkable(ref, TransactionDirection.expense),
);

/// Confirmed [direction] movements of the last year that are not a loan
/// nor in installments, newest first.
Stream<List<Transaction>> _watchLinkable(
  Ref ref,
  TransactionDirection direction,
) {
  final now = DateTime.now();
  return ref
      .watch(transactionRepositoryProvider)
      .watchRange(
        from: DateTime(now.year - 1, now.month, now.day),
        to: DateTime(now.year, now.month, now.day + 1),
      )
      .map(
        (txs) =>
            txs
                .where(
                  (t) =>
                      t.direction == direction &&
                      t.loan == null &&
                      t.installments == null &&
                      t.status == TransactionStatus.confirmed,
                )
                .toList()
              ..sort((a, b) => b.occurredAt.compareTo(a.occurredAt)),
      );
}

Future<void> _linkMovement(
  BuildContext context,
  String person,
  LoanRole role,
) => showDialog<void>(
  context: context,
  builder: (_) => _LinkDialog(person: person, role: role),
);

/// Marks a movement already recorded as a loan to, or a repayment from,
/// [person]: the same movement, so nothing counts twice.
class _LinkDialog extends ConsumerStatefulWidget {
  const _LinkDialog({required this.person, required this.role});

  final String person;
  final LoanRole role;

  @override
  ConsumerState<_LinkDialog> createState() => _LinkDialogState();
}

class _LinkDialogState extends ConsumerState<_LinkDialog> {
  String _query = '';

  Future<void> _link(Transaction t) async {
    await ref
        .read(transactionRepositoryProvider)
        .save(
          Transaction(
            id: t.id,
            userId: t.userId,
            direction: t.direction,
            amount: t.amount,
            occurredAt: t.occurredAt,
            source: t.source,
            status: t.status,
            accountId: t.accountId,
            categoryId: t.categoryId,
            merchant: t.merchant,
            note: t.note,
            externalRef: t.externalRef,
            loan: widget.role,
            counterparty: widget.person,
          ),
        );
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final repaid = widget.role == LoanRole.repaid;
    final accounts = ref.watch(accountsProvider).value ?? const <Account>[];
    final names = {for (final a in accounts) a.id: a.name};
    final all =
        ref.watch(repaid ? _linkableIncomes : _linkableExpenses).value ??
        const <Transaction>[];
    final shown = applyMovementFilter(
      all,
      MovementFilter(query: _query),
      accountNames: names,
    );
    return AlertDialog(
      title: Text(
        repaid
            ? '¿Qué ingreso fue un pago de ${widget.person}?'
            : '¿Qué gasto fue un préstamo a ${widget.person}?',
      ),
      content: SizedBox(
        width: 480,
        height: 420,
        child: Column(
          children: [
            TextField(
              autofocus: true,
              decoration: const InputDecoration(
                hintText: 'Buscar por nombre, cuenta o monto',
                prefixIcon: Icon(Icons.search, size: 20),
                isDense: true,
              ),
              onChanged: (q) => setState(() => _query = q),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: shown.isEmpty
                  ? Center(
                      child: Text(
                        repaid
                            ? 'No hay ingresos del último año sin vincular.'
                            : 'No hay gastos del último año sin vincular.',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    )
                  : ListView(
                      children: [
                        for (final t in shown)
                          InkWell(
                            key: Key('loans.pick.${t.id}'),
                            borderRadius: BorderRadius.circular(12),
                            onTap: () => unawaited(_link(t)),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                vertical: 8,
                                horizontal: 4,
                              ),
                              child: Row(
                                children: [
                                  TransactionIcon(tx: t),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: TransactionText(
                                      tx: t,
                                      accountName: names[t.accountId],
                                      dateFormat: 'd MMM y',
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
            const SizedBox(height: 8),
            Text(
              repaid
                  ? 'Deja de contar como ingreso y se resta de lo que te debe.'
                  : 'Deja de contar como gasto y se suma a lo que te debe.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
      ],
    );
  }
}

String _date(DateTime d) => DateFormat("d 'de' MMM y", 'es').format(d);

Future<DateTime?> _pickDue(BuildContext context, DateTime? current) {
  final now = DateTime.now();
  return showDatePicker(
    context: context,
    initialDate: current ?? DateTime(now.year, now.month + 1, now.day),
    firstDate: DateTime(now.year - 5),
    lastDate: DateTime(now.year + 10),
    helpText: 'Fecha estimada de pago',
  );
}

/// When the person is expected to pay back, with how long is left; tapping
/// it changes the date of all their loans.
class _DueLine extends ConsumerWidget {
  const _DueLine({required this.loan});

  final PersonalLoan loan;

  Future<void> _change(BuildContext context, WidgetRef ref) async {
    final picked = await _pickDue(context, loan.dueOn);
    if (picked == null) return;
    final repo = ref.read(transactionRepositoryProvider);
    for (final t in loan.movements.where((t) => t.loan == LoanRole.lent)) {
      await repo.save(
        Transaction(
          id: t.id,
          userId: t.userId,
          direction: t.direction,
          amount: t.amount,
          occurredAt: t.occurredAt,
          source: t.source,
          status: t.status,
          accountId: t.accountId,
          categoryId: t.categoryId,
          merchant: t.merchant,
          note: t.note,
          externalRef: t.externalRef,
          loan: t.loan,
          counterparty: t.counterparty,
          loanDueOn: picked,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final due = loan.dueOn;
    final now = DateTime.now();
    final days = due?.difference(DateTime(now.year, now.month, now.day)).inDays;
    final (text, color) = switch (days) {
      null => ('Sin fecha estimada de pago', OrdoColors.textMuted),
      < 0 => ('Vencido: debía pagarte el ${_date(due!)}', OrdoColors.expense),
      0 => ('Te paga hoy', OrdoColors.warning),
      _ => (
        'Te paga el ${_date(due!)} · '
            '${days == 1 ? 'falta 1 día' : 'faltan $days días'}',
        OrdoColors.mint,
      ),
    };
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: InkWell(
        key: Key('loans.due.${loan.person}'),
        borderRadius: BorderRadius.circular(8),
        onTap: () => unawaited(_change(context, ref)),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(
            children: [
              Icon(Icons.event_available, size: 16, color: color),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  text,
                  style: Theme.of(
                    context,
                  ).textTheme.bodySmall?.copyWith(color: color),
                ),
              ),
              Icon(
                Icons.edit_calendar,
                size: 16,
                color: OrdoColors.textMuted,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Friendly reminder of what [loan]'s person still owes, with the date
/// agreed when there is one.
String reminderText(PersonalLoan loan, {DateTime? today}) {
  final due = loan.dueOn;
  final now = today ?? DateTime.now();
  final amount = loan.pending.format(locale: _moneyLocale);
  final when = due == null
      ? ''
      : due.isBefore(DateTime(now.year, now.month, now.day))
      ? ', que quedamos en que me pagabas el ${_date(due)}'
      : ', que quedamos para el ${_date(due)}';
  return 'Hola ${loan.person}! 👋 Te escribo para recordarte lo de los '
      '$amount que te presté$when. ¡Gracias!';
}

/// Opens WhatsApp with the reminder written; the user picks the chat.
Future<void> _remind(BuildContext context, PersonalLoan loan) async {
  final uri = Uri.https('wa.me', '/', {'text': reminderText(loan)});
  final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
  if (!ok && context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('No se pudo abrir WhatsApp.')),
    );
  }
}
