import 'package:flutter_test/flutter_test.dart';
import 'package:ordo/core/money/money.dart';
import 'package:ordo/features/advisor/domain/purchase_price.dart';

void main() {
  const h = Currency.hnl;
  const u = Currency.usd;
  <String, Money?>{
    '¿Puedo comprar unos tenis de L 1,200?': const Money(120000, h),
    'audífonos L1200.50': const Money(120050, h),
    'una tele de 8 mil': const Money(800000, h),
    '1.5 mil en ropa': const Money(150000, h),
    'cena de 850 lempiras': const Money(85000, h),
    '2 camisas de L 500': const Money(50000, h),
    r'un juego de $60': const Money(6000, u),
    '60 dólares': const Money(6000, u),
    'cuesta 900': const Money(90000, h),
    'el iPhone 15 de Lps. 18,000': const Money(1800000, h),
    'la oferta del 5': const Money(500, h),
    '2 camisas de 500': null,
    'L 500 o L 900': null,
    '¿puedo salir a comer?': null,
    'gratis, L 0': null,
  }.forEach((text, price) {
    test(text, () => expect(priceIn(text), price));
  });
}
