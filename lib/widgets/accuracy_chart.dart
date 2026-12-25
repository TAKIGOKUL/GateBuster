import '../theme.dart';
import '../ui.dart';
import '../utils/stats.dart';

const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
String shortDate(DateTime d) => '${d.day} ${_months[d.month - 1]}';

/// Daily accuracy (dots + line) and a 7-attempt rolling average.
class AccuracyChart extends StatelessWidget {
  final List<DailyPoint> daily;
  final List<RollingPoint> rolling;
  final DateTime start;
  final DateTime end;
  final double height;
  const AccuracyChart({
    super.key,
    required this.daily,
    required this.rolling,
    required this.start,
    required this.end,
    this.height = 220,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final c = AppColors.of(context);
    final line = AppColors.of(context).chartLine;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          height: height,
          width: double.infinity,
          child: CustomPaint(
            painter: _ChartPainter(
              daily: daily,
              rolling: rolling,
              start: start,
              end: end,
              dailyColor: line,
              rollingColor: c.warm,
              grid: scheme.outline,
              label: c.muted,
              surface: scheme.surface,
              fontFamily: Theme.of(context).textTheme.bodyMedium?.fontFamily,
            ),
          ),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 18,
          runSpacing: 6,
          children: [
            _Legend(color: line, text: 'Daily accuracy', dot: true),
            _Legend(color: c.warm, text: '7-attempt rolling average'),
          ],
        ),
      ],
    );
  }
}

class _Legend extends StatelessWidget {
  final Color color;
  final String text;
  final bool dot;
  const _Legend({required this.color, required this.text, this.dot = false});

  @override
  Widget build(BuildContext context) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: dot ? 10 : 18,
            height: dot ? 10 : 3,
            decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(4)),
          ),
          const SizedBox(width: 6),
          Text(text, style: TextStyle(fontSize: 12.5, color: AppColors.of(context).muted)),
        ],
      );
}

class _ChartPainter extends CustomPainter {
  final List<DailyPoint> daily;
  final List<RollingPoint> rolling;
  final DateTime start, end;
  final Color dailyColor, rollingColor, grid, label, surface;
  final String? fontFamily;

  _ChartPainter({
    required this.daily,
    required this.rolling,
    required this.start,
    required this.end,
    required this.dailyColor,
    required this.rollingColor,
    required this.grid,
    required this.label,
    required this.surface,
    this.fontFamily,
  });

  void _text(Canvas canvas, String s, Offset at, {TextAlign align = TextAlign.left, double fontSize = 11}) {
    final tp = TextPainter(
      text: TextSpan(text: s, style: TextStyle(color: label, fontSize: fontSize, fontFamily: fontFamily)),
      textDirection: TextDirection.ltr,
    )..layout();
    var dx = at.dx;
    if (align == TextAlign.right) dx -= tp.width;
    if (align == TextAlign.center) dx -= tp.width / 2;
    tp.paint(canvas, Offset(dx, at.dy - tp.height / 2));
  }

