import 'package:flutter_test/flutter_test.dart';
import 'package:ordo/features/capture/domain/capture_alias.dart';

void main() {
  test('validate mirrors the server rule', () {
    expect(CaptureAlias.validate('angel'), isNull);
    expect(CaptureAlias.validate('maria.p-2'), isNull);
    expect(CaptureAlias.validate('a'), isNotNull);
    expect(CaptureAlias.validate('-angel'), isNotNull);
    expect(CaptureAlias.validate('ángel'), isNotNull);
    expect(CaptureAlias.validate('a' * 32), isNotNull);
  });

  test('suggest builds an ascii alias from the first name', () {
    expect(CaptureAlias.suggest('Ángel Macea'), 'angel');
    expect(CaptureAlias.suggest('  Begoña '), 'begona');
    expect(CaptureAlias.suggest('X'), 'yo');
  });

  test('address inserts the plus alias', () {
    expect(
      CaptureAlias.address('ordo.capturas@gmail.com', 'angel'),
      'ordo.capturas+angel@gmail.com',
    );
    expect(CaptureAlias.address('invalid', 'angel'), isNull);
  });
}
