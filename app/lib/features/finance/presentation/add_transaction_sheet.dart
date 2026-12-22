import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:ordo/app/theme.dart';
import 'package:ordo/app/ui/segmented_tabs.dart';
import 'package:ordo/app/ui/sheet.dart';
import 'package:ordo/core/data/data_providers.dart';
import 'package:ordo/core/money/money.dart';
import 'package:ordo/core/util/uuid.dart';
import 'package:ordo/features/auth/presentation/session_providers.dart';
import 'package:ordo/features/finance/domain/entities/account.dart';
import 'package:ordo/features/finance/domain/entities/transaction.dart';
import 'package:ordo/features/finance/domain/personal_loans.dart';
import 'package:ordo/features/finance/presentation/accounts_page.dart';
import 'package:ordo/features/finance/presentation/finance_providers.dart';
import 'package:ordo/features/planning/domain/planning.dart';
import 'package:ordo/features/planning/presentation/planning_providers.dart';

/// Opens the sheet to add a movement, or to edit [edit] when given. With
/// [confirm], saving also confirms the (pending) movement.
Future<void> showAddTransactionSheet(
  BuildContext context, {
  Transaction? edit,
  bool confirm = false,
  LoanRole? loan,
  String? loanWith,
  String? transferTo,
  Money? amount,
  TransactionDirection? direction,
}) => showOrdoSheet<void>(
  context,
  builder: (_) => AddTransactionSheet(
    edit: edit,
    confirm: confirm,
    loan: loan,
    loanWith: loanWith,
    transferTo: transferTo,
    amount: amount,
    direction: direction,
  ),
);

/// Accounts money can move between: loans only change through their
/// installments.
bool canTransfer(Account a) => a.kind != AccountKind.loan;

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
  const AddTransactionSheet({
    this.edit,
    this.confirm = false,
    this.loan,
    this.loanWith,
    this.transferTo,
    this.direction,
    this.amount,
    super.key,
  });

  /// The movement being edited; `null` to add a new one.
  final Transaction? edit;

  /// Whether saving confirms the movement.
  final bool confirm;

  /// Starts a new movement as lending to, or a repayment from, [loanWith].
  final LoanRole? loan;
  final String? loanWith;

  /// Starts a new transfer into this account (e.g. paying a credit card),
  /// from a debit account of the same bank when there is one.
  final String? transferTo;

  /// Starts a new movement of this kind (quick actions on the home page).
  final TransactionDirection? direction;

  /// Prefilled amount of a new movement.
  final Money? amount;

  @override
  ConsumerState<AddTransactionSheet> createState() =>
      _AddTransactionSheetState();
}

class _AddTransactionSheetState extends ConsumerState<AddTransactionSheet> {
  final _formKey = GlobalKey<FormState>();
  final _amount = TextEditingController();
  final _merchant = TextEditingController();
  final _person = TextEditingController();
  bool _isLoan = false;
  final _months = TextEditingController();
  bool _inInstallments = false;
  DateTime? _dueOn;
  String? _categoryId;

  /// The user picked (or cleared) the category: stop suggesting one.
  bool _categoryTouched = false;
  // Expenses mostly arrive from bank emails; manual entries are usually
  // income, so that is the default.
  TransactionDirection _direction = TransactionDirection.income;
  String? _accountId;
  String? _toAccountId;
  String? _bank;
  DateTime _date = DateTime.now();
  bool _saving = false;

  /// Main banks where income usually lands.
  static const _incomeBanks = ['BAC', 'Ficohsa'];

  @override
  void initState() {
    super.initState();
    final tx = widget.edit;
    if (tx == null && widget.direction != null) _direction = widget.direction!;
    if (tx == null && widget.loan != null) {
      _direction = widget.loan == LoanRole.lent
          ? TransactionDirection.expense
          : TransactionDirection.income;
      _isLoan = true;
      _person.text = widget.loanWith ?? '';
    }
    final to = widget.transferTo;
    if (tx == null && to != null) {
      _direction = TransactionDirection.transfer;
      _toAccountId = to;
      final all = ref.read(accountsProvider).value ?? const <Account>[];
      final target = all.where((a) => a.id == to).firstOrNull;
      final from =
          all
              .where(
                (a) =>
                    a.kind == AccountKind.debit &&
                    a.currency == target?.currency &&
                    a.institution == target?.institution,
              )
              .firstOrNull ??
          all
              .where(
                (a) =>
                    a.kind == AccountKind.debit &&
                    a.currency == target?.currency,
              )
              .firstOrNull;
      _accountId = from?.id;
      _bank = from == null ? null : from.institution ?? cashGroupTitle;
    }
    if (tx == null && widget.amount != null) {
      _amount.text = widget.amount!.toDecimalString();
    }
    if (tx != null) {
      _categoryId = tx.categoryId;
      _categoryTouched = tx.categoryId != null;
      _direction = tx.direction;
      _accountId = tx.accountId;
      _toAccountId = tx.toAccountId;
      _date = tx.occurredAt;
      _amount.text = tx.amount.toDecimalString();
      _merchant.text = tx.merchant ?? '';
      _isLoan = tx.loan != null;
      _person.text = tx.counterparty ?? '';
      _inInstallments = tx.installments != null;
      _dueOn = tx.loanDueOn;
      _months.text = tx.installments?.toString() ?? '';
    }
  }

