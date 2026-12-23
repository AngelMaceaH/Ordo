import 'package:ordo/core/util/dates.dart';
import 'package:ordo/features/planning/domain/planning_logic.dart';

/// Days before a payment is due when the phone tells, and again that day.
const List<int> paymentNoticeDays = [3, 0];

/// What the phone says one morning.
typedef PaymentNotice = ({DateTime day, String title, String text});

/// The notices of what is [due], one for each day that has any. They name no
/// amount: a card's changes until it is paid.
List<PaymentNotice> paymentNotices(Iterable<DueItem> due, DateTime today) {
  final from = dayOf(today);
  final byDay = <DateTime, List<(DueItem, int)>>{};
  for (final item in due) {
    if (item.income) continue;
    for (final before in paymentNoticeDays) {
      final day = addDays(dayOf(item.due), -before);
      if (day.isBefore(from)) continue;
      (byDay[day] ??= []).add((item, before));
    }
  }
  String name(DueItem d) =>
      d.kind == DueKind.card ? 'Tarjeta ${d.label}' : d.label;
  String when(int days) => days == 0 ? 'vence hoy' : 'vence en $days días';
  return [
    for (final MapEntry(key: day, value: items)
        in byDay.entries.toList()..sort((a, b) => a.key.compareTo(b.key)))
      items.length == 1
          ? (
              day: day,
              title: '${name(items.single.$1)} ${when(items.single.$2)}',
              text: items.single.$2 == 0
                  ? 'Si ya está pagado, no tienes que hacer nada.'
                  : 'Asegúrate de tener el dinero listo.',
            )
          : (
              day: day,
              title: 'Tienes ${items.length} pagos cerca',
              text: [
                for (final (item, days) in items) '${name(item)} ${when(days)}',
              ].join('\n'),
            ),
  ];
}

/// The notices of payments of this phone.
abstract interface class PaymentReminder {
  Future<bool> isOn();

  /// False when the user does not let Ordo notify.
  Future<bool> turnOn();
  Future<void> turnOff();

  /// Replaces what it has to say.
  Future<void> tell(List<PaymentNotice> notices);
}
