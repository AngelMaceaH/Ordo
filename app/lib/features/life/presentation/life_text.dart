import 'package:intl/intl.dart';
import 'package:ordo/core/util/dates.dart';

String shortDay(DateTime day, DateTime today) => DateFormat(
  day.year == today.year ? "d 'de' MMMM" : "d 'de' MMMM 'de' y",
  'es',
).format(day);

/// When a step is due, as the user reads it.
String stepDay(DateTime due, DateTime today) =>
    switch (daysBetween(today, due)) {
      < 0 => 'Era para el ${shortDay(due, today)}',
      0 => 'Hoy',
      1 => 'Mañana',
      _ => shortDay(due, today),
    };