  @override
  void dispose() {
    _amount.dispose();
    _merchant.dispose();
    _person.dispose();
    _months.dispose();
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

  bool get _isTransfer => _direction == TransactionDirection.transfer;

  /// Where a transfer can go from [from]: another account in its currency.
  static List<Account> _destinations(List<Account> all, Account? from) => [
    for (final a in all)
      if (from != null &&
          a.id != from.id &&
          a.currency == from.currency &&
          canTransfer(a))
        a,
  ];

  /// The chosen category, or the one last used for [merchant] until the
  /// user picks one.
  String? _category(String merchant) => _categoryTouched
      ? _categoryId
      : _categoryId ??
            ref.read(merchantCategoryProvider)[merchant.trim().toLowerCase()];

  List<Widget> _categoryFields(ThemeData theme) {
    final categories =
        (ref.watch(categoriesProvider).value ?? const <Category>[]).assignable;
    if (categories.isEmpty) return const [];
    ref.watch(merchantCategoryProvider);
    final current = _category(_merchant.text);
    return [
      Text('Categoría', style: theme.textTheme.labelMedium),
      const SizedBox(height: 8),
      Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [
          for (final c in categories)
            ChoiceChip(
              key: Key('tx.category.${c.name}'),
              avatar: Icon(
                categoryIcon(c.icon),
                size: 16,
                color: c.id == current ? OrdoColors.onAccent : null,
              ),
              label: Text(c.name),
              selected: c.id == current,
              onSelected: (on) => setState(() {
                _categoryTouched = true;
                _categoryId = on ? c.id : null;
              }),
            ),
        ],
      ),
      const SizedBox(height: 12),
    ];
  }

  /// Only card purchases can be paid in installments.
  bool _canSplit(Account? account) =>
      _direction == TransactionDirection.expense &&
      !_isLoan &&
      account?.kind == AccountKind.credit;

