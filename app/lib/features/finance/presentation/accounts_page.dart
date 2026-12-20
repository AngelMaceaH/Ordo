import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ordo/core/data/data_providers.dart';
import 'package:ordo/features/auth/presentation/session_providers.dart';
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
            ],
          );
        },
      ),
    );
  }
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
