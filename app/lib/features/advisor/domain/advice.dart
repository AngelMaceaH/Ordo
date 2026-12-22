import 'package:intl/intl.dart';
import 'package:ordo/core/money/money.dart';
import 'package:ordo/features/advisor/domain/purchase_check.dart';
import 'package:ordo/features/planning/domain/planning_logic.dart';

/// A question already answered, to follow the conversation.
typedef PastQuestion = ({String question, String answer});

/// The user has no more questions today.
final class AdviceLimitReached implements Exception {
  const AdviceLimitReached();
}

/// The AI that puts a [PurchaseCheck] into words.
abstract interface class AdviceService {
  /// Throws [AdviceLimitReached], or anything else when it is unavailable.
  Future<String> explain({
    required String question,
    required List<String> facts,
    required List<PastQuestion> history,
  });
}

/// The backend's limits on facts.
const int _maxFacts = 30;
const int _maxFact = 200;

/// Everything about [c] the AI gets to know: totals, what is due and what is
/// left in the budgets. Never account numbers nor who the user is.
List<String> purchaseFacts(PurchaseCheck c) {
  final o = c.outlook;
  String money(Money m) => m.format(locale: 'es_419');
  String day(DateTime d) => DateFormat("d 'de' MMMM", 'es').format(d);
  return [
    'Veredicto de Ordo: ${switch (c.verdict) {
      Verdict.yes => 'Sí, puede comprarlo',
      Verdict.wait => 'Mejor espera',
      Verdict.no => 'No le conviene',
      Verdict.unknown => 'No se puede saber, por la moneda del precio',
    }}',
    'Precio: ${money(c.price)}',
    'Hoy es ${day(o.today)}',
    if (c.verdict != Verdict.unknown) ...[
      if (c.canSpend.minorUnits > 0)
        'Lo más que puede gastar hoy sin descuidar sus pagos: '
            '${money(c.canSpend)}'
      else
        'Lo que tiene hoy ya está comprometido con sus pagos',
      if (c.leftAfter.minorUnits > 0)
        'Le sobra después de comprarlo: ${money(c.leftAfter)}',
      if (c.waitUntil case final d?)
        'Le alcanza a partir del ${day(d)}, al recibir su ingreso',
      if (c.touchesGoals)
        'Comprarlo usaría dinero que sus metas necesitan este mes',
    ],
    'Débito y efectivo, sin contar ahorros: ${money(o.available)}',
    if (!o.pendingExpenses.isZero)
      'Gastos por revisar, ya restados: ${money(o.pendingExpenses)}',
    'Gasto habitual al mes: ${money(o.everydayPerMonth)}',
    if (!o.goalsPerMonth.isZero)
      'Sus metas necesitan al mes: ${money(o.goalsPerMonth)}',
    for (final g in o.gaps)
      ?switch (g) {
        DataGap.noSpendableAccount => null,
        DataGap.otherCurrency => 'Aviso: hay pagos en otra moneda sin sumar',
        DataGap.balanceNotSet => 'Aviso: hay cuentas sin saldo inicial',
        DataGap.pendingReview => 'Aviso: hay movimientos por revisar',
        DataGap.stale =>
          'Aviso: sin movimientos en la última semana, los datos pueden '
              'estar desactualizados',
        DataGap.noRecurringIncome => 'Aviso: sin ingreso fijo registrado',
        DataGap.noSpendingHistory => 'Aviso: gasto habitual desconocido',
      },
    for (final d in o.dues) _dueFact(d, day(d.due), money(d.amount)),
    for (final b in o.budgets)
      b.left.isNegative
          ? 'Presupuesto de ${_clean(b.category)}: pasado por '
                '${money(b.left.abs())}'
          : 'Presupuesto de ${_clean(b.category)}: quedan ${money(b.left)}',
  ].take(_maxFacts).toList();
}

String _dueFact(DueItem d, String day, String amount) =>
    '${d.income ? 'Ingreso' : 'Pago'} el $day: ${_label(d)}, $amount';

/// Cards and loans go without the name the user gave them.
String _label(DueItem d) => switch (d.kind) {
  DueKind.card => 'tarjeta de crédito',
  DueKind.loan => 'cuota de préstamo',
  DueKind.recurring => _clean(d.label),
};

/// [text] without account or card numbers, short enough for a fact.
String _clean(String text) {
  final s = text.replaceAll(RegExp(r'\d[\d\s-]{2,}\d'), '').trim();
  const most = _maxFact ~/ 3;
  return s.length > most ? s.substring(0, most) : s;
}
