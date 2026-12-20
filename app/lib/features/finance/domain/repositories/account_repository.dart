import 'package:ordo/features/finance/domain/entities/account.dart';

abstract interface class AccountRepository {
  /// Non-archived accounts, ordered by name.
  Stream<List<Account>> watchActive();
}
