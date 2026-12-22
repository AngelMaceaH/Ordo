import 'package:ordo/core/money/money.dart';

final _amount = RegExp(
  r'(us\$|\$|usd|lps?\.?|hnl|l\.?)?\s*'
  r'(?<![\d.,])(\d{1,3}(?:,\d{3})+(?:\.\d{1,2})?|\d+(?:\.\d{1,2})?)(?![\d]|[.,]\d)'
  r'\s*(mil\b)?\s*(d[oó]lares?\b|usd\b|lempiras?\b|lps?\b|hnl\b)?',
  caseSensitive: false,
);

/// The price in a question such as "¿puedo comprar unos tenis de L 1,200?".
/// An amount with a currency wins over a bare number ("2 camisas de L 500").
/// Null when there is none, or when it is not clear which one it is.
Money? priceIn(String text) {
  final marked = <Money>{};
  final bare = <Money>{};
  for (final m in _amount.allMatches(text)) {
    // "L" must be its own word: not the end of "del 5".
    var before = m.group(1)?.toLowerCase();
    if (before != null &&
        m.start > 0 &&
        RegExp('[a-záéíóúñ]', caseSensitive: false).hasMatch(
          text[m.start - 1],
        )) {
      before = null;
    }
    final after = m.group(4)?.toLowerCase();
    final dollars =
        (before != null && (before.contains(r'$') || before == 'usd')) ||
        (after != null && (after.startsWith('d') || after == 'usd'));
    final currency = dollars ? Currency.usd : Currency.hnl;
    var price = Money.parse(m.group(2)!, currency);
    if (m.group(3) != null) price = Money(price.minorUnits * 1000, currency);
    // Past any real purchase: a phone or card number.
    if (price.minorUnits <= 0 || price.minorUnits > 100000000000) continue;
    (before != null || after != null || m.group(3) != null ? marked : bare).add(
      price,
    );
  }
  if (marked.length == 1) return marked.first;
  return marked.isEmpty && bare.length == 1 ? bare.first : null;
}
