import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:ordo/core/data/data_providers.dart';
import 'package:ordo/core/money/money.dart';
import 'package:ordo/core/util/uuid.dart';
import 'package:ordo/features/finance/domain/entities/account.dart';
import 'package:ordo/features/finance/domain/entities/transaction.dart';
import 'package:ordo/features/finance/presentation/finance_providers.dart';

Future<void> showAddTransactionSheet(BuildContext context) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => const AddTransactionSheet(),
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
  const AddTransactionSheet({super.key});

  @override
  ConsumerState<AddTransactionSheet> createState() =>
      _AddTransactionSheetState();
}

class _AddTransactionSheetState extends ConsumerState<AddTransactionSheet> {
  final _formKey = GlobalKey<FormState>();
  final _amount = TextEditingController();
  final _merchant = TextEditingController();
  TransactionDirection _direction = TransactionDirection.expense;
  String? _accountId;
  DateTime _date = DateTime.now();
  bool _saving = false;

  @override
  void dispose() {
    _amount.dispose();
    _merchant.dispose();
    super.dispose();
  }

  Account? _selected(List<Account> accounts) {
    if (accounts.isEmpty) return null;
    return accounts.firstWhere(
      (a) => a.id == _accountId,
      orElse: () => accounts.first,
    );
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
      // Keep the current time of day so ordering within a day stays natural.
      setState(
        () => _date = DateTime(
          picked.year,
          picked.month,
          picked.day,
          now.hour,
          now.minute,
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
              id: uuidV4(),
              userId: ref.read(currentUserIdProvider),
              direction: _direction,
              amount: amount,
              occurredAt: _date,
              source: TransactionSource.manual,
              status: TransactionStatus.confirmed,
              accountId: account.id,
              merchant: merchant.isEmpty ? null : merchant,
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
    final accounts = ref.watch(accountsProvider).value ?? const [];
    final account = _selected(accounts);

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
            Text('Registrar movimiento', style: theme.textTheme.titleLarge),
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
              onSelectionChanged: (s) => setState(() => _direction = s.single),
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
            if (accounts.length > 1)
              DropdownButtonFormField<String>(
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
