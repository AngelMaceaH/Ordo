import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ordo/core/data/data_providers.dart';
import 'package:ordo/features/auth/presentation/session_providers.dart';
import 'package:ordo/features/capture/data/supabase_kash_handles_repository.dart';
import 'package:ordo/features/capture/domain/kash_handles.dart';
import 'package:ordo/features/finance/data/supabase_account_editor.dart';
import 'package:ordo/features/finance/domain/account_draft.dart';
import 'package:ordo/features/finance/domain/entities/account.dart';
import 'package:ordo/features/finance/domain/repositories/account_editor.dart';
import 'package:ordo/features/finance/presentation/account_form_sheet.dart';
import 'package:ordo/features/finance/presentation/account_labels.dart';
import 'package:ordo/features/finance/presentation/finance_providers.dart';

final accountEditorProvider = Provider<AccountEditor>(
  (ref) => SupabaseAccountEditor(ref.watch(supabaseClientProvider)),
);

final kashHandlesRepositoryProvider = Provider<KashHandlesRepository>(
  (ref) => SupabaseKashHandlesRepository(ref.watch(supabaseClientProvider)),
);

final kashHandlesProvider = FutureProvider<List<String>>(
  (ref) => ref.watch(kashHandlesRepositoryProvider).fetch(),
);

const _moneyLocale = 'es_HN';

/// Groups accounts by institution: known banks in a fixed order, then any
/// other institution alphabetically, then accounts without one (cash).
List<(String, List<Account>)> groupByInstitution(List<Account> accounts) {
  final groups = <String, List<Account>>{};
  for (final a in accounts) {
    groups.putIfAbsent(a.institution ?? '', () => []).add(a);
  }
  int rank(String k) {
    if (k.isEmpty) return 1 << 20;
    final i = knownInstitutions.indexOf(k);
    return i >= 0 ? i : knownInstitutions.length;
  }

  final keys = groups.keys.toList()
    ..sort((a, b) {
      final r = rank(a).compareTo(rank(b));
      return r != 0 ? r : a.compareTo(b);
    });
  return [
    for (final k in keys) (k.isEmpty ? 'Efectivo y otras' : k, groups[k]!),
  ];
}

class AccountsPage extends ConsumerWidget {
  const AccountsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final accounts = ref.watch(accountsProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Mis cuentas')),
      floatingActionButton: FloatingActionButton.extended(
        icon: const Icon(Icons.add),
        label: const Text('Agregar cuenta'),
        onPressed: () => unawaited(showAccountForm(context)),
      ),
      body: accounts.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, _) => const Center(child: Text('No se pudieron cargar.')),
        data: (list) {
          if (list.isEmpty) {
            return const Center(
              child: Text('Agrega tus cuentas para organizar tus movimientos.'),
            );
          }
          final byId = {for (final a in list) a.id: a};
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
            children: [
              for (final (title, group) in groupByInstitution(list)) ...[
                Padding(
                  padding: const EdgeInsets.fromLTRB(4, 16, 4, 4),
                  child: Text(
                    title,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                Card(
                  child: Column(
                    children: [
                      for (final a in group)
                        ListTile(
                          leading: Icon(accountKindIcon(a.kind)),
                          title: Text(a.name),
                          subtitle: Text(_subtitle(a, byId)),
                          onTap: () => unawaited(
                            showAccountForm(context, existing: a),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
              const _KashSection(),
            ],
          );
        },
      ),
    );
  }
}

/// Kash moves money between banks; it holds no money, so it is not an
/// account. The user's own Kash users tell own-account moves from payments.
class _KashSection extends ConsumerWidget {
  const _KashSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final handles = ref.watch(kashHandlesProvider);
    final value = handles.value ?? const <String>[];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 24, 4, 4),
          child: Text('Kash', style: Theme.of(context).textTheme.titleMedium),
        ),
        Card(
          child: ListTile(
            leading: const Icon(Icons.swap_horiz),
            title: Text(
              handles.isLoading
                  ? 'Cargando…'
                  : value.isEmpty
                  ? 'Agrega tu usuario de Kash'
                  : 'Tus usuarios: ${KashHandles.format(value)}',
            ),
            subtitle: const Text(
              'Lo que envíes a estos usuarios es un movimiento entre tus '
              'cuentas y no cuenta como gasto. A otras personas, sí.',
            ),
            onTap: handles.isLoading
                ? null
                : () => unawaited(_edit(context, ref, value)),
          ),
        ),
      ],
    );
  }

  Future<void> _edit(
    BuildContext context,
    WidgetRef ref,
    List<String> current,
  ) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => _KashHandlesDialog(initial: current),
    );
    if (saved ?? false) ref.invalidate(kashHandlesProvider);
  }
}

class _KashHandlesDialog extends ConsumerStatefulWidget {
  const _KashHandlesDialog({required this.initial});

  final List<String> initial;

  @override
  ConsumerState<_KashHandlesDialog> createState() => _KashHandlesDialogState();
}

class _KashHandlesDialogState extends ConsumerState<_KashHandlesDialog> {
  late final _text = TextEditingController(
    text: KashHandles.format(widget.initial),
  );
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final handles = KashHandles.parse(_text.text);
    if (handles == null) {
      setState(() => _error = 'Usuarios como #amacea2, separados por coma');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref.read(kashHandlesRepositoryProvider).save(handles);
      if (mounted) Navigator.of(context).pop(true);
    } on KashHandlesFailure {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = 'Necesitas conexión para guardar.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Tus usuarios de Kash'),
    content: TextField(
      key: const Key('kash.handles'),
      controller: _text,
      autofocus: true,
      decoration: InputDecoration(
        hintText: '#amacea2',
        helperText: 'Solo los tuyos, no los de otras personas.',
        errorText: _error,
      ),
    ),
    actions: [
      TextButton(
        onPressed: _saving ? null : () => Navigator.of(context).pop(false),
        child: const Text('Cancelar'),
      ),
      FilledButton(
        onPressed: _saving ? null : _save,
        child: const Text('Guardar'),
      ),
    ],
  );
}

String _subtitle(Account a, Map<String, Account> byId) {
  final parts = <String>[accountKindLabel(a.kind), a.currency.code];
  if (a.matchLast4.isNotEmpty) {
    parts.add(a.matchLast4.map((d) => '••$d').join(', '));
  }
  final installment = a.loanInstallment;
  if (a.kind == AccountKind.loan && installment != null) {
    final from = byId[a.payFromAccountId]?.name;
    parts.add(
      'Cuota ${installment.format(locale: _moneyLocale)} el día ${a.paymentDay}'
      '${from == null ? '' : ' desde $from'}',
    );
  }
  return parts.join(' · ');
}

/// Saves through [AccountEditor], then pulls so the list reflects it.
Future<String?> saveAccount(
  WidgetRef ref,
  AccountDraft draft, {
  String? id,
}) async {
  final problem = draft.validate();
  if (problem != null) return problem;
  final editor = ref.read(accountEditorProvider);
  try {
    if (id == null) {
      await editor.create(draft);
    } else {
      await editor.update(id, draft);
    }
    ref.read(syncControllerProvider).requestSync();
    return null;
  } on AccountEditFailure catch (e) {
    return switch (e.reason) {
      AccountEditFailureReason.invalid => 'Revisa los datos de la cuenta.',
      AccountEditFailureReason.network =>
        'Necesitas conexión para guardar cuentas.',
    };
  }
}
