import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ordo/app/appearance.dart';

void main() {
  DateTime at(int h, [int m = 0]) => DateTime(2026, 12, 21, h, m);

  test('automatic mode is light from 6:00 to 17:59', () {
    expect(brightnessFor(Appearance.auto, at(5, 59)), Brightness.dark);
    expect(brightnessFor(Appearance.auto, at(6)), Brightness.light);
    expect(brightnessFor(Appearance.auto, at(17, 59)), Brightness.light);
    expect(brightnessFor(Appearance.auto, at(18)), Brightness.dark);
    expect(brightnessFor(Appearance.auto, at(0)), Brightness.dark);
  });

  test('manual modes ignore the hour', () {
    expect(brightnessFor(Appearance.light, at(23)), Brightness.light);
    expect(brightnessFor(Appearance.dark, at(12)), Brightness.dark);
  });

  test('the switch cycles through every mode', () {
    expect(Appearance.auto.next, Appearance.light);
    expect(Appearance.light.next, Appearance.dark);
    expect(Appearance.dark.next, Appearance.auto);
  });
}
