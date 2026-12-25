import '../ui.dart';

/// Numbers drawn as a 5 × 7 dot matrix, like a departure board.
class DotDigits extends StatelessWidget {
  final String text;
  final double dot;
  final double gap;
  final Color color;
  const DotDigits({super.key, required this.text, this.dot = 6, this.gap = 3, required this.color});

  static const _rows = 7;
  static const _cols = 5;
  static const Map<String, List<String>> _glyphs = {
    '0': ['01110', '10001', '10011', '10101', '11001', '10001', '01110'],
    '1': ['00100', '01100', '00100', '00100', '00100', '00100', '01110'],
    '2': ['01110', '10001', '00001', '00010', '00100', '01000', '11111'],
    '3': ['11110', '00001', '00001', '01110', '00001', '00001', '11110'],
    '4': ['00010', '00110', '01010', '10010', '11111', '00010', '00010'],
    '5': ['11111', '10000', '11110', '00001', '00001', '10001', '01110'],
    '6': ['00110', '01000', '10000', '11110', '10001', '10001', '01110'],
    '7': ['11111', '00001', '00010', '00100', '01000', '01000', '01000'],
    '8': ['01110', '10001', '10001', '01110', '10001', '10001', '01110'],
    '9': ['01110', '10001', '10001', '01111', '00001', '00010', '01100'],
  };

  @override
  Widget build(BuildContext context) {
    final chars = text.split('').where(_glyphs.containsKey).toList();
    final step = dot + gap;
    final charW = _cols * step - gap;
    final spacing = step * 1.2;
    final w = chars.isEmpty ? 0.0 : chars.length * charW + (chars.length - 1) * spacing;
    final h = _rows * step - gap;
    return CustomPaint(
      size: Size(w, h),
      painter: _DotPainter(chars, dot, gap, spacing, color),
    );
  }
}

class _DotPainter extends CustomPainter {
  final List<String> chars;
  final double dot, gap, spacing;
  final Color color;
  _DotPainter(this.chars, this.dot, this.gap, this.spacing, this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final on = Paint()..color = color;
    final off = Paint()..color = color.withValues(alpha: 0.10);
    final step = dot + gap;
    final charW = DotDigits._cols * step - gap;
    var x0 = 0.0;
    for (final ch in chars) {
      final g = DotDigits._glyphs[ch]!;
      for (var r = 0; r < DotDigits._rows; r++) {
        for (var col = 0; col < DotDigits._cols; col++) {
          final c = Offset(x0 + col * step + dot / 2, r * step + dot / 2);
          canvas.drawCircle(c, dot / 2, g[r][col] == '1' ? on : off);
        }
      }
      x0 += charW + spacing;
    }
  }

  @override
  bool shouldRepaint(_DotPainter old) => old.chars.join() != chars.join() || old.color != color || old.dot != dot;
}
