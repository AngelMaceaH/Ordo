import 'package:intl/intl.dart';
import 'package:meta/meta.dart';
import 'package:ordo/core/money/money.dart';
import 'package:ordo/features/advisor/domain/purchase_check.dart';
import 'package:ordo/features/finance/domain/account_portfolio.dart';
import 'package:ordo/features/planning/domain/planning.dart';
import 'package:ordo/features/planning/domain/planning_logic.dart';
import 'package:ordo/features/reports/domain/report.dart';

/// A question already answered, to follow the conversation.
typedef PastQuestion = ({String question, String answer});

/// The user has no more questions today.
final class AdviceLimitReached implements Exception {
  const AdviceLimitReached();
}

/// The AI that answers from the facts it is given.
abstract interface class AdviceService {
  /// Throws [AdviceLimitReached], or anything else when it is unavailable.
  Future<String> explain({
    required String question,
    required List<String> facts,
    required List<PastQuestion> history,
  });
}

/// How a goal is going.
typedef GoalStatus = ({SavingsGoal goal, Money now, Money? perMonth});

/// Everything about the user's money the answers are based on.
@immutable
final class MoneyPicture {
  const MoneyPicture({
    required this.outlook,
    required this.month,
    required this.lastMonth,
    required this.portfolio,
    required this.goals,
  });

  final MoneyOutlook outlook;
  final Report month;
  final Report lastMonth;
  final Portfolio portfolio;
  final List<GoalStatus> goals;
}

/// Most facts about money; the backend takes 90 with those of the rest.
const int _maxFacts = 60;
const int _maxFact = 200;

String _money(Money m) => m.format(locale: 'es_419');
String _day(DateTime d) => DateFormat("d 'de' MMMM", 'es').format(d);
String _dayAndYear(DateTime d) =>
    DateFormat("d 'de' MMMM 'de' y", 'es').format(d);
String _month(DateTime d) => DateFormat("MMMM 'de' y", 'es').format(d);

/// What the AI gets to know: totals, categories, what is due, goals and the
/// months ahead, and [check] when the question is about a purchase. Never
/// account numbers, merchants nor who the user is.
List<String> moneyFacts(
  MoneyPicture p, {
  PurchaseCheck? check,
  bool followUp = false,
}) {
  final o = p.outlook;
  final currency = o.currency;
  Money of(Holding h) => Money(p.portfolio.of(h), currency);
  return [
    'Hoy es ${_dayAndYear(o.today)}',
    if (check != null) ..._purchaseFacts(check, followUp: followUp),
    'Dinero para gastar (débito y efectivo): ${_money(o.available)}',
    if (!o.pendingExpenses.isZero)
      'Gastos por revisar, aún sin restar: ${_money(o.pendingExpenses)}',
    'En cuentas de ahorro: ${_money(of(Holding.savings))}',
    if (!of(Holding.contributions).isZero)
      'Aportaciones bloqueadas: ${_money(of(Holding.contributions))}',
    'Debe en tarjetas: ${_money(of(Holding.cards))}',
    'Debe en préstamos: ${_money(of(Holding.loans))}',
    ..._monthFacts('Este mes, hasta hoy', p.month),
    if (p.month.projectedExpense case final e?)
      'Este mes terminaría con gastos de: ${_money(e)}',
    ..._monthFacts('El mes pasado', p.lastMonth),
    'En un mes normal, ingresos fijos: ${_money(o.fixedIncome)}',
    'En un mes normal, pagos fijos: ${_money(o.fixedPayments)}',
    'En un mes normal, otros gastos: ${_money(o.everydayPerMonth)}',
    if (!o.gaps.contains(DataGap.noRecurringIncome))
      o.monthlyLeft.isNegative
          ? 'En un mes normal le faltan: ${_money(o.monthlyLeft.abs())}'
          : 'En un mes normal le sobran: ${_money(o.monthlyLeft)}',
    ..._forecastFacts(o),
    for (final g in p.goals.take(6)) _goalFact(g),
    if (!o.goalsPerMonth.isZero)
      'Sus metas con fecha necesitan al mes: ${_money(o.goalsPerMonth)}',
    for (final g in o.gaps) ?_gapFact(g),
    for (final d in o.dues.take(14)) _dueFact(d, _day(d.due), _money(d.amount)),
    for (final b in o.budgets)
      b.left.isNegative
          ? 'Presupuesto de ${cleanName(b.category)} este mes: pasado por '
                '${_money(b.left.abs())}'
          : 'Presupuesto de ${cleanName(b.category)} este mes: quedan '
                '${_money(b.left)}',
  ].take(_maxFacts).toList();
}

