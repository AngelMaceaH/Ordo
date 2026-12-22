import 'package:flutter_test/flutter_test.dart';
import 'package:ordo/core/money/money.dart';

void main() {
  group('Money.parse', () {
    test('parses without floating point error', () {
      expect(Money.parse('0.10', Currency.hnl).minorUnits, 10);
      expect(Money.parse('1,234.5', Currency.hnl).minorUnits, 123450);
      expect(Money.parse('-20', Currency.usd).minorUnits, -2000);
    });

    test('rejects invalid input and excess decimals', () {
      expect(() => Money.parse('abc', Currency.hnl), throwsFormatException);
      expect(() => Money.parse('1.234', Currency.hnl), throwsFormatException);
      expect(() => Money.parse('', Currency.hnl), throwsFormatException);
    });
  });

  group('arithmetic', () {
    test('adds exactly', () {
      final a = Money.parse('0.1', Currency.usd);
      final b = Money.parse('0.2', Currency.usd);
      expect(a + b, Money.parse('0.3', Currency.usd));
    });

    test('refuses mixed currencies', () {
      expect(
        () => const Money(100, Currency.hnl) + const Money(100, Currency.usd),
        throwsArgumentError,
      );
    });
  });

  test('Currency.fromCode', () {
    expect(Currency.fromCode('hnl'), Currency.hnl);
    expect(() => Currency.fromCode('XXX'), throwsArgumentError);
  });

  test('toDecimalString round-trips through parse', () {
    for (final m in const [
      Money(500000, Currency.hnl),
      Money(10605, Currency.hnl),
      Money(7, Currency.usd),
      Money(0, Currency.hnl),
    ]) {
      expect(Money.parse(m.toDecimalString(), m.currency), m);
    }
    expect(const Money(10605, Currency.hnl).toDecimalString(), '106.05');
  });
}