  @override
  void paint(Canvas canvas, Size size) {
    const left = 38.0, right = 12.0, top = 10.0, bottom = 26.0;
    final w = size.width - left - right;
    final h = size.height - top - bottom;
    if (w <= 0 || h <= 0) return;

    // Time axis: from the start of the first day to the end of the last.
    var t0 = DateTime(start.year, start.month, start.day).millisecondsSinceEpoch.toDouble();
    var t1 = DateTime(end.year, end.month, end.day, 23, 59).millisecondsSinceEpoch.toDouble();
    if (t1 <= t0) t1 = t0 + 86400000;
    double x(DateTime t) => left + (t.millisecondsSinceEpoch - t0) / (t1 - t0) * w;
    double xDay(DateTime d) => x(d.add(const Duration(hours: 12)));
    double y(double pct) => top + (1 - pct / 100) * h;

    final gridPaint = Paint()
      ..color = grid.withValues(alpha: 0.7)
      ..strokeWidth = 1;
    for (final p in [0, 25, 50, 75, 100]) {
      final yy = y(p.toDouble());
      if (p % 50 == 0) {
        canvas.drawLine(Offset(left, yy), Offset(left + w, yy), gridPaint);
      } else {
        _dashed(canvas, Offset(left, yy), Offset(left + w, yy), gridPaint..color = grid.withValues(alpha: 0.45));
        gridPaint.color = grid.withValues(alpha: 0.7);
      }
      _text(canvas, '$p%', Offset(left - 8, yy), align: TextAlign.right);
    }

    // X labels.
    final s = DateTime.fromMillisecondsSinceEpoch(t0.toInt());
    final e = DateTime.fromMillisecondsSinceEpoch(t1.toInt());
    _text(canvas, shortDate(s), Offset(left, size.height - 10));
    _text(canvas, shortDate(e), Offset(left + w, size.height - 10), align: TextAlign.right);
    if (w > 320 && e.difference(s).inDays >= 2) {
      final mid = DateTime.fromMillisecondsSinceEpoch(((t0 + t1) / 2).toInt());
      _text(canvas, shortDate(mid), Offset(left + w / 2, size.height - 10), align: TextAlign.center);
    }

    canvas.save();
    canvas.clipRect(Rect.fromLTWH(left - 6, top - 6, w + 12, h + 12));

    // Rolling average.
    if (rolling.length == 1) {
      canvas.drawCircle(Offset(x(rolling.first.at), y(rolling.first.pct)), 3, Paint()..color = rollingColor);
    }
    if (rolling.length >= 2) {
      final path = Path()..moveTo(x(rolling.first.at), y(rolling.first.pct));
      for (final p in rolling.skip(1)) {
        path.lineTo(x(p.at), y(p.pct));
      }
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6
          ..strokeJoin = StrokeJoin.round
          ..strokeCap = StrokeCap.round
          ..color = rollingColor.withValues(alpha: 0.9),
      );
    }

    // Daily accuracy: soft area, line and dots.
    if (daily.isNotEmpty) {
      if (daily.length >= 2) {
        final line = Path()..moveTo(xDay(daily.first.day), y(daily.first.pct));
        for (final d in daily.skip(1)) {
          line.lineTo(xDay(d.day), y(d.pct));
        }
        final area = Path.from(line)
          ..lineTo(xDay(daily.last.day), y(0))
          ..lineTo(xDay(daily.first.day), y(0))
          ..close();
        canvas.drawPath(
          area,
          Paint()
            ..shader = LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [dailyColor.withValues(alpha: 0.20), dailyColor.withValues(alpha: 0.0)],
            ).createShader(Rect.fromLTWH(left, top, w, h)),
        );
        canvas.drawPath(
          line,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2
            ..strokeJoin = StrokeJoin.round
            ..strokeCap = StrokeCap.round
            ..color = dailyColor,
        );
      }
      for (final d in daily) {
        canvas.drawCircle(Offset(xDay(d.day), y(d.pct)), 2.4, Paint()..color = dailyColor);
      }
      // The latest day gets a soft halo, like a live point.
      final last = Offset(xDay(daily.last.day), y(daily.last.pct));
      canvas.drawCircle(last, 9, Paint()..color = dailyColor.withValues(alpha: 0.22));
      canvas.drawCircle(last, 4.5, Paint()..color = dailyColor);
    }
    canvas.restore();
  }

  void _dashed(Canvas canvas, Offset a, Offset b, Paint p) {
    const dash = 4.0, gap = 4.0;
    var x = a.dx;
    while (x < b.dx) {
      canvas.drawLine(Offset(x, a.dy), Offset((x + dash).clamp(a.dx, b.dx), a.dy), p);
      x += dash + gap;
    }
  }

  @override
  bool shouldRepaint(covariant _ChartPainter old) =>
      old.daily != daily || old.rolling != rolling || old.start != start || old.end != end || old.dailyColor != dailyColor;
}
