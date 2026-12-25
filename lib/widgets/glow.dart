import 'dart:math' as math;

import '../theme.dart';
import '../ui.dart';

/// Glowing gradient cards, dot-matrix numbers and the art on subject cards.

// ---------------------------------------------------------------- colours

/// A card colour: a base hue and the gradient built from it.
class Glow {
  final Color base;
  const Glow(this.base);

  static const ember = Glow(Color(0xFFE2622A));
  static const violet = Glow(Color(0xFFA24BC8));
  static const amber = Glow(Color(0xFFD9932B));
  static const teal = Glow(Color(0xFF1F9E8F));
  static const blue = Glow(Color(0xFF3C6FE0));
  static const rose = Glow(Color(0xFFD44B6E));
  static const indigo = Glow(Color(0xFF5A55D9));
  static const emerald = Glow(Color(0xFF2E9E5B));
  static const sky = Glow(Color(0xFF2B92C9));
  static const magenta = Glow(Color(0xFFC2459E));
  static const gold = Glow(Color(0xFFB98A1E));
  static const slate = Glow(Color(0xFF5B6472));

  Color _shift(double dl, {double ds = 0}) {
    final h = HSLColor.fromColor(base);
    return h
        .withLightness((h.lightness + dl).clamp(0.0, 1.0))
        .withSaturation((h.saturation + ds).clamp(0.0, 1.0))
        .toColor();
  }

  Color get light => _shift(0.16, ds: 0.05);
  Color get deep => _shift(-0.22, ds: -0.05);
  Color get darkest => _shift(-0.34, ds: -0.1);
}

// ------------------------------------------------------------- glow card

/// A gradient card with a soft light in one corner, like a lit glass tile.
class GlowCard extends StatelessWidget {
  final Glow glow;
  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry padding;
  final double radius;
  final Alignment lightAt;
  final String? semanticLabel;
  const GlowCard({
    super.key,
    required this.glow,
    required this.child,
    this.onTap,
    this.padding = const EdgeInsets.all(18),
    this.radius = 26,
    this.lightAt = const Alignment(-0.8, 0.9),
    this.semanticLabel,
  });

  @override
  Widget build(BuildContext context) {
    final shape = squircle(radius, side: BorderSide(color: Colors.white.withValues(alpha: 0.10)));
    final card = Material(
      shape: shape,
      clipBehavior: Clip.antiAlias,
      color: glow.darkest,
      child: Ink(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topRight,
            end: Alignment.bottomLeft,
            colors: [glow.darkest, glow.deep, glow.base],
            stops: const [0, 0.55, 1],
          ),
        ),
        child: Ink(
          decoration: BoxDecoration(
            gradient: RadialGradient(
              center: lightAt,
              radius: 1.1,
              colors: [glow.light.withValues(alpha: 0.75), glow.light.withValues(alpha: 0)],
            ),
          ),
          child: InkWell(
            onTap: onTap,
            child: DefaultTextStyle.merge(
              style: const TextStyle(color: Colors.white),
              child: IconTheme.merge(
                data: const IconThemeData(color: Colors.white),
                child: Padding(padding: padding, child: child),
              ),
            ),
          ),
        ),
      ),
    );
    if (semanticLabel == null) return card;
    return Semantics(button: onTap != null, label: semanticLabel, child: card);
  }
}

/// Translucent white label on a glow card ("HIIT", "Fri, 18 Dec").
class GlassChip extends StatelessWidget {
  final String text;
  final IconData? icon;
  const GlassChip(this.text, {super.key, this.icon});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: ShapeDecoration(
          color: Colors.white.withValues(alpha: 0.14),
          shape: squircle(10, side: BorderSide(color: Colors.white.withValues(alpha: 0.12))),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (icon != null) ...[Icon(icon, size: 13, color: Colors.white), const SizedBox(width: 5)],
          Flexible(
            child: Text(text,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                    color: Colors.white, fontSize: 12, fontWeight: FontWeight.w600, letterSpacing: 0.3)),
          ),
        ]),
      );
}

/// White circle with an arrow, seated in a card's corner.
class ArrowCircle extends StatelessWidget {
  final double size;
  final IconData icon;
  const ArrowCircle({super.key, this.size = 40, this.icon = Icons.arrow_outward_rounded});

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
        child: Icon(icon, size: size * 0.48, color: const Color(0xFF17140F)),
      );
}

