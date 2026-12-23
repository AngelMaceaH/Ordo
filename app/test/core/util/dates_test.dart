import 'package:flutter_test/flutter_test.dart';
import 'package:ordo/core/util/dates.dart';

void main() {
  test('the Monday of a week is the one of its local day', () {
    for (var h = 0; h < 24 * 8; h++) {
      final utc = DateTime.utc(2026, 12, 20).add(Duration(hours: h));
      expect(mondayOf(utc), mondayOf(utc.toLocal()));
      expect(mondayOf(utc).weekday, DateTime.monday);
    }
  });
}
