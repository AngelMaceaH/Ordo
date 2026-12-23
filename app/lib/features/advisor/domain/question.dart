import 'package:meta/meta.dart';
import 'package:ordo/core/money/money.dart';
import 'package:ordo/features/advisor/domain/purchase_check.dart';
import 'package:ordo/features/advisor/domain/purchase_price.dart';
import 'package:ordo/features/finance/domain/movement_filter.dart';

/// What a question is about, read on the device.
@immutable
final class Question {
  const Question({this.price, this.on, this.general = false});

  /// What the purchase costs; null when it is not clear.
  final Money? price;

  /// The later day it is meant for.
  final DateTime? on;

  /// About how something is going ("¿cuánto ahorré?", "¿cómo van mis
  /// hábitos?"), not a purchase.
  final bool general;
}

const _months = [
  'enero',
  'febrero',
  'marzo',
  'abril',
  'mayo',
  'junio',
  'julio',
  'agosto',
  'septiembre',
  'octubre',
  'noviembre',
  'diciembre',
];

const _numbers = {
  'un': 1,
  'una': 1,
  'dos': 2,
  'tres': 3,
  'cuatro': 4,
  'cinco': 5,
  'seis': 6,
  'siete': 7,
  'ocho': 8,
  'nueve': 9,
  'diez': 10,
  'once': 11,
  'doce': 12,
};

final _date = RegExp(
  r'\b(?:(\d{1,2})(?:ro)? de )?'
  '(${_months.join('|')}|setiembre)'
  r'(?: (?:de |del )?(20\d\d))?\b',
);
final _span = RegExp(
  '\\b(?:en|dentro de|espero|espere) (\\d{1,2}|${_numbers.keys.join('|')}) '
  r'(dia|semana|mes|ano)(?:s|es)?\b',
);
final _next = RegExp(
  r'\b(?:(?:proximo|siguiente) (mes|ano)|(mes|ano) (?:que viene|proximo|siguiente))\b',
);
final _purchase = RegExp(
  r'\b(?:compr\w*|cuesta\w*|vale\w*|permit\w*|prima)\b',
);
final _money = RegExp(
  r'\b(?:cuant[oa]s?|ahorr\w*|gast(?:o|e|os|ado|amos|ando)|gan(?:o|e|ado)|'
  r'debo|deudas?|ingresos?|metas?|presupuestos?|saldos?)\b',
);

final _otherModules = RegExp(
  r'\b(?:habitos?|bienestar|ejercicios?|rutinas?|entren\w*|'
  r'peso|sueno|dorm\w*|duerm\w*|animo|nivel|rachas?|recompensas?|'
  r'canje\w*)\b',
);
final _xp = RegExp(r'\bxp\b');
final _currency = RegExp(
  r'(?:\bl(?:ps?)?\.?|\$)\s*\d|\d\s*(?:mil|lempiras?|lps?|dolar(?:es)?)\b',
);

/// Reads [text], asked on [today].
Question readQuestion(String text, DateTime today) {
  // Same length as [text], so what is found can be cut out of it.
  final folded = foldForSearch(text);
  final (on, match) = _dateIn(folded, today);
  // "en 3 meses" is not a price.
  final rest = match == null
      ? text
      : text.replaceRange(match.start, match.end, ' ');
  return Question(
    price: priceIn(rest),
    on: on,
    general:
        // What is paid with XP is not bought with money.
        _xp.hasMatch(folded) ||
        !_purchase.hasMatch(folded) &&
            (_money.hasMatch(folded) ||
                // "Zapatos para hacer ejercicio de L 1,500" is a purchase.
                _otherModules.hasMatch(folded) && !_currency.hasMatch(folded)),
  );
}

(DateTime?, Match?) _dateIn(String text, DateTime today) {
  DateTime? day;
  Match? match;
  if (_date.firstMatch(text) case final m?) {
    match = m;
    final name = m.group(2)!;
    final month = name == 'setiembre' ? 9 : _months.indexOf(name) + 1;
    final year =
        int.tryParse(m.group(3) ?? '') ??
        (month < today.month ? today.year + 1 : today.year);
    final number = int.tryParse(m.group(1) ?? '') ?? 1;
    final last = DateTime(year, month + 1, 0).day;
    day = DateTime(year, month, number.clamp(1, last));
  } else if (_span.firstMatch(text) case final m?) {
    match = m;
    final n = int.tryParse(m.group(1)!) ?? _numbers[m.group(1)]!;
    day = switch (m.group(2)) {
      'dia' => DateTime(today.year, today.month, today.day + n),
      'semana' => DateTime(today.year, today.month, today.day + 7 * n),
      'mes' => DateTime(today.year, today.month + n),
      _ => DateTime(today.year + n, today.month),
    };
  } else if (_next.firstMatch(text) case final m?) {
    match = m;
    day = (m.group(1) ?? m.group(2)) == 'mes'
        ? DateTime(today.year, today.month + 1)
        : DateTime(today.year + 1);
  }
  final known =
      day != null &&
      day.isAfter(today) &&
      !day.isAfter(MoneyForecast.lastDay(today));
  return (known ? day : null, match);
}
