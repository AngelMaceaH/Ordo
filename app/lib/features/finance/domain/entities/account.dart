import 'package:meta/meta.dart';
import 'package:ordo/core/money/money.dart';

/// Mirrors `account_kind` in Postgres.
enum AccountKind { cash, debit, credit, savings }

@immutable
final class Account {
  const Account({
    required this.id,
    required this.name,
    required this.kind,
    required this.currency,
    this.cardLast4,
  });

  final String id;
  final String name;
  final AccountKind kind;
  final Currency currency;
  final String? cardLast4;
}