List<String> _purchaseFacts(PurchaseCheck c, {required bool followUp}) {
  final day = c.on == null ? 'hoy' : 'el ${_dayAndYear(c.on!)}';
  return [
    if (followUp)
      'Compra de la que venían hablando, por si la pregunta sigue sobre ella:',
    'Precio: ${_money(c.price)}',
    'Fecha de la compra: $day',
    'Veredicto de la compra: ${switch (c.verdict) {
      Verdict.yes => 'Sí, puede comprarlo',
      Verdict.wait => 'Mejor espera',
      Verdict.no => 'No le conviene',
      Verdict.unknown => 'No se puede saber, por la moneda del precio',
    }}',
    if (c.verdict != Verdict.unknown) ...[
      if (c.canSpend.minorUnits > 0)
        'Lo más que puede gastar $day sin descuidar sus pagos: '
            '${_money(c.canSpend)}'
      else
        'Lo que tendría $day ya está comprometido con sus pagos',
      if (c.leftAfter.isNegative)
        'Le falta para esa compra $day: ${_money(c.leftAfter.abs())}'
      else
        'Le sobra después de comprarlo: ${_money(c.leftAfter)}',
      if (c.waitUntil case final d?)
        'Le alcanza a partir del ${_day(d)}, al recibir su ingreso',
      if (c.reachedIn case final d?)
        'A su ritmo normal, sin usar ahorros, le alcanzaría en ${_month(d)}'
      else if (c.verdict == Verdict.no &&
          !c.outlook.gaps.contains(DataGap.noRecurringIncome))
        'A su ritmo normal no le alcanzaría en los próximos años',
      if (c.touchesGoals) 'Comprarlo usaría dinero que necesitan sus metas',
    ],
  ];
}

List<String> _monthFacts(String name, Report r) {
  final since = r.trackedSince;
  if (since == null || !since.isBefore(r.period.to)) {
    return ['$name: sin movimientos registrados'];
  }
  final left = r.incomeToDate - r.expenseToDate;
  final rate = percentOf(left.minorUnits, r.incomeToDate.minorUnits);
  return [
    '$name es ${_month(r.period.name)}',
    '$name tuvo ingresos de: ${_money(r.incomeToDate)}',
    '$name tuvo gastos de: ${_money(r.expenseToDate)}',
    if (r.incomeToDate.isZero)
      '$name no tiene ingresos registrados, así que no se sabe cuánto ahorró'
    else if (left.isNegative)
      '$name gastó más de lo que ingresó, por ${_money(left.abs())}'
    else
      '$name ahorró, el $rate% de sus ingresos: ${_money(left)}',
    if (!r.other.saved.isZero)
      '$name pasó a cuentas de ahorro: ${_money(r.other.saved)}',
    if (r.startsLate)
      '$name está incompleto: sus registros empiezan el ${_day(since)}',
    for (final c in r.categories.take(5))
      '$name gastó en ${cleanName(c.label)}: ${_money(c.toDate ?? c.total)}',
  ];
}

/// The next year, three months to a fact.
List<String> _forecastFacts(MoneyOutlook o) {
  if (o.gaps.contains(DataGap.noRecurringIncome)) return const [];
  final forecast = MoneyForecast(o);
  const title = 'Lo más que podría gastar de una vez, si sigue igual';
  String on(int month) {
    final first = DateTime(o.today.year, o.today.month + month);
    final money = forecast.canSpendOn(first);
    return '${_month(first)} '
        '${money.isNegative ? 'nada' : _money(money)}';
  }

  return [
    for (var m = 1; m <= 12; m += 3)
      '$title: ${on(m)}; ${on(m + 1)}; ${on(m + 2)}',
  ];
}

String _goalFact(GoalStatus g) {
  final goal = g.goal;
  return 'Meta ${cleanName(goal.name)}: lleva ${_money(g.now)} de '
      '${_money(goal.target)}'
      '${goal.targetDate == null ? '' : ', para ${_month(goal.targetDate!)}'}'
      '${g.perMonth == null ? '' : ', necesita ${_money(g.perMonth!)} al mes'}';
}

String? _gapFact(DataGap g) => switch (g) {
  DataGap.noSpendableAccount =>
    'Aviso: no tiene cuentas de débito ni efectivo en Ordo, así que no se '
        'puede calcular si le alcanza una compra. Se agregan en Cuentas',
  DataGap.otherCurrency => 'Aviso: hay pagos en otra moneda sin sumar',
  DataGap.balanceNotSet => 'Aviso: hay cuentas sin saldo inicial',
  DataGap.pendingReview => 'Aviso: hay movimientos por revisar',
  DataGap.stale =>
    'Aviso: sin movimientos en la última semana, los datos pueden estar '
        'desactualizados',
  DataGap.noRecurringIncome =>
    'Aviso: sin ingreso fijo registrado, no se puede proyectar',
  DataGap.noSpendingHistory => 'Aviso: gasto habitual desconocido',
};

String _dueFact(DueItem d, String day, String amount) =>
    '${d.income ? 'Ingreso' : 'Pago'} el $day: ${_label(d)}, $amount';

/// Cards and loans go without the name the user gave them.
String _label(DueItem d) => switch (d.kind) {
  DueKind.card => 'tarjeta de crédito',
  DueKind.loan => 'cuota de préstamo',
  DueKind.recurring => cleanName(d.label),
};

/// [text], written by the user, without account or card numbers and short
/// enough for a fact.
String cleanName(String text) {
  final s = text.replaceAll(RegExp(r'\d[\d\s-]{2,}\d'), '').trim();
  const most = _maxFact ~/ 4;
  return s.length > most ? s.substring(0, most) : s;
}
