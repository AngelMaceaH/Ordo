import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:ordo/core/data/data_providers.dart';
import 'package:ordo/core/money/money.dart';
import 'package:ordo/core/util/uuid.dart';
import 'package:ordo/features/auth/presentation/session_providers.dart';
import 'package:ordo/features/finance/domain/entities/account.dart';
import 'package:ordo/features/finance/domain/entities/transaction.dart';
import 'package:ordo/features/finance/presentation/accounts_page.dart';
import 'package:ordo/features/finance/presentation/finance_providers.dart';

/// Opens the sheet to add a movement, or to edit [edit] when given.
Future<void> showAddTransactionSheet(
  BuildContext context, {
  Transaction? edit,
}) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  builder: (_) => AddTransactionSheet(edit: edit),
);

/// Parses a user-typed amount for [currency]. Returns `null` if invalid or
/// not positive.
Money? parseAmount(String input, Currency currency) {
  try {
    final money = Money.parse(input, currency);
    // Upper bound well below int64, also guards against typos.
    if (money.minorUnits <= 0 || money.minorUnits > 100000000000) return null;
    return money;
  } on FormatException {
    return null;
  }
}

class AddTransactionSheet extends ConsumerStatefulWidget {
  const AddTransactionSheet({this.edit, super.key});

  /// The movement being edited; `null` to add a new one.
  final Transaction? edit;

  @override
  ConsumerState<AddTransactionSheet> createState() =>
      _AddTransactionSheetState();
}

class _AddTransactionSheetState extends ConsumerState<AddTransactionSheet> {
  final _formKey = GlobalKey<FormState>();
  final _amount = TextEditingController();
  final _merchant = TextEditingController();
  // Expenses mostly arrive from bank emails; manual entries are usually
  // income, so that is the default.
  TransactionDirection _direction = TransactionDirection.income;
  String? _accountId;
  String? _bank;
  DateTime _date = DateTime.now();
  bool _saving = false;

  /// Main banks where income usually lands.
  static const _incomeBanks = ['BAC', 'Ficohsa'];

  @override
  void initState() {
    super.initState();
    final tx = widget.edit;
    if (tx != null) {
      _direction = tx.direction;
      _accountId = tx.accountId;
      _date = tx.occurredAt;
      _amount.text = tx.amount.toDecimalString();
      _merchant.text = tx.merchant ?? '';
    }
  }

  @override
  void dispose() {
    _amount.dispose();
    _merchant.dispose();
    super.dispose();
  }

