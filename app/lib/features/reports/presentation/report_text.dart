import 'package:intl/intl.dart';
import 'package:ordo/app/privacy.dart';
import 'package:ordo/core/money/money.dart';
import 'package:ordo/features/finance/presentation/transaction_tile.dart';
import 'package:ordo/features/reports/domain/report.dart';
import 'package:ordo/features/reports/domain/report_period.dart';

/// Amounts as the report writes them, or dots while the user hides them.
final class ReportMoney {
  const ReportMoney({required this.hidden});

  final bool hidden;

  String call(Money m) => masked(
    m.minorUnits < 0
        ? '-${(-m).format(locale: 'es_419')}'
        : m.format(locale: 'es_419'),
    hidden: hidden,
    symbol: m.currency.symbol,
  );

  /// "L12k" for the axes; nothing while hidden.
  String axis(int minor, Currency c) {
    if (hidden) return '';
    final units = minor ~/ c.factor;
    if (units < 1000) return '${c.symbol}$units';
    final tenths = units ~/ 100;
    final rest = tenths % 10;
    return '${c.symbol}${tenths ~/ 10}${rest == 0 ? '' : '.$rest'}k';
  }
}

String _date(String pattern, DateTime d) => DateFormat(pattern, 'es').format(d);

String shortDay(DateTime d) => _date('d MMM', d);

/// "2026", "Diciembre 2026", "oct – dic 2026", "21 – 27 dic 2026".
String periodLabel(ReportPeriod p) {
  final last = p.span == ReportSpan.week
      ? DateTime(p.to.year, p.to.month, p.to.day - 1)
      : p.months.last.month;
  return switch (p.span) {
    ReportSpan.year => '${p.name.year}',
    ReportSpan.quarter =>
      '${toBeginningOfSentenceCase(_date('MMM', p.name))} – '
          '${_date('MMM y', last)}',
    ReportSpan.month => toBeginningOfSentenceCase(_date('MMMM y', p.name)),
    ReportSpan.week =>
      p.from.month == last.month
          ? '${p.from.day} – ${_date('d MMM y', last)}'
          : '${shortDay(p.from)} – ${_date('d MMM y', last)}',
  };
}

/// "el mes anterior", to end a comparison.
String previousName(ReportSpan s) => switch (s) {
  ReportSpan.week => 'la semana anterior',
  ReportSpan.month => 'el mes anterior',
  ReportSpan.quarter => 'el trimestre anterior',
  ReportSpan.year => 'el año anterior',
};

String thisName(ReportSpan s) => switch (s) {
  ReportSpan.week => 'esta semana',
  ReportSpan.month => 'este mes',
  ReportSpan.quarter => 'este trimestre',
  ReportSpan.year => 'este año',
};

String bucketName(ReportBucket b, ReportSpan s) => switch (s) {
  ReportSpan.year => toBeginningOfSentenceCase(_date('MMMM', b.name)),
  ReportSpan.quarter =>
    '${shortDay(b.from)} – '
        '${shortDay(DateTime(b.to.year, b.to.month, b.to.day - 1))}',
  ReportSpan.month || ReportSpan.week => toBeginningOfSentenceCase(
    _date("EEEE d 'de' MMM", b.from),
  ),
};

const List<String> weekdayShort = [
  'lun',
  'mar',
  'mié',
  'jue',
  'vie',
  'sáb',
  'dom',
];

const List<String> _weekdaysPlural = [
  'lunes',
  'martes',
  'miércoles',
  'jueves',
  'viernes',
  'sábados',
  'domingos',
];

String plural(int n, String one, String many) => '$n ${n == 1 ? one : many}';

/// Headline and detail of [f].
(String, String) findingText(Finding f, ReportMoney money, ReportSpan span) {
  final amount = f.amount == null ? '' : money(f.amount!);
  final label = f.label == null ? '' : readableName(f.label!);
  final currency = f.amount?.currency ?? Currency.hnl;
  final small = money(Money(sizeLimits(currency).first, currency));
  return switch (f.kind) {
    FindingKind.incomeJustBefore => (
      'Te entró $amount el ${shortDay(f.day!)}',
      'Fue justo antes de ${thisName(span)}, por eso el ahorro se ve más '
          'bajo de lo que fue.',
    ),
    FindingKind.weekday => (
      'Los ${_weekdaysPlural[f.weekday! - 1]} gastas más',
      '$amount en promedio, ${_times(f.pct!)} un día normal. No cuenta '
          'pagos fijos ni cuotas.',
    ),
    FindingKind.topCategory => (
      '$label se lleva el ${f.pct}%',
      '$amount de todo lo que gastaste.',
    ),
    FindingKind.categoryUp => (
      '$label subió ${f.pct}%',
      '$amount más que ${previousName(span)} a esta altura.',
    ),
    FindingKind.frequentMerchant => (
      '${f.count} veces en $label',
      'Suman $amount.',
    ),
    FindingKind.smallPurchases => (
      '${f.count} compras pequeñas',
      'De menos de $small cada una. Juntas suman $amount.',
    ),
    FindingKind.fewLargePurchases => (
      '${f.count} gastos son el ${f.pct}%',
      'Tus más grandes suman $amount.',
    ),
    FindingKind.lentMoreThanSpent => (
      'Prestaste $amount',
      'Es más de lo que gastaste. No cuenta como gasto, pero sí salió de '
          'tus cuentas.',
    ),
    FindingKind.uncategorized => (
      '${f.pct}% del gasto sin categoría',
      '${plural(f.count!, 'gasto', 'gastos')}. Ponles una para ver mejor '
          'en qué se va.',
    ),
  };
}

/// "2.1 veces" from 210.
String _times(int pct) {
  final tenths = divRound(pct, 10);
  final rest = tenths % 10;
  return '${tenths ~/ 10}${rest == 0 ? '' : '.$rest'} veces';
}
