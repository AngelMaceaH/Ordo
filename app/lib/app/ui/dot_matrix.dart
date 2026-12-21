import 'package:flutter/material.dart';
import 'package:ordo/app/theme.dart';

/// Big LED-style text for headline figures. Dots light up left to right
/// whenever the text changes.
class DotMatrixText extends StatelessWidget {
  const DotMatrixText(
    this.text, {
    this.dot = 6,
    this.color = OrdoColors.text,
    super.key,
  });

  final String text;

  /// Dot pitch in logical pixels; a glyph is 5 x 7 dots.
  final double dot;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final glyphs = text.toUpperCase().split('').map(_glyph).toList();
    final columns = glyphs.fold<int>(0, (n, g) => n + g.width + 1);
    return Semantics(
      label: text,
      child: TweenAnimationBuilder<double>(
        key: ValueKey(text),
        tween: Tween(begin: 0, end: 1),
        duration: const Duration(milliseconds: 900),
        curve: Curves.easeOutCubic,
        builder: (_, t, _) => CustomPaint(
          size: Size(columns * dot, 7 * dot),
          painter: _DotsPainter(glyphs, dot, color, t),
        ),
      ),
    );
  }
}

class _Glyph {
  const _Glyph(this.rows) : width = 5;
  const _Glyph.narrow(this.rows) : width = 2;

  final List<String> rows;
  final int width;
}

const _blank = _Glyph.narrow(['', '', '', '', '', '', '']);

_Glyph _glyph(String c) => _font[c] ?? _blank;

const Map<String, _Glyph> _font = {
  '0': _Glyph(['.###.', '#...#', '#..##', '#.#.#', '##..#', '#...#', '.###.']),
  '1': _Glyph(['..#..', '.##..', '..#..', '..#..', '..#..', '..#..', '.###.']),
  '2': _Glyph(['.###.', '#...#', '....#', '...#.', '..#..', '.#...', '#####']),
  '3': _Glyph(['####.', '....#', '....#', '.###.', '....#', '....#', '####.']),
  '4': _Glyph(['...#.', '..##.', '.#.#.', '#..#.', '#####', '...#.', '...#.']),
  '5': _Glyph(['#####', '#....', '####.', '....#', '....#', '#...#', '.###.']),
  '6': _Glyph(['..##.', '.#...', '#....', '####.', '#...#', '#...#', '.###.']),
  '7': _Glyph(['#####', '....#', '...#.', '..#..', '.#...', '.#...', '.#...']),
  '8': _Glyph(['.###.', '#...#', '#...#', '.###.', '#...#', '#...#', '.###.']),
  '9': _Glyph(['.###.', '#...#', '#...#', '.####', '....#', '...#.', '.##..']),
  'L': _Glyph(['#....', '#....', '#....', '#....', '#....', '#....', '#####']),
  r'$': _Glyph(['..#..', '.####', '#.#..', '.###.', '..#.#', '####.', '..#..']),
  'U': _Glyph(['#...#', '#...#', '#...#', '#...#', '#...#', '#...#', '.###.']),
  'S': _Glyph(['.####', '#....', '#....', '.###.', '....#', '....#', '####.']),
  '-': _Glyph(['.....', '.....', '.....', '.###.', '.....', '.....', '.....']),
  '+': _Glyph(['.....', '..#..', '..#..', '#####', '..#..', '..#..', '.....']),
  '%': _Glyph(['##..#', '##..#', '...#.', '..#..', '.#...', '#..##', '#..##']),
  '.': _Glyph.narrow(['..', '..', '..', '..', '..', '##', '##']),
  ',': _Glyph.narrow(['..', '..', '..', '..', '..', '.#', '#.']),
  ':': _Glyph.narrow(['..', '##', '##', '..', '##', '##', '..']),
};

class _DotsPainter extends CustomPainter {
  _DotsPainter(this.glyphs, this.pitch, this.color, this.t);

  final List<_Glyph> glyphs;
  final double pitch;
  final Color color;
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    final columns = size.width / pitch;
    final off = Paint()..color = color.withValues(alpha: 0.07);
    final glow = Paint()
      ..color = color.withValues(alpha: 0.35)
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, pitch * 0.5);
    final r = pitch * 0.36;
    var x0 = 0;
    for (final g in glyphs) {
      for (var row = 0; row < 7; row++) {
        final line = g.rows.isEmpty ? '' : g.rows[row];
        for (var col = 0; col < g.width; col++) {
          final c = Offset((x0 + col + 0.5) * pitch, (row + 0.5) * pitch);
          final lit = col < line.length && line[col] == '#';
          if (!lit) {
            canvas.drawCircle(c, r * 0.8, off);
            continue;
          }
          // Sweep left to right: each column turns on a little later.
          final start = (x0 + col) / columns * 0.6;
          final a = ((t - start) / 0.4).clamp(0.0, 1.0);
          if (a == 0) {
            canvas.drawCircle(c, r * 0.8, off);
            continue;
          }
          canvas
            ..drawCircle(c, r * 1.4, glow)
            ..drawCircle(c, r, Paint()..color = color.withValues(alpha: a));
        }
      }
      x0 += g.width + 1;
    }
  }

  @override
  bool shouldRepaint(_DotsPainter old) =>
      old.t != t || old.glyphs != glyphs || old.color != color;
}