  Account? _selected(List<Account> accounts, Currency currency) {
    if (accounts.isEmpty) return null;
    final picked = accounts.where((a) => a.id == _accountId).firstOrNull;
    if (picked != null) return picked;
    // Income usually lands in a debit account in the main currency.
    if (_direction == TransactionDirection.income) {
      final debit = accounts
          .where((a) => a.kind == AccountKind.debit && a.currency == currency)
          .firstOrNull;
      if (debit != null) return debit;
    }
    return accounts.first;
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(now.year - 5),
      lastDate: now,
    );
    if (picked != null) {
      // Keep the time of day (now, or the edited movement's) so ordering
      // within a day stays natural.
      final time = widget.edit == null ? now : _date;
      setState(
        () => _date = DateTime(
          picked.year,
          picked.month,
          picked.day,
          time.hour,
          time.minute,
        ),
      );
    }
  }

  Future<void> _save(Account account) async {
    if (_saving || !(_formKey.currentState?.validate() ?? false)) return;
    final amount = parseAmount(_amount.text, account.currency)!;
    setState(() => _saving = true);
    final merchant = _merchant.text.trim();
    try {
      await ref
          .read(transactionRepositoryProvider)
          .save(
            Transaction(
              id: widget.edit?.id ?? uuidV4(),
              userId: widget.edit?.userId ?? ref.read(currentUserIdProvider),
              direction: _direction,
              amount: amount,
              occurredAt: _date,
              source: widget.edit?.source ?? TransactionSource.manual,
              status: widget.edit?.status ?? TransactionStatus.confirmed,
              accountId: account.id,
              categoryId: widget.edit?.categoryId,
              merchant: merchant.isEmpty ? null : merchant,
              note: widget.edit?.note,
              externalRef: widget.edit?.externalRef,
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
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final all = ref.watch(accountsProvider).value ?? const <Account>[];
    final banks = groupByInstitution(
      all,
      first: _direction == TransactionDirection.income
          ? _incomeBanks
          : const [],
    );
    // With no bank picked yet, use the selected account's (when editing).
    final current = all.where((a) => a.id == _accountId).firstOrNull;
    final bankName =
        _bank ??
        (current == null ? null : current.institution ?? cashGroupTitle);
    final bank =
        banks.where((b) => b.$1 == bankName).firstOrNull ?? banks.firstOrNull;
    final accounts = bank?.$2 ?? const <Account>[];
    final currency =
        ref.watch(profileProvider).value?.defaultCurrency ?? Currency.hnl;
    final account = _selected(accounts, currency);

    return Padding(
      padding: EdgeInsets.fromLTRB(
        24,
        8,
        24,
        24 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              widget.edit == null
                  ? 'Registrar movimiento'
                  : 'Editar movimiento',
              style: theme.textTheme.titleLarge,
            ),
            const SizedBox(height: 16),
            SegmentedButton<TransactionDirection>(
              segments: const [
                ButtonSegment(
                  value: TransactionDirection.expense,
                  label: Text('Gasto'),
                  icon: Icon(Icons.arrow_upward),
                ),
                ButtonSegment(
                  value: TransactionDirection.income,
                  label: Text('Ingreso'),
                  icon: Icon(Icons.arrow_downward),
                ),
              ],
              selected: {_direction},
              onSelectionChanged: (s) => setState(() {
                _direction = s.single;
                // New movements start again from the first bank for the new
                // direction; an edited one keeps its account.
                if (widget.edit == null) {
                  _bank = null;
                  _accountId = null;
                }
              }),
            ),
            const SizedBox(height: 16),
            TextFormField(
              key: const Key('tx.amount'),
              controller: _amount,
              autofocus: true,
              decoration: InputDecoration(
                labelText: 'Monto',
                prefixText: account == null
                    ? null
                    : '${account.currency.symbol} ',
              ),
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              validator: (v) {
                if (account == null) return null;
                return parseAmount(v ?? '', account.currency) == null
                    ? 'Monto no válido'
                    : null;
              },
            ),
            const SizedBox(height: 12),
            TextFormField(
              key: const Key('tx.merchant'),
              controller: _merchant,
              decoration: const InputDecoration(
                labelText: '¿En qué? (opcional)',
              ),
              maxLength: 120,
              textCapitalization: TextCapitalization.sentences,
            ),
            if (banks.length > 1) ...[
              Text('Banco', style: theme.textTheme.labelMedium),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final (name, _) in banks)
                    ChoiceChip(
                      key: Key('tx.bank.$name'),
                      label: Text(name),
                      selected: name == bank?.$1,
                      onSelected: (_) => setState(() {
                        _bank = name;
                        _accountId = null;
                      }),
                    ),
                ],
              ),
              const SizedBox(height: 12),
            ],
            if (accounts.length > 1)
              DropdownButtonFormField<String>(
                key: ValueKey('tx.account.${bank?.$1}'),
                initialValue: account?.id,
                decoration: const InputDecoration(labelText: 'Cuenta'),
                items: [
                  for (final a in accounts)
                    DropdownMenuItem(
                      value: a.id,
                      child: Text('${a.name} (${a.currency.code})'),
                    ),
                ],
                onChanged: (id) => setState(() => _accountId = id),
              )
            else if (account != null)
              Text('Cuenta: ${account.name}', style: theme.textTheme.bodySmall),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: _pickDate,
                icon: const Icon(Icons.event),
                label: Text(DateFormat.yMMMd('es').format(_date)),
              ),
            ),
            const SizedBox(height: 16),
            FilledButton(
              key: const Key('tx.save'),
              onPressed: account == null || _saving
                  ? null
                  : () => _save(account),
              child: Text(
                account == null ? 'Sincronizando tus cuentas…' : 'Guardar',
              ),
            ),
          ],
        ),
      ),
    );
  }
}
