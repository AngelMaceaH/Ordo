import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ordo/app/module.dart';
import 'package:ordo/app/theme.dart';

double _contrast(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
}

void main() {
  for (final (name, palette, module) in [
    for (final m in AppModule.values) ...[
      ('${m.name} light', OrdoPalette.light, m),
      ('${m.name} dark', OrdoPalette.dark, m),
    ],
  ]) {
    test('$name text reads on every surface (WCAG AA)', () {
      OrdoColors.palette = palette;
      OrdoColors.module = module;
      addTearDown(() {
        OrdoColors.palette = OrdoPalette.dark;
        OrdoColors.module = AppModule.finance;
      });
      final surfaces = {
        'page': OrdoColors.night,
        'card': OrdoColors.card,
        'sheet': OrdoColors.sheet,
        'soft': OrdoColors.glass,
      };
      final texts = {
        'text': OrdoColors.text,
        'muted': OrdoColors.textMuted,
        'faint': OrdoColors.textFaint,
        'accent': OrdoColors.accent,
        'income': OrdoColors.income,
        'expense': OrdoColors.expense,
        'warning': OrdoColors.warning,
      };
      for (final s in surfaces.entries) {
        for (final t in texts.entries) {
          expect(
            _contrast(t.value, s.value),
            greaterThanOrEqualTo(4.5),
            reason: '${t.key} on ${s.key}',
          );
        }
      }
      expect(
        _contrast(OrdoColors.onAccent, OrdoColors.accent),
        greaterThanOrEqualTo(4.5),
        reason: 'content of a filled button',
      );
    });
  }
}
