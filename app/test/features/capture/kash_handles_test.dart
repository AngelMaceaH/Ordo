import 'package:flutter_test/flutter_test.dart';
import 'package:ordo/features/capture/domain/kash_handles.dart';

void main() {
  test('parse normalizes, dedupes and rejects bad entries', () {
    expect(KashHandles.parse(''), isEmpty);
    expect(KashHandles.parse('#AMacea2, amacea2 #otro_1'), [
      'amacea2',
      'otro_1',
    ]);
    expect(KashHandles.parse('#a'), isNull);
    expect(KashHandles.parse('mi usuario!'), isNull);
    expect(KashHandles.parse('a1 b1 c1 d1 e1 f1'), isNull);
  });

  test('format adds the #', () {
    expect(KashHandles.format(['amacea2', 'x9']), '#amacea2, #x9');
  });
}
