import 'package:ordo/core/money/money.dart';
import 'package:ordo/features/finance/domain/entities/account.dart';

/// Institutions the app offers; must match the names the capture pipeline
/// uses for bank senders (supabase/functions/_shared/capture/parsers/registry.ts).
/// Kash is not listed: it is an app that moves money between banks, not a
/// place where money is held.
const knownInstitutions = ['BAC', 'Banpaís', 'ELGA', 'Ficohsa'];

/// Values for creating or editing an account, validated before saving.
final class AccountDraft {
  const AccountDraft({
    required this.name,
    required this.kind,
    required this.currency,
    this.institution,
    this.matchLast4 = const [],
    this.loanInstallment,
    this.paymentDay,
    this.statementDay,
    this.payFromAccountId,
    this.balance,
  });

  final String name;
  final AccountKind kind;
  final Currency currency;
  final String? institution;
  final List<String> matchLast4;
  final Money? loanInstallment;
  final int? paymentDay;
  final int? statementDay;
  final String? payFromAccountId;

  /// Current balance, signed (debts negative); null leaves it unset.
  final Money? balance;

  static final RegExp _last4 = RegExp(r'^\d{4}$');

  /// Parses "1234, 5678" into distinct 4-digit groups; null if any is invalid.
  static List<String>? parseLast4(String input) {
    final parts = input
        .split(RegExp(r'[\s,;]+'))
        .where((p) => p.isNotEmpty)
        .toList();
    if (parts.any((p) => !_last4.hasMatch(p)) || parts.length > 6) return null;
    return parts.toSet().toList(growable: false);
  }

  /// First problem found, in Spanish, or null when valid.
  String? validate() {
    final n = name.trim();
    if (n.isEmpty || n.length > 60) return 'El nombre debe tener 1 a 60 letras';
    if (matchLast4.length > 6 || matchLast4.any((d) => !_last4.hasMatch(d))) {
      return 'Los últimos 4 dígitos deben ser grupos de 4 números';
    }
    if (kind == AccountKind.loan) {
      final installment = loanInstallment;
      if (installment == null || installment.minorUnits <= 0) {
        return 'Indica la cuota del préstamo';
      }
      if (installment.currency != currency) {
        return 'La cuota debe estar en la moneda de la cuenta';
      }
      final day = paymentDay;
      if (day == null || day < 1 || day > 31) {
        return 'El día de pago debe estar entre 1 y 31';
      }
    }
    for (final d in [
      if (kind == AccountKind.credit) paymentDay,
      statementDay,
    ]) {
      if (d != null && (d < 1 || d > 31)) {
        return 'Los días deben estar entre 1 y 31';
      }
    }
    final b = balance;
    if (b != null) {
      if (b.currency != currency) {
        return 'El saldo debe estar en la moneda de la cuenta';
      }
      if (b.minorUnits.abs() > 100000000000) return 'Saldo demasiado grande';
    }
    return null;
  }

  Map<String, Object?> toRow() {
    final isLoan = kind == AccountKind.loan;
    final isCard = kind == AccountKind.credit;
    final inst = institution?.trim();
    return {
      'name': name.trim(),
      'kind': kind.name,
      'currency': currency.code,
      'institution': (inst == null || inst.isEmpty) ? null : inst,
      'match_last4': matchLast4,
      'loan_installment_minor': isLoan ? loanInstallment?.minorUnits : null,
      'payment_day': isLoan || isCard ? paymentDay : null,
      'statement_day': isCard ? statementDay : null,
      'pay_from_account_id': isLoan ? payFromAccountId : null,
      // The server stamps balance_at when this changes.
      'balance_minor': balance?.minorUnits,
    };
  }
}
