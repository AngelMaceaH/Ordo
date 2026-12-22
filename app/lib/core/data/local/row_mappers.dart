import 'package:ordo/core/data/local/app_database.dart';
import 'package:ordo/core/money/money.dart';
import 'package:ordo/features/finance/domain/entities/account.dart';
import 'package:ordo/features/finance/domain/entities/transaction.dart';

/// Translates between domain enums and the server vocabulary used in both the
/// local DB and the API.
abstract final class Wire {
  static String status(TransactionStatus s) => switch (s) {
    TransactionStatus.confirmed => 'confirmed',
    TransactionStatus.pendingReview => 'pending_review',
  };

  static TransactionStatus parseStatus(String s) => switch (s) {
    'confirmed' => TransactionStatus.confirmed,
    'pending_review' => TransactionStatus.pendingReview,
    _ => throw FormatException('Unknown transaction status', s),
  };

  static TransactionDirection parseDirection(String s) =>
      TransactionDirection.values.byName(s);

  static TransactionSource parseSource(String s) =>
      TransactionSource.values.byName(s);

  static AccountKind parseAccountKind(String s) => AccountKind.values.byName(s);
}

extension TransactionRowMapper on TransactionRow {
  Transaction toDomain() => Transaction(
    id: id,
    userId: userId,
    direction: Wire.parseDirection(direction),
    amount: Money(amountMinor, Currency.fromCode(currency)),
    // Rows pulled from the server carry UTC; the UI works in local time.
    occurredAt: occurredAt.toLocal(),
    source: Wire.parseSource(source),
    status: Wire.parseStatus(status),
    accountId: accountId,
    toAccountId: toAccountId,
    loan: loan == null ? null : LoanRole.values.byName(loan!),
    counterparty: counterparty,
    installments: installments,
    loanDueOn: loanDueOn == null ? null : DateTime.parse(loanDueOn!),
    categoryId: categoryId,
    merchant: merchant,
    note: note,
    externalRef: externalRef,
  );
}

extension AccountRowMapper on AccountRow {
  Account toDomain() => Account(
    id: id,
    name: name,
    kind: Wire.parseAccountKind(kind),
    currency: Currency.fromCode(currency),
    institution: institution,
    matchLast4: matchLast4.isEmpty ? const [] : matchLast4.split(','),
    loanInstallment: loanInstallmentMinor == null
        ? null
        : Money(loanInstallmentMinor!, Currency.fromCode(currency)),
    paymentDay: paymentDay,
    statementDay: statementDay,
    payFromAccountId: payFromAccountId,
    balance: balanceMinor == null
        ? null
        : Money(balanceMinor!, Currency.fromCode(currency)),
    balanceAt: balanceAt?.toLocal(),
  );
}
