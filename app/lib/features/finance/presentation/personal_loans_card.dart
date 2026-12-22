import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:ordo/app/theme.dart';
import 'package:ordo/app/ui/glass.dart';
import 'package:ordo/core/money/money.dart';
import 'package:ordo/features/finance/domain/personal_loans.dart';

const String _moneyLocale = 'es_419';

/// Money the user has lent: what each person still owes, and how much of
/// it has come back.
class OwedToYouCard extends StatelessWidget {
  const OwedToYouCard({required this.loans, super.key});

  final List<PersonalLoan> loans;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final open = loans.where((l) => !l.isSettled).toList();
    final settled = loans.length - open.length;
    final totals = <Currency, Money>{};
    for (final l in open) {
      final c = l.pending.currency;
      totals[c] = (totals[c] ?? Money(0, c)) + l.pending;
    }
    return GlassCard(
      key: const Key('accounts.owed'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          CardHeader(
            'Te deben',
            icon: Icons.handshake_outlined,
            trailing: Text(
              totals.isEmpty
                  ? 'Nada pendiente'
                  : totals.values
                        .map((m) => m.format(locale: _moneyLocale))
                        .join(' + '),
              style: sora(15, FontWeight.w700).copyWith(color: OrdoColors.mint),
            ),
          ),
          const SizedBox(height: 12),
          if (open.isEmpty)
            Text(
              'Todos te pagaron. Marca un gasto como préstamo para verlo aquí.',
              style: theme.textTheme.bodySmall,
            ),
          for (final l in open) ...[
            _LoanRow(loan: l),
            const SizedBox(height: 12),
          ],
          if (settled > 0)
            Text(
              settled == 1
                  ? '1 préstamo ya pagado'
                  : '$settled préstamos ya pagados',
              style: theme.textTheme.bodySmall,
            ),
        ],
      ),
    );
  }
}

class _LoanRow extends StatelessWidget {
  const _LoanRow({required this.loan});

  final PersonalLoan loan;

  @override
  Widget build(BuildContext context) {
    final small = Theme.of(context).textTheme.bodySmall;
    final lent = loan.lent.minorUnits;
    final back = lent == 0 ? 0.0 : (loan.repaid.minorUnits / lent).clamp(0, 1);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                loan.person,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: sora(14, FontWeight.w600),
              ),
            ),
            Text(
              loan.pending.format(locale: _moneyLocale),
              style: sora(14, FontWeight.w700),
            ),
          ],
        ),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(99),
          child: LinearProgressIndicator(
            value: back.toDouble(),
            minHeight: 6,
            backgroundColor: OrdoColors.glass,
            color: OrdoColors.mint,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          'Te devolvió ${loan.repaid.format(locale: _moneyLocale)} de '
          '${loan.lent.format(locale: _moneyLocale)} · '
          'último movimiento ${DateFormat('d MMM', 'es').format(loan.lastAt)}',
          style: small,
        ),
      ],
    );
  }
}
