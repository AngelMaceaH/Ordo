import 'package:intl/intl.dart';
import 'package:meta/meta.dart';

/// Exact monetary amount stored as integer minor units (e.g. cents).
///
/// Never use `double` for money: every amount entering the app must be
/// converted to minor units at the boundary (parser, form, API).
@immutable
final class Money implements Comparable<Money> {
  const Money(this.minorUnits, this.currency);

  factory Money.zero(Currency currency) => Money(0, currency);

  /// Parses a decimal string such as `"1,234.50"` or `"1234.5"` without
  /// going through floating point.
  ///
  /// Throws [FormatException] on invalid input or too many decimals.
  factory Money.parse(String input, Currency currency) {
    final normalized = input.trim().replaceAll(',', '');
    final match = _decimal.firstMatch(normalized);
    if (match == null) {
      throw FormatException('Invalid amount', input);
    }
    final negative = match.group(1) == '-';
    final whole = match.group(2)!;
    final fraction = match.group(3) ?? '';
    if (fraction.length > currency.decimals) {
      throw FormatException(
        'Too many decimals for ${currency.code}',
        input,
      );
    }
    final padded = fraction.padRight(currency.decimals, '0');
    final minor = int.parse('$whole$padded');
    return Money(negative ? -minor : minor, currency);
  }

  static final RegExp _decimal = RegExp(r'^(-)?(\d+)(?:\.(\d+))?$');

  final int minorUnits;
  final Currency currency;

  bool get isNegative => minorUnits < 0;
  bool get isZero => minorUnits == 0;

  Money operator +(Money other) {
    _assertSameCurrency(other);
    return Money(minorUnits + other.minorUnits, currency);
  }

  Money operator -(Money other) {
    _assertSameCurrency(other);
    return Money(minorUnits - other.minorUnits, currency);
  }

  Money operator -() => Money(-minorUnits, currency);

  Money abs() => Money(minorUnits.abs(), currency);

  /// Plain decimal text that [Money.parse] reads back, e.g. `1234.50`.
  String toDecimalString() {
    final f = currency.factor;
    final sign = minorUnits < 0 ? '-' : '';
    final abs = minorUnits.abs();
    if (currency.decimals == 0) return '$sign$abs';
    final frac = (abs % f).toString().padLeft(currency.decimals, '0');
    return '$sign${abs ~/ f}.$frac';
  }

  String format({String? locale}) {
    final formatter = NumberFormat.currency(
      locale: locale,
      name: currency.code,
      symbol: currency.symbol,
      decimalDigits: currency.decimals,
    );
    // Division here is display-only; arithmetic stays in integers.
    return formatter.format(minorUnits / currency.factor);
  }

  void _assertSameCurrency(Money other) {
    if (other.currency != currency) {
      throw ArgumentError(
        'Currency mismatch: ${currency.code} vs ${other.currency.code}',
      );
    }
  }

  @override
  int compareTo(Money other) {
    _assertSameCurrency(other);
    return minorUnits.compareTo(other.minorUnits);
  }

  @override
  bool operator ==(Object other) =>
      other is Money &&
      other.minorUnits == minorUnits &&
      other.currency == currency;

  @override
  int get hashCode => Object.hash(minorUnits, currency);

  @override
  String toString() => 'Money($minorUnits ${currency.code})';
}

/// ISO 4217 currencies supported by Ordo.
enum Currency {
  hnl('HNL', 'L', 2),
  usd('USD', r'$', 2);

  const Currency(this.code, this.symbol, this.decimals);

  final String code;
  final String symbol;
  final int decimals;

  int get factor {
    var f = 1;
    for (var i = 0; i < decimals; i++) {
      f *= 10;
    }
    return f;
  }

  static Currency fromCode(String code) => Currency.values.firstWhere(
    (c) => c.code == code.toUpperCase(),
    orElse: () => throw ArgumentError.value(code, 'code', 'Unsupported'),
  );
}
