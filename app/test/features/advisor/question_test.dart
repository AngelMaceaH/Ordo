import 'package:flutter_test/flutter_test.dart';
import 'package:ordo/core/money/money.dart';
import 'package:ordo/features/advisor/domain/question.dart';

void main() {
  final today = DateTime(2026, 12, 22, 15);
  Question read(String text) => readQuestion(text, today);

  test('finds the day of the purchase', () {
    for (final (text, day) in [
      ('una casa con prima de 200,000 en abril', DateTime(2027, 4)),
      ('un viaje de L 5,000 el 15 de Marzo de 2028', DateTime(2028, 3, 15)),
      ('una tele de 8 mil en 3 meses', DateTime(2027, 3)),
      ('¿y si espero un mes?', DateTime(2027)),
      ('¿y el próximo mes?', DateTime(2027)),
      ('¿y el año que viene?', DateTime(2027)),
      ('unos tenis en dos semanas', DateTime(2027, 1, 5)),
      ('unos regalos en diciembre', null),
      ('unos tenis', null),
    ]) {
      expect(read(text).on, day, reason: text);
    }
  });

  test('a date is not the price', () {
    expect(
      read('unos tenis de 1200 en 3 meses').price,
      const Money(120000, Currency.hnl),
    );
    expect(read('¿y si espero 2 meses?').price, isNull);
  });

  test('tells other questions from purchases', () {
    for (final q in [
      '¿Cúanto ahorré este mes?',
      '¿En qué gasto más?',
      '¿Cuánto debo?',
      '¿Gasté más de 500 en comida?',
      '¿Cómo van mis hábitos?',
      '¿Hice 3 días de ejercicio?',
      '¿Puedo comprar el café con mi XP?',
      '¿Qué recompensa canjeo?',
    ]) {
      expect(read(q).general, isTrue, reason: q);
    }
    for (final q in [
      'Unos tenis de L 1,200',
      '¿Cuánto me queda si compro una tele de 8 mil?',
      'Ahora sí, dime si es viable',
      'Zapatos para hacer ejercicio de L 1,500',
      'Una casa donde la prima son 200,000 lempiras en abril',
    ]) {
      expect(read(q).general, isFalse, reason: q);
    }
  });
}
