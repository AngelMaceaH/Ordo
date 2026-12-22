import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ordo/app/theme.dart';
import 'package:ordo/app/ui/segmented_tabs.dart';
import 'package:ordo/app/ui/sheet.dart';
import 'package:ordo/core/data/data_providers.dart';
import 'package:ordo/core/money/money.dart';
import 'package:ordo/features/finance/domain/account_draft.dart';
import 'package:ordo/features/finance/domain/entities/account.dart';
import 'package:ordo/features/finance/presentation/account_labels.dart';
import 'package:ordo/features/finance/presentation/accounts_page.dart';
import 'package:ordo/features/finance/presentation/add_transaction_sheet.dart'
    show parseAmount;
import 'package:ordo/features/finance/presentation/finance_providers.dart';

Future<void> showAccountForm(BuildContext context, {Account? existing}) =>
    showOrdoSheet<void>(
      context,
      builder: (_) => AccountFormSheet(existing: existing),
    );

const _noInstitution = '';
const _otherInstitution = '__other__';

class AccountFormSheet extends ConsumerStatefulWidget {
  const AccountFormSheet({this.existing, super.key});

  final Account? existing;

  @override
  ConsumerState<AccountFormSheet> createState() => _AccountFormSheetState();
}

class _AccountFormSheetState extends ConsumerState<AccountFormSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _name;
  late final TextEditingController _otherName;
  late final TextEditingController _last4;
  late final TextEditingController _installment;
  late final TextEditingController _day;
  late final TextEditingController _balance;
  late String _institution;
  late AccountKind _kind;
  late Currency _currency;
  String? _payFrom;
  int? _paymentDay;
  int? _statementDay;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final a = widget.existing;
    final inst = a?.institution;
    _institution = inst == null
        ? _noInstitution
        : knownInstitutions.contains(inst)
        ? inst
        : _otherInstitution;
    _name = TextEditingController(text: a?.name ?? '');
    _otherName = TextEditingController(
      text: _institution == _otherInstitution ? inst : '',
    );
    _last4 = TextEditingController(text: a?.matchLast4.join(', ') ?? '');
    _installment = TextEditingController(
      text: switch (a?.loanInstallment?.minorUnits) {
        null => '',
        final m => '${m ~/ 100}.${(m % 100).toString().padLeft(2, '0')}',
      },
    );
    _paymentDay = a?.paymentDay;
    _statementDay = a?.statementDay;
    _day = TextEditingController(text: _dayLabel(_paymentDay));
    // Pre-fill with today's balance (debts as a positive amount owed).
    final current = a == null ? null : ref.read(accountBalancesProvider)[a.id];
    _balance = TextEditingController(
      text: current == null
          ? ''
          : Money(
              a!.isDebt ? -current.minorUnits : current.minorUnits,
              current.currency,
            ).toDecimalString(),
    );
    _kind = a?.kind ?? AccountKind.debit;
    _currency = a?.currency ?? Currency.hnl;
    _payFrom = a?.payFromAccountId;
  }

  @override
  void dispose() {
    _name.dispose();
    _otherName.dispose();
    _last4.dispose();
    _installment.dispose();
    _day.dispose();
    _balance.dispose();
    super.dispose();
  }

  bool get _isLoan => _kind == AccountKind.loan;

  bool get _isDebt => _kind == AccountKind.credit || _isLoan;

  /// The typed balance, signed for storage (debts negative). Null when the
  /// field is empty; throws [FormatException] when it is not a valid amount.
  Money? _parseBalance(String text) {
    final t = text.trim().replaceAll(',', '');
    if (t.isEmpty) return null;
    final m = Money.parse(t, _currency);
    if (m.minorUnits.abs() > 100000000000) {
      throw const FormatException('too large');
    }
    if (_isDebt && m.minorUnits < 0) {
      throw const FormatException('debt must be positive');
    }
    return _isDebt ? Money(-m.minorUnits, _currency) : m;
  }

  static String _dayLabel(int? day) => day == null ? '' : 'El $day de cada mes';

  /// A loan is charged on a day of the month; the calendar picks a date and
  /// only its day is kept.
  Future<void> _pickPaymentDay() async {
    final now = DateTime.now();
    final day = _paymentDay;
    final lastOfMonth = DateTime(now.year, now.month + 1, 0).day;
    final picked = await showDatePicker(
      context: context,
      initialDate: day == null
          ? now
          : DateTime(now.year, now.month, day.clamp(1, lastOfMonth)),
      firstDate: DateTime(now.year - 1),
      lastDate: DateTime(now.year + 2, 12, 31),
      helpText: 'Fecha de pago',
    );
    if (picked == null || !mounted) return;
    setState(() {
      _paymentDay = picked.day;
      _day.text = _dayLabel(picked.day);
    });
  }

  Future<void> _save() async {
    if (_saving || !(_formKey.currentState?.validate() ?? false)) return;
    final draft = AccountDraft(
      name: _name.text,
      kind: _kind,
      currency: _currency,
      institution: switch (_institution) {
        _noInstitution => null,
        _otherInstitution => _otherName.text,
        final known => known,
      },
      matchLast4: AccountDraft.parseLast4(_last4.text) ?? const [],
      loanInstallment: _isLoan
          ? parseAmount(_installment.text, _currency)
          : null,
      paymentDay: _isLoan || _kind == AccountKind.credit ? _paymentDay : null,
      statementDay: _kind == AccountKind.credit ? _statementDay : null,
      payFromAccountId: _isLoan ? _payFrom : null,
      balance: _parseBalance(_balance.text),
    );
    setState(() {
      _saving = true;
      _error = null;
    });
    final problem = await saveAccount(ref, draft, id: widget.existing?.id);
    if (!mounted) return;
    if (problem == null) {
      Navigator.of(context).pop();
    } else {
      setState(() {
        _saving = false;
        _error = problem;
      });
    }
  }

  Future<void> _archive() async {
    final existing = widget.existing!;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Archivar cuenta'),
        content: Text(
          '"${existing.name}" dejará de aparecer. '
          'Sus movimientos se conservan.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Archivar'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _saving = true);
    try {
      await ref.read(accountEditorProvider).archive(existing.id);
      ref.read(syncControllerProvider).requestSync();
      if (mounted) Navigator.of(context).pop();
    } on Exception {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = 'Necesitas conexión para archivar.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final payers = (ref.watch(accountsProvider).value ?? const <Account>[])
        .where(
          (a) => a.kind != AccountKind.loan && a.id != widget.existing?.id,
        )
        .toList();

    return Padding(
      padding: EdgeInsets.fromLTRB(
        24,
        8,
        24,
        24 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                widget.existing == null ? 'Nueva cuenta' : 'Editar cuenta',
                style: theme.textTheme.titleLarge,
              ),
              const SizedBox(height: 16),
              DropdownButtonFormField<String>(
                isExpanded: true,
                key: const Key('account.institution'),
                initialValue: _institution,
                decoration: const InputDecoration(labelText: 'Banco'),
                items: [
                  for (final i in knownInstitutions)
                    DropdownMenuItem(value: i, child: Text(i)),
                  const DropdownMenuItem(
                    value: _otherInstitution,
                    child: Text('Otro'),
                  ),
                  const DropdownMenuItem(
                    value: _noInstitution,
                    child: Text('Ninguno (efectivo)'),
                  ),
                ],
                onChanged: (v) => setState(() => _institution = v ?? ''),
              ),
              if (_institution == _otherInstitution) ...[
                const SizedBox(height: 12),
                TextFormField(
                  controller: _otherName,
                  decoration: const InputDecoration(
                    labelText: 'Nombre del banco',
                  ),
                  validator: (v) =>
                      (v ?? '').trim().isEmpty ? 'Escribe el banco' : null,
                ),
              ],
              const SizedBox(height: 12),
              TextFormField(
                key: const Key('account.name'),
                controller: _name,
                decoration: const InputDecoration(
                  labelText: 'Nombre',
                  hintText: 'Ej. Débito lempiras',
                ),
                validator: (v) {
                  final n = (v ?? '').trim();
                  return n.isEmpty || n.length > 60 ? 'De 1 a 60 letras' : null;
                },
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  for (final k in AccountKind.values)
                    ChoiceChip(
                      avatar: Icon(
                        accountKindIcon(k),
                        size: 18,
                        color: _kind == k ? OrdoColors.onAccent : null,
                      ),
                      label: Text(accountKindLabel(k)),
                      selected: _kind == k,
                      onSelected: (_) => setState(() => _kind = k),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              SegmentedTabs<Currency>(
                maxWidth: double.infinity,
                options: const [
                  (Currency.hnl, 'Lempiras'),
                  (Currency.usd, 'Dólares'),
                ],
                selected: _currency,
                onSelected: (c) => setState(() => _currency = c),
              ),
              const SizedBox(height: 12),
              TextFormField(
                key: const Key('account.last4'),
                controller: _last4,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Últimos 4 dígitos (opcional)',
                  helperText:
                      'De la cuenta y de sus tarjetas, separados por coma. '
                      'Sirven para reconocer los correos del banco.',
                  helperMaxLines: 2,
                ),
                validator: (v) => AccountDraft.parseLast4(v ?? '') == null
                    ? 'Grupos de 4 números, separados por coma'
                    : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                key: const Key('account.balance'),
                controller: _balance,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                  signed: true,
                ),
                decoration: InputDecoration(
                  labelText: switch (_kind) {
                    AccountKind.loan => 'Lo que debes hoy (opcional)',
                    AccountKind.credit => 'Deuda actual (opcional)',
                    _ => 'Saldo actual (opcional)',
                  },
                  prefixText: '${_currency.symbol} ',
                  helperText: _isLoan
                      ? 'Cada cuota confirmada lo irá bajando.'
                      : 'Lo que muestra hoy tu banco. Desde ahora se le '
                            'suman tus movimientos.',
                  helperMaxLines: 2,
                ),
                validator: (v) {
                  try {
                    _parseBalance(v ?? '');
                    return null;
                  } on FormatException {
                    return 'Monto no válido';
                  }
                },
              ),
              if (_kind == AccountKind.credit) ...[
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: _DayField(
                        key: const Key('account.statementDay'),
                        label: 'Día de corte',
                        value: _statementDay,
                        onChanged: (d) => setState(() => _statementDay = d),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _DayField(
                        key: const Key('account.cardPayDay'),
                        label: 'Fecha límite de pago',
                        value: _paymentDay,
                        onChanged: (d) => setState(() => _paymentDay = d),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  'Con estas fechas Hoy te avisa cuándo pagar la tarjeta y '
                  'cuánto llevas gastado desde el corte.',
                  style: theme.textTheme.bodySmall,
                ),
              ],
              if (_isLoan) ...[
                const SizedBox(height: 12),
                TextFormField(
                  key: const Key('account.installment'),
                  controller: _installment,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: const InputDecoration(labelText: 'Cuota mensual'),
                  validator: (v) => parseAmount(v ?? '', _currency) == null
                      ? 'Monto no válido'
                      : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  key: const Key('account.day'),
                  controller: _day,
                  readOnly: true,
                  onTap: _pickPaymentDay,
                  decoration: const InputDecoration(
                    labelText: 'Día de pago',
                    suffixIcon: Icon(Icons.calendar_month_outlined),
                    helperText:
                        'Elige la próxima fecha de pago; se repite ese '
                        'día cada mes y la cuota aparece en "Por revisar".',
                    helperMaxLines: 2,
                  ),
                  validator: (_) =>
                      _paymentDay == null ? 'Elige el día de pago' : null,
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String?>(
                  isExpanded: true,
                  initialValue: payers.any((p) => p.id == _payFrom)
                      ? _payFrom
                      : null,
                  decoration: const InputDecoration(labelText: 'Se paga desde'),
                  items: [
                    const DropdownMenuItem(child: Text('Sin especificar')),
                    for (final p in payers)
                      DropdownMenuItem(
                        value: p.id,
                        child: Text(
                          p.institution == null
                              ? p.name
                              : '${p.institution} · ${p.name}',
                        ),
                      ),
                  ],
                  onChanged: (v) => setState(() => _payFrom = v),
                ),
              ],
              if (_error != null) ...[
                const SizedBox(height: 12),
                Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
              ],
              const SizedBox(height: 20),
              FilledButton(
                key: const Key('account.save'),
                onPressed: _saving ? null : _save,
                child: const Text('Guardar'),
              ),
              if (widget.existing != null)
                TextButton(
                  onPressed: _saving ? null : _archive,
                  child: const Text('Archivar cuenta'),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A day of the month, 1 to 31, or none.
class _DayField extends StatelessWidget {
  const _DayField({
    required this.label,
    required this.value,
    required this.onChanged,
    super.key,
  });

  final String label;
  final int? value;
  final ValueChanged<int?> onChanged;

  @override
  Widget build(BuildContext context) => DropdownButtonFormField<int?>(
    isExpanded: true,
    initialValue: value,
    decoration: InputDecoration(labelText: label),
    menuMaxHeight: 320,
    items: [
      const DropdownMenuItem(child: Text('Sin definir')),
      for (var d = 1; d <= 31; d++)
        DropdownMenuItem(value: d, child: Text('El $d')),
    ],
    onChanged: onChanged,
  );
}
