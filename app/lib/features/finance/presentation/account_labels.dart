import 'package:flutter/material.dart';
import 'package:ordo/features/finance/domain/entities/account.dart';

String accountKindLabel(AccountKind kind) => switch (kind) {
  AccountKind.cash => 'Efectivo',
  AccountKind.debit => 'Débito',
  AccountKind.credit => 'Crédito',
  AccountKind.savings => 'Ahorro',
  AccountKind.contribution => 'Aportaciones',
  AccountKind.loan => 'Préstamo',
};

IconData accountKindIcon(AccountKind kind) => switch (kind) {
  AccountKind.cash => Icons.payments_outlined,
  AccountKind.debit => Icons.account_balance_wallet_outlined,
  AccountKind.credit => Icons.credit_card,
  AccountKind.savings => Icons.savings_outlined,
  AccountKind.contribution => Icons.volunteer_activism_outlined,
  AccountKind.loan => Icons.request_quote_outlined,
};