  Future<void> _save(Account account, Account? to) async {
    if (_saving || !(_formKey.currentState?.validate() ?? false)) return;
    if (_isTransfer && to == null) return;
    final amount = parseAmount(_amount.text, account.currency)!;
    setState(() => _saving = true);
    final merchant = _merchant.text.trim();
    final loan = !_isLoan || _isTransfer
        ? null
        : _direction == TransactionDirection.expense
        ? LoanRole.lent
        : LoanRole.repaid;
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
              status: widget.confirm
                  ? TransactionStatus.confirmed
                  : widget.edit?.status ?? TransactionStatus.confirmed,
              // A debt from before tracking has no account; editing it
              // must not start moving a balance.
              accountId:
                  widget.edit != null &&
                      widget.edit!.accountId == null &&
                      loan != null
                  ? null
                  : account.id,
              toAccountId: _isTransfer ? to!.id : null,
              loan: loan,
              counterparty: loan == null ? null : _person.text.trim(),
              loanDueOn: loan == LoanRole.lent ? _dueOn : null,
              installments: _canSplit(account) && _inInstallments
                  ? int.parse(_months.text.trim())
                  : null,
              categoryId: _isTransfer || loan != null
                  ? null
                  : _category(merchant),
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

  /// "It's a loan" switch and who it is with. For a repayment, the people
  /// who still owe money are offered as chips.
  List<Widget> _loanFields(ThemeData theme) {
    final lending = _direction == TransactionDirection.expense;
    final owing = lending
        ? const <String>[]
        : [
            for (final l
                in ref.watch(personalLoansProvider).value ??
                    const <PersonalLoan>[])
              if (!l.isSettled) l.person,
          ];
    return [
      SwitchListTile(
        key: const Key('tx.loan'),
        contentPadding: EdgeInsets.zero,
        value: _isLoan,
        onChanged: (v) => setState(() => _isLoan = v),
        title: Text(
          lending ? 'Es un préstamo' : 'Es la devolución de un préstamo',
        ),
        subtitle: Text(
          lending
              ? 'Me lo van a devolver: no cuenta como gasto del mes.'
              : 'No cuenta como ingreso del mes.',
          style: theme.textTheme.bodySmall,
        ),
      ),
      if (_isLoan) ...[
        TextFormField(
          key: const Key('tx.person'),
          controller: _person,
          decoration: InputDecoration(
            counterText: '',
            labelText: lending ? '¿A quién le prestaste?' : '¿Quién te pagó?',
          ),
          maxLength: 80,
          textCapitalization: TextCapitalization.words,
          validator: (v) =>
              (v ?? '').trim().isEmpty ? 'Escribe un nombre' : null,
        ),
        const SizedBox(height: 12),
        if (lending)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              key: const Key('tx.due'),
              onPressed: () async {
                final now = DateTime.now();
                final picked = await showDatePicker(
                  context: context,
                  initialDate:
                      _dueOn ?? DateTime(now.year, now.month + 1, now.day),
                  firstDate: DateTime(now.year - 5),
                  lastDate: DateTime(now.year + 10),
                  helpText: 'Fecha estimada de pago',
                );
                if (picked != null) setState(() => _dueOn = picked);
              },
              icon: const Icon(Icons.event_available, size: 18),
              label: Text(
                _dueOn == null
                    ? 'Fecha estimada de pago (opcional)'
                    : 'Te paga el ${DateFormat.yMMMd('es').format(_dueOn!)}',
              ),
            ),
          ),
        if (owing.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final name in owing)
                  ActionChip(
                    label: Text(name),
                    onPressed: () => setState(() => _person.text = name),
                  ),
              ],
            ),
          ),
      ],
    ];
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final allAccounts = ref.watch(accountsProvider).value ?? const <Account>[];
    final all = _isTransfer
        ? allAccounts.where(canTransfer).toList()
        : allAccounts;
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
    final destinations = _destinations(all, account);
    final to = destinations.where((a) => a.id == _toAccountId).firstOrNull;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        24,
        8,
        24,
        24 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      // The sheet grows with the loan, installment and transfer fields.
      child: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                widget.confirm
                    ? 'Revisar movimiento'
                    : widget.edit == null
                    ? 'Registrar movimiento'
                    : 'Editar movimiento',
                style: theme.textTheme.titleLarge,
              ),
              const SizedBox(height: 16),
              SegmentedTabs<TransactionDirection>(
                maxWidth: double.infinity,
                options: const [
                  (TransactionDirection.expense, 'Gasto'),
                  (TransactionDirection.income, 'Ingreso'),
                  (TransactionDirection.transfer, 'Transferencia'),
                ],
                selected: _direction,
                onSelected: (d) => setState(() {
                  _direction = d;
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
                // Refreshes the suggested category.
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  counterText: '',
                  labelText: _isTransfer
                      ? 'Nota (opcional)'
                      : 'Descripción (opcional)',
                ),
                maxLength: 120,
                textCapitalization: TextCapitalization.sentences,
              ),
              const SizedBox(height: 12),
              if (!_isTransfer) ..._loanFields(theme),
              if (_direction == TransactionDirection.expense && !_isLoan)
                ..._categoryFields(theme),
              if (banks.length > 1) ...[
                Text(
                  _isTransfer ? 'Desde el banco' : 'Banco',
                  style: theme.textTheme.labelMedium,
                ),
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
                  isExpanded: true,
                  key: ValueKey('tx.account.${bank?.$1}'),
                  initialValue: account?.id,
                  decoration: InputDecoration(
                    labelText: _isTransfer ? 'Desde la cuenta' : 'Cuenta',
                  ),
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
                Text(
                  '${_isTransfer ? 'Desde' : 'Cuenta'}: ${account.name}',
                  style: theme.textTheme.bodySmall,
                ),
              if (_canSplit(account)) ...[
                SwitchListTile(
                  key: const Key('tx.installments'),
                  contentPadding: EdgeInsets.zero,
                  value: _inInstallments,
                  onChanged: (v) => setState(() => _inInstallments = v),
                  title: const Text('Lo pasé a cuotas'),
                  subtitle: Text(
                    'Se reparte como gasto en los meses siguientes.',
                    style: theme.textTheme.bodySmall,
                  ),
                ),
                if (_inInstallments)
                  TextFormField(
                    key: const Key('tx.months'),
                    controller: _months,
                    decoration: const InputDecoration(
                      labelText: 'Número de cuotas (meses)',
                    ),
                    keyboardType: TextInputType.number,
                    validator: (v) {
                      final n = int.tryParse((v ?? '').trim());
                      return n == null || n < 2 || n > 60
                          ? 'Entre 2 y 60'
                          : null;
                    },
                  ),
              ],
              if (_isTransfer) ...[
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  isExpanded: true,
                  key: ValueKey('tx.to.${account?.id}'),
                  initialValue: to?.id,
                  decoration: const InputDecoration(
                    labelText: 'Hacia la cuenta',
                  ),
                  items: [
                    for (final a in destinations)
                      DropdownMenuItem(
                        value: a.id,
                        child: Text(
                          a.institution == null
                              ? a.name
                              : '${a.institution} · ${a.name}',
                        ),
                      ),
                  ],
                  validator: (id) =>
                      id == null ? 'Elige la cuenta destino' : null,
                  onChanged: (id) => setState(() => _toAccountId = id),
                ),
              ],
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
                    : () => _save(account, to),
                child: Text(
                  account == null
                      ? 'Sincronizando tus cuentas…'
                      : widget.confirm
                      ? 'Confirmar'
                      : 'Guardar',
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
