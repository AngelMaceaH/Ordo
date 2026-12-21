import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ordo/app/theme.dart';
import 'package:ordo/app/ui/glass.dart';
import 'package:ordo/app/ui/page.dart';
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

/// Group title for accounts without an institution.
const cashGroupTitle = 'Efectivo y otras';

/// Groups accounts by institution: known banks in a fixed order, then any
/// other institution alphabetically, then accounts without one (cash).
/// Institutions in [first] go ahead of everything, in that order.
List<(String, List<Account>)> groupByInstitution(
  List<Account> accounts, {
  List<String> first = const [],
}) {
  final groups = <String, List<Account>>{};
  for (final a in accounts) {
    groups.putIfAbsent(a.institution ?? '', () => []).add(a);
  }
  int rank(String k) {
    if (k.isEmpty) return 1 << 20;
    final f = first.indexOf(k);
    if (f >= 0) return f - first.length;
    final i = knownInstitutions.indexOf(k);
    return i >= 0 ? i : knownInstitutions.length;
  }

  final keys = groups.keys.toList()
    ..sort((a, b) {
      final r = rank(a).compareTo(rank(b));
      return r != 0 ? r : a.compareTo(b);
    });
  return [
    for (final k in keys) (k.isEmpty ? cashGroupTitle : k, groups[k]!),
  ];
}

class AccountsPage extends ConsumerWidget {
  const AccountsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final accounts = ref.watch(accountsProvider);
    final count = accounts.value?.length ?? 0;
    return ShellPage(
      title: 'Mis cuentas',
      subtitle: count == 0
          ? 'Ordénalas por banco'
          : '$count ${count == 1 ? 'cuenta' : 'cuentas'} organizadas por banco',
      action: PageAction(
        label: 'Agregar cuenta',
        icon: Icons.add,
        onPressed: () => unawaited(showAccountForm(context)),
      ),
      children: [
        ...accounts.when(
          loading: () => [const Center(child: CircularProgressIndicator())],
          error: (_, _) => [const Text('No se pudieron cargar.')],
          data: (list) {
            if (list.isEmpty) {
              return [
                const GlassCard(
                  child: Text(
                    'Agrega tus cuentas para organizar tus movimientos.',
                  ),
                ),
              ];
            }
            final byId = {for (final a in list) a.id: a};
            return [
              ResponsiveColumns(
                items: [
                  for (final (title, group) in groupByInstitution(list))
                    _InstitutionCard(title: title, accounts: group, byId: byId),
                ],
              ),
            ];
          },
        ),
        const SizedBox(height: 16),
        const _KashSection(),
      ],
    );
  }
}

class _InstitutionCard extends StatelessWidget {
  const _InstitutionCard({
    required this.title,
    required this.accounts,
    required this.byId,
  });

  final String title;
  final List<Account> accounts;
  final Map<String, Account> byId;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return GlassCard(
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [OrdoColors.indigo, Color(0xFF6D28D9)],
                  ),
                  borderRadius: BorderRadius.circular(13),
                ),
                child: Text(
                  title.characters.first.toUpperCase(),
                  style: sora(17, FontWeight.w700),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(child: Text(title, style: theme.textTheme.titleLarge)),
              GlassPill(child: Text('${accounts.length}')),
            ],
          ),
          const SizedBox(height: 10),
          for (final a in accounts)
            _AccountRow(account: a, subtitle: _subtitle(a, byId)),
        ],
      ),
    );
  }
}

class _AccountRow extends StatelessWidget {
  const _AccountRow({required this.account, required this.subtitle});

  final Account account;
  final String subtitle;

  @override
  Widget build(BuildContext context) => InkWell(
    borderRadius: BorderRadius.circular(16),
    onTap: () => unawaited(showAccountForm(context, existing: account)),
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
      child: Row(
        children: [
          IconTile(
            accountKindIcon(account.kind),
            color: _kindColor(account.kind),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  account.name,
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                const SizedBox(height: 2),
                Text(subtitle, style: Theme.of(context).textTheme.bodySmall),
              ],
            ),
          ),
          const Icon(Icons.chevron_right, color: OrdoColors.textFaint),
        ],
      ),
    ),
  );
}

Color _kindColor(AccountKind kind) => switch (kind) {
  AccountKind.cash => OrdoColors.warning,
  AccountKind.debit => OrdoColors.indigoLight,
  AccountKind.credit => OrdoColors.expense,
  AccountKind.savings => OrdoColors.mint,
  AccountKind.contribution => const Color(0xFFC4B5FD),
  AccountKind.loan => const Color(0xFFFDBA74),
};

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
        GlassCard(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
          onTap: handles.isLoading
              ? null
              : () => unawaited(_edit(context, ref, value)),
          child: ListTile(
            leading: const IconTile(Icons.swap_horiz, color: OrdoColors.mint),
            title: Text(
              handles.isLoading
                  ? 'Cargando…'
                  : value.isEmpty
                  ? 'Agrega tu usuario de Kash'
                  : 'Kash: ${KashHandles.format(value)}',
            ),
            subtitle: const Text(
              'Lo que envíes a estos usuarios es un movimiento entre tus '
              'cuentas y no cuenta como gasto. A otras personas, sí.',
            ),
            trailing: const Icon(
              Icons.chevron_right,
              color: OrdoColors.textFaint,
            ),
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