/// A glass bar with a label and the arrow circle at its end ("Start workout").
class GlassAction extends StatelessWidget {
  final String label;
  final VoidCallback? onTap;
  const GlassAction(this.label, {super.key, this.onTap});

  @override
  Widget build(BuildContext context) => Material(
        color: Colors.white.withValues(alpha: 0.13),
        shape: squircle(22, side: BorderSide(color: Colors.white.withValues(alpha: 0.14))),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 5, 5, 5),
            child: Row(children: [
              Expanded(
                child: Text(label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w500)),
              ),
              const ArrowCircle(size: 38),
            ]),
          ),
        ),
      );
}

/// A row of thin ticks, lit up to [value] (0–1), with a bright marker.
class TickBar extends StatelessWidget {
  final double value;
  final double height;
  final Color color;
  const TickBar({super.key, required this.value, this.height = 28, this.color = Colors.white});

  @override
  Widget build(BuildContext context) => Semantics(
        label: '${(value * 100).round()} percent',
        child: SizedBox(height: height, width: double.infinity, child: CustomPaint(painter: _TickPainter(value.clamp(0, 1), color))),
      );
}

class _TickPainter extends CustomPainter {
  final double value;
  final Color color;
  _TickPainter(this.value, this.color);

  @override
  void paint(Canvas canvas, Size size) {
    const gap = 3.0, w = 2.2;
    final n = (size.width / (w + gap)).floor();
    final lit = (n * value).round();
    final on = Paint()..color = color.withValues(alpha: 0.92);
    final off = Paint()..color = color.withValues(alpha: 0.22);
    for (var i = 0; i < n; i++) {
      final x = i * (w + gap);
      if (i == lit && lit < n) {
        canvas.drawRRect(
            RRect.fromRectAndRadius(Rect.fromLTWH(x - 2, 0, w + 6, size.height), const Radius.circular(2)),
            Paint()..color = color);
        continue;
      }
      canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(x, 0, w, size.height), const Radius.circular(1)),
          i < lit ? on : off);
    }
  }

  @override
  bool shouldRepaint(_TickPainter old) => old.value != value || old.color != color;
}

// --------------------------------------------------------- dot numbers

const _glyphs = <String, List<String>>{
  '0': ['01110', '10001', '10011', '10101', '11001', '10001', '01110'],
  '1': ['00100', '01100', '00100', '00100', '00100', '00100', '01110'],
  '2': ['01110', '10001', '00001', '00010', '00100', '01000', '11111'],
  '3': ['11110', '00001', '00001', '01110', '00001', '00001', '11110'],
  '4': ['10010', '10010', '10010', '11111', '00010', '00010', '00010'],
  '5': ['11111', '10000', '11110', '00001', '00001', '10001', '01110'],
  '6': ['00110', '01000', '10000', '11110', '10001', '10001', '01110'],
  '7': ['11111', '00001', '00010', '00100', '01000', '01000', '01000'],
  '8': ['01110', '10001', '10001', '01110', '10001', '10001', '01110'],
  '9': ['01110', '10001', '10001', '01111', '00001', '00010', '01100'],
  '.': ['0', '0', '0', '0', '0', '0', '1'],
  ':': ['0', '0', '1', '0', '1', '0', '0'],
  '%': ['11001', '11010', '00010', '00100', '01000', '01011', '10011'],
  '/': ['00001', '00010', '00010', '00100', '01000', '01000', '10000'],
  '-': ['000', '000', '000', '111', '000', '000', '000'],
  ' ': ['00', '00', '00', '00', '00', '00', '00'],
};

/// Numbers drawn as a grid of dots, like an LED board.
class DotNumber extends StatelessWidget {
  final String text;
  final double dot; // dot diameter
  final Color color;
  const DotNumber(this.text, {super.key, this.dot = 7, this.color = Colors.white});

  double get _pitch => dot * 1.55;

  double _width() {
    var cols = 0;
    var first = true;
    for (final ch in text.split('')) {
      final g = _glyphs[ch];
      if (g == null) continue;
      if (!first) cols += 1;
      cols += g.first.length;
      first = false;
    }
    return cols * _pitch;
  }

  @override
  Widget build(BuildContext context) => Semantics(
        label: text,
        excludeSemantics: true,
        child: CustomPaint(
          size: Size(_width(), 7 * _pitch),
          painter: _DotPainter(text, dot, _pitch, color),
        ),
      );
}

