import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:ordo/app/privacy.dart';
import 'package:ordo/core/money/money.dart';
import 'package:ordo/features/finance/domain/money_month.dart';
import 'package:ordo/features/finance/presentation/transaction_tile.dart';
import 'package:ordo/features/planning/domain/month_close.dart';

/// "diciembre".
String closeMonthName(DateTime month) => DateFormat.MMMM('es').format(month);

/// "30 nov – 19 dic".
String closeDates(MoneyMonth m) {
  final f = DateFormat('d MMM', 'es');
  return '${f.format(m.from)} – ${f.format(m.lastDay)}';
}

/// One line for the rating.
String closeVerdict(MonthClose c) => switch (c.stars) {
  5 => '¡Mes excelente!',
  4 => '¡Muy buen mes!',
  3 => 'Buen mes, con margen para mejorar',
  2 => 'Mes ajustado',
  1 => 'Mes difícil: el próximo lo volteamos',
  _ => 'Sin calificación: no hay ingresos registrados',
};

/// How to read the points of [criterion].
String closeCriterionText(MonthClose c, CloseCriterion criterion) =>
    switch (criterion) {
      CloseCriterion.saving =>
        c.savedPct! < 0
            ? 'Gastaste más de lo que entró'
            : 'Guardaste el ${c.savedPct} % (el máximo es con 20 %)',
      CloseCriterion.budgets =>
        '${c.budgeted.length - c.exceeded.length} de ${c.budgeted.length} '
            'categorías dentro de su tope',
      CloseCriterion.trend =>
        c.expense.compareTo(c.previousExpense!) <= 0
            ? 'No gastaste más que el mes anterior'
            : 'Gastaste más que el mes anterior',
    };

String closeCriterionName(CloseCriterion c) => switch (c) {
  CloseCriterion.saving => 'Ahorro',
  CloseCriterion.budgets => 'Topes',
  CloseCriterion.trend => 'Contra el mes anterior',
};

/// What the month leaves to learn, the most important first.
List<(IconData, String)> closeConclusions(
  MonthClose c, {
  required bool hidden,
}) {
  String money(int minor) => masked(
    Money(minor, Currency.hnl).format(locale: 'es_419'),
    hidden: hidden,
  );
  final pct = c.savedPct;
  final spent = c.expense.minorUnits;
  final exceeded = c.exceeded;
  final before = c.previousExpense?.minorUnits;
  final top = c.categories.where((r) => r.spent > 0).firstOrNull;
  final previous = closeMonthName(
    DateTime(c.period.month.year, c.period.month.month - 1),
  );
  return [
    if (pct != null)
      pct < 0
          ? (
              Icons.trending_down,
              'Gastaste ${money(-c.saved.minorUnits)} más de lo que te entró.',
            )
          : (
              Icons.savings_outlined,
              'De cada L100 que te entraron, guardaste L$pct.',
            ),
    for (final r in exceeded.take(2))
      (
        Icons.warning_amber_rounded,
        'Te pasaste en ${r.category.name} por '
            '${money(r.covered - r.limit!)}.',
      ),
    if (exceeded.length > 2)
      (
        Icons.warning_amber_rounded,
        'En total, ${exceeded.length} categorías pasaron su tope.',
      ),
    if (exceeded.isEmpty && c.budgeted.isNotEmpty)
      (
        Icons.verified_outlined,
        c.running
            ? 'Hasta hoy, ninguna categoría pasa su tope.'
            : 'Ninguna categoría pasó su tope.',
      ),
    if (!c.running && before != null && before > 0 && before != spent)
      spent < before
          ? (
              Icons.south_east,
              'Gastaste ${money(before - spent)} menos que en $previous.',
            )
          : (
              Icons.north_east,
              'Gastaste ${money(spent - before)} más que en $previous.',
            ),
    if (top != null && spent > 0)
      (
        Icons.pie_chart_outline,
        '${top.category.name} se llevó el ${top.spent * 100 ~/ spent} % de '
            'tu gasto: ${money(top.spent)}.',
      ),
    if (c.biggest case final t?)
      (
        Icons.receipt_long_outlined,
        'Tu gasto más grande fue ${transactionTitle(t)}: '
            '${money(t.amount.minorUnits)}.',
      ),
    if (pct != null && pct < 20)
      (
        Icons.flag_outlined,
        'Para guardar el 20 % te faltaron '
            '${money(c.income.minorUnits ~/ 5 - c.saved.minorUnits)}.',
      ),
  ];
}
