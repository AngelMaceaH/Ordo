import 'package:flutter_test/flutter_test.dart';
import 'package:ordo/core/data/local/row_mappers.dart';
import 'package:ordo/features/finance/domain/entities/transaction.dart';

void main() {
  test('every Postgres transaction_source value maps', () {
    for (final s in ['manual', 'email', 'notification', 'scheduled']) {
      expect(Wire.parseSource(s).name, s);
    }
    expect(Wire.parseSource('scheduled'), TransactionSource.scheduled);
  });
}