class _DotPainter extends CustomPainter {
  final String text;
  final double dot, pitch;
  final Color color;
  _DotPainter(this.text, this.dot, this.pitch, this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final on = Paint()..color = color;
    var x = 0.0;
    var first = true;
    for (final ch in text.split('')) {
      final g = _glyphs[ch];
      if (g == null) continue;
      if (!first) x += pitch;
      first = false;
      for (var r = 0; r < 7; r++) {
        for (var col = 0; col < g[r].length; col++) {
          if (g[r][col] == '1') {
            canvas.drawCircle(Offset(x + col * pitch + pitch / 2, r * pitch + pitch / 2), dot / 2, on);
          }
        }
      }
      x += g.first.length * pitch;
    }
  }

  @override
  bool shouldRepaint(_DotPainter old) => old.text != text || old.dot != dot || old.color != color;
}

// --------------------------------------------------------- subject art

enum Motif { sigma, circuit, chip, tree, graph, automaton, code, gear, database, network, bell, neural, puzzle, book, hourglass }

/// The card colour and picture for a subject, from its title.
(Glow, Motif) subjectLook(String title) {
  final t = title.toLowerCase();
  if (t.contains('machine learning') || t.contains('artificial')) return (Glow.violet, Motif.neural);
  if (t.contains('probab') || t.contains('statist')) return (Glow.magenta, Motif.bell);
  if (t.contains('digital')) return (Glow.teal, Motif.circuit);
  if (t.contains('organi') || t.contains('architecture')) return (Glow.blue, Motif.chip);
  if (t.contains('algorithm') && !t.contains('data struct')) return (Glow.violet, Motif.graph);
  if (t.contains('programming') || t.contains('data struct')) return (Glow.ember, Motif.tree);
  if (t.contains('theory of comp') || t.contains('automat')) return (Glow.indigo, Motif.automaton);
  if (t.contains('compiler')) return (Glow.rose, Motif.code);
  if (t.contains('operating')) return (Glow.sky, Motif.gear);
  if (t.contains('database') || t.contains('warehous')) return (Glow.emerald, Motif.database);
  if (t.contains('network')) return (Glow.blue, Motif.network);
  if (t.contains('calculus') || t.contains('linear algebra') || t.contains('math') || t.contains('discrete')) {
    return (Glow.amber, Motif.sigma);
  }
  if (t.contains('aptitude') || t.contains('verbal') || t.contains('quant') || t.contains('spatial') || t.contains('analytical')) {
    return (Glow.gold, Motif.puzzle);
  }
  return (Glow.slate, Motif.book);
}

/// Simple line art for a subject, drawn in translucent white.
class SubjectArt extends StatelessWidget {
  final Motif motif;
  final Color color;
  /// Where the rings are centred, as fractions of the box.
  final Offset centre;
  const SubjectArt(this.motif, {super.key, this.color = Colors.white, this.centre = const Offset(0.62, 0.5)});

  @override
  Widget build(BuildContext context) =>
      ExcludeSemantics(child: CustomPaint(painter: _ArtPainter(motif, color, centre), size: Size.infinite));
}

class _ArtPainter extends CustomPainter {
  final Motif motif;
  final Color color;
  final Offset centre;
  _ArtPainter(this.motif, this.color, this.centre);

  @override
  void paint(Canvas canvas, Size size) {
    final s = math.min(size.width, size.height);
    final c = Offset(size.width * centre.dx, size.height * centre.dy);
    final faint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = color.withValues(alpha: 0.13);
    // Rings behind every picture, like the reference cards.
    for (final r in [0.32, 0.5, 0.7]) {
      canvas.drawCircle(c, s * r, faint);
    }
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(1.6, s * 0.022)
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = color.withValues(alpha: 0.85);
    final fill = Paint()..color = color.withValues(alpha: 0.9);
    final soft = Paint()..color = color.withValues(alpha: 0.22);
    final u = s * 0.11; // unit

    switch (motif) {
      case Motif.tree:
        final nodes = [
          c + Offset(0, -2.2 * u),
          c + Offset(-1.8 * u, -0.4 * u),
          c + Offset(1.8 * u, -0.4 * u),
          c + Offset(-2.7 * u, 1.6 * u),
          c + Offset(-0.9 * u, 1.6 * u),
          c + Offset(2.7 * u, 1.6 * u),
        ];
        for (final e in [(0, 1), (0, 2), (1, 3), (1, 4), (2, 5)]) {
          canvas.drawLine(nodes[e.$1], nodes[e.$2], line);
        }
        for (var i = 0; i < nodes.length; i++) {
          canvas.drawCircle(nodes[i], u * 0.55, i == 0 ? fill : soft);
          canvas.drawCircle(nodes[i], u * 0.55, line);
        }
      case Motif.graph:
        final pts = [
          for (var i = 0; i < 6; i++)
            c + Offset(math.cos(i * math.pi / 3 + 0.3) * 2.3 * u, math.sin(i * math.pi / 3 + 0.3) * 2.3 * u)
        ];
        for (final e in [(0, 1), (1, 2), (2, 3), (3, 4), (4, 5), (5, 0), (0, 3), (1, 4)]) {
          canvas.drawLine(pts[e.$1], pts[e.$2], line);
        }
        for (var i = 0; i < pts.length; i++) {
          canvas.drawCircle(pts[i], u * 0.45, i.isEven ? fill : soft);
        }
      case Motif.circuit:
        // An AND gate with wires.
        final r = Rect.fromCenter(center: c, width: 3 * u, height: 3 * u);
        final p = Path()
          ..moveTo(r.left, r.top)
          ..lineTo(r.center.dx, r.top)
          ..arcToPoint(Offset(r.center.dx, r.bottom), radius: Radius.circular(1.5 * u))
          ..lineTo(r.left, r.bottom)
          ..close();
        canvas.drawPath(p, soft);
        canvas.drawPath(p, line);
        canvas.drawLine(Offset(r.left - 1.6 * u, r.top + 0.8 * u), Offset(r.left, r.top + 0.8 * u), line);
        canvas.drawLine(Offset(r.left - 1.6 * u, r.bottom - 0.8 * u), Offset(r.left, r.bottom - 0.8 * u), line);
        canvas.drawLine(Offset(r.right, c.dy), Offset(r.right + 1.6 * u, c.dy), line);
        canvas.drawCircle(Offset(r.right + 1.6 * u, c.dy), u * 0.3, fill);
        canvas.drawCircle(Offset(r.left - 1.6 * u, r.top + 0.8 * u), u * 0.3, fill);
        canvas.drawCircle(Offset(r.left - 1.6 * u, r.bottom - 0.8 * u), u * 0.3, fill);
      case Motif.chip:
        final r = RRect.fromRectAndRadius(Rect.fromCenter(center: c, width: 3.2 * u, height: 3.2 * u), Radius.circular(u * 0.5));
        canvas.drawRRect(r, soft);
        canvas.drawRRect(r, line);
        canvas.drawRRect(
            RRect.fromRectAndRadius(Rect.fromCenter(center: c, width: 1.4 * u, height: 1.4 * u), Radius.circular(u * 0.2)), fill);
        for (var i = -1; i <= 1; i++) {
          final d = i * 0.9 * u;
          canvas.drawLine(c + Offset(d, -1.6 * u), c + Offset(d, -2.4 * u), line);
          canvas.drawLine(c + Offset(d, 1.6 * u), c + Offset(d, 2.4 * u), line);
          canvas.drawLine(c + Offset(-1.6 * u, d), c + Offset(-2.4 * u, d), line);
          canvas.drawLine(c + Offset(1.6 * u, d), c + Offset(2.4 * u, d), line);
        }
      case Motif.automaton:
        final a = c + Offset(-1.9 * u, 0.6 * u), b = c + Offset(1.9 * u, 0.6 * u);
        canvas.drawCircle(a, u * 0.9, soft);
        canvas.drawCircle(a, u * 0.9, line);
        canvas.drawCircle(b, u * 0.9, line);
        canvas.drawCircle(b, u * 0.65, line);
        final arc = Path()
          ..moveTo(a.dx + 0.5 * u, a.dy - 0.8 * u)
          ..quadraticBezierTo(c.dx, c.dy - 2.4 * u, b.dx - 0.5 * u, b.dy - 0.8 * u);
        canvas.drawPath(arc, line);
        canvas.drawLine(b + Offset(-0.5 * u, -0.8 * u), b + Offset(-1.1 * u, -1.0 * u), line);
        canvas.drawLine(b + Offset(-0.5 * u, -0.8 * u), b + Offset(-0.8 * u, -1.4 * u), line);
        canvas.drawLine(a + Offset(-2 * u, 0), a + Offset(-0.9 * u, 0), line);
        // Self loop on the start state.
        canvas.drawArc(Rect.fromCircle(center: a + Offset(0, 1.3 * u), radius: u * 0.6), -0.6, 4.3, false, line);
      case Motif.code:
        final h = 1.6 * u;
        canvas.drawPath(
            Path()
              ..moveTo(c.dx - 1.3 * u, c.dy - h)
              ..lineTo(c.dx - 2.6 * u, c.dy)
              ..lineTo(c.dx - 1.3 * u, c.dy + h),
            line);
        canvas.drawPath(
            Path()
              ..moveTo(c.dx + 1.3 * u, c.dy - h)
              ..lineTo(c.dx + 2.6 * u, c.dy)
              ..lineTo(c.dx + 1.3 * u, c.dy + h),
            line);
        canvas.drawLine(c + Offset(0.5 * u, -1.9 * u), c + Offset(-0.5 * u, 1.9 * u), line);
      case Motif.gear:
        const teeth = 8;
        final p = Path();
        for (var i = 0; i < teeth * 2; i++) {
          final ang = i * math.pi / teeth;
          final rr = (i.isEven ? 2.2 : 1.7) * u;
          final pt = c + Offset(math.cos(ang) * rr, math.sin(ang) * rr);
          i == 0 ? p.moveTo(pt.dx, pt.dy) : p.lineTo(pt.dx, pt.dy);
        }
        p.close();
        canvas.drawPath(p, soft);
        canvas.drawPath(p, line);
        canvas.drawCircle(c, 0.7 * u, fill);
      case Motif.database:
        final w = 3.2 * u, eh = 0.9 * u;
        for (var i = 0; i < 3; i++) {
          final y = c.dy - 1.6 * u + i * 1.3 * u;
          final top = Rect.fromCenter(center: Offset(c.dx, y), width: w, height: eh);
          canvas.drawOval(top, i == 0 ? soft : Paint()..color = Colors.transparent);
          canvas.drawOval(top, line);
        }
        canvas.drawLine(Offset(c.dx - w / 2, c.dy - 1.6 * u), Offset(c.dx - w / 2, c.dy + 1.0 * u), line);
        canvas.drawLine(Offset(c.dx + w / 2, c.dy - 1.6 * u), Offset(c.dx + w / 2, c.dy + 1.0 * u), line);
        canvas.drawArc(Rect.fromCenter(center: Offset(c.dx, c.dy + 1.0 * u), width: w, height: eh), 0, math.pi, false, line);
      case Motif.network:
        canvas.drawCircle(c, 2.2 * u, soft);
        canvas.drawCircle(c, 2.2 * u, line);
        canvas.drawOval(Rect.fromCenter(center: c, width: 1.8 * u, height: 4.4 * u), line);
        canvas.drawLine(c + Offset(-2.2 * u, 0), c + Offset(2.2 * u, 0), line);
        canvas.drawLine(c + Offset(-1.9 * u, -1.1 * u), c + Offset(1.9 * u, -1.1 * u), line);
        canvas.drawLine(c + Offset(-1.9 * u, 1.1 * u), c + Offset(1.9 * u, 1.1 * u), line);
      case Motif.bell:
        final p = Path()..moveTo(c.dx - 3 * u, c.dy + 1.5 * u);
        for (var i = 0; i <= 40; i++) {
          final x = -3 + i * 0.15;
          final y = math.exp(-x * x / 1.2) * 3.0;
          p.lineTo(c.dx + x * u, c.dy + 1.5 * u - y * u);
        }
        canvas.drawPath(Path.from(p)..lineTo(c.dx + 3 * u, c.dy + 1.5 * u)..close(), soft);
        canvas.drawPath(p, line);
        canvas.drawLine(c + Offset(-3.2 * u, 1.5 * u), c + Offset(3.2 * u, 1.5 * u), line);
        canvas.drawLine(c + Offset(0, -1.5 * u), c + Offset(0, 1.5 * u), faint..color = color.withValues(alpha: 0.5));
      case Motif.neural:
        final layers = [3, 4, 2];
        final pts = <List<Offset>>[];
        for (var l = 0; l < layers.length; l++) {
          final x = c.dx + (l - 1) * 2.1 * u;
          pts.add([for (var i = 0; i < layers[l]; i++) Offset(x, c.dy + (i - (layers[l] - 1) / 2) * 1.2 * u)]);
        }
        final thin = Paint()
          ..strokeWidth = 1
          ..color = color.withValues(alpha: 0.4);
        for (var l = 0; l < pts.length - 1; l++) {
          for (final a in pts[l]) {
            for (final b in pts[l + 1]) {
              canvas.drawLine(a, b, thin);
            }
          }
        }
        for (final layer in pts) {
          for (final p in layer) {
            canvas.drawCircle(p, u * 0.38, fill);
          }
        }
      case Motif.sigma:
        canvas.drawPath(
            Path()
              ..moveTo(c.dx + 1.5 * u, c.dy - 2 * u)
              ..lineTo(c.dx - 1.5 * u, c.dy - 2 * u)
              ..lineTo(c.dx + 0.3 * u, c.dy)
              ..lineTo(c.dx - 1.5 * u, c.dy + 2 * u)
              ..lineTo(c.dx + 1.5 * u, c.dy + 2 * u),
            line);
        canvas.drawCircle(c + Offset(2.4 * u, -1.6 * u), u * 0.35, fill);
        canvas.drawCircle(c + Offset(-2.5 * u, 1.4 * u), u * 0.3, soft);
      case Motif.puzzle:
        for (var i = 0; i < 4; i++) {
          final h = (1.0 + i * 0.8) * u;
          final r = RRect.fromRectAndRadius(
              Rect.fromLTWH(c.dx - 2.4 * u + i * 1.3 * u, c.dy + 1.8 * u - h, 0.9 * u, h), Radius.circular(u * 0.2));
          canvas.drawRRect(r, i == 3 ? fill : soft);
          canvas.drawRRect(r, line);
        }
      case Motif.book:
        final p = Path()
          ..moveTo(c.dx, c.dy - 1.4 * u)
          ..quadraticBezierTo(c.dx - 1.4 * u, c.dy - 2 * u, c.dx - 2.6 * u, c.dy - 1.6 * u)
          ..lineTo(c.dx - 2.6 * u, c.dy + 1.8 * u)
          ..quadraticBezierTo(c.dx - 1.4 * u, c.dy + 1.4 * u, c.dx, c.dy + 2 * u)
          ..quadraticBezierTo(c.dx + 1.4 * u, c.dy + 1.4 * u, c.dx + 2.6 * u, c.dy + 1.8 * u)
          ..lineTo(c.dx + 2.6 * u, c.dy - 1.6 * u)
          ..quadraticBezierTo(c.dx + 1.4 * u, c.dy - 2 * u, c.dx, c.dy - 1.4 * u)
          ..close();
        canvas.drawPath(p, soft);
        canvas.drawPath(p, line);
        canvas.drawLine(c + Offset(0, -1.4 * u), c + Offset(0, 2 * u), line);
      case Motif.hourglass:
        canvas.drawLine(c + Offset(-1.8 * u, -2.2 * u), c + Offset(1.8 * u, -2.2 * u), line);
        canvas.drawLine(c + Offset(-1.8 * u, 2.2 * u), c + Offset(1.8 * u, 2.2 * u), line);
        final glass = Path()
          ..moveTo(c.dx - 1.4 * u, c.dy - 2.2 * u)
          ..quadraticBezierTo(c.dx - 1.4 * u, c.dy - 0.6 * u, c.dx, c.dy)
          ..quadraticBezierTo(c.dx - 1.4 * u, c.dy + 0.6 * u, c.dx - 1.4 * u, c.dy + 2.2 * u)
          ..lineTo(c.dx + 1.4 * u, c.dy + 2.2 * u)
          ..quadraticBezierTo(c.dx + 1.4 * u, c.dy + 0.6 * u, c.dx, c.dy)
          ..quadraticBezierTo(c.dx + 1.4 * u, c.dy - 0.6 * u, c.dx + 1.4 * u, c.dy - 2.2 * u)
          ..close();
        canvas.drawPath(glass, soft);
        canvas.drawPath(glass, line);
        final sand = Path()
          ..moveTo(c.dx - 1.0 * u, c.dy + 2.0 * u)
          ..quadraticBezierTo(c.dx, c.dy + 0.9 * u, c.dx + 1.0 * u, c.dy + 2.0 * u)
          ..close();
        canvas.drawPath(sand, fill);
    }
  }

  @override
  bool shouldRepaint(_ArtPainter old) => old.motif != motif || old.color != color || old.centre != centre;
}
