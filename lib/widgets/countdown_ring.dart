import 'dart:math' as math;

import '../theme.dart';
import '../ui.dart';
import '../utils/session_plan.dart';

/// Soft amber used for "over time" (readable on both themes).
Color overTimeColor(BuildContext context) =>
    AppColors.of(context).amber;

/// Circular per-question countdown: runs down from the GATE allowance, then
/// turns amber and counts up.
class CountdownRing extends StatelessWidget {
  final QuestionClock clock;
  final double size;
  const CountdownRing({super.key, required this.clock, this.size = 72});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final c = AppColors.of(context);
    final over = clock.overTime;
    final color = over ? overTimeColor(context) : (clock.frozen ? c.sage : c.warm);
    final secs = clock.displaySeconds;
    final label = '${over ? '+' : ''}${formatClock(Duration(seconds: secs))}';
    return Semantics(
      label: over ? 'Over time by ${formatClock(Duration(seconds: secs))}' : '${formatClock(Duration(seconds: secs))} left for this question',
      child: SizedBox(
        width: size,
        height: size,
        child: TweenAnimationBuilder<double>(
          tween: Tween(end: clock.ringValue),
          duration: const Duration(milliseconds: 900),
          builder: (context, v, _) => CustomPaint(
            painter: _Ring(
              value: v,
              track: over ? overTimeColor(context).withValues(alpha: 0.22) : c.sunken,
              color: color,
            ),
            child: Center(
              child: Text(
                label,
                style: TextStyle(fontSize: size * 0.21, fontWeight: FontWeight.w600, color: scheme.onSurface, fontFeatures: const [FontFeature.tabularFigures()]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Ring extends CustomPainter {
  final double value;
  final Color track;
  final Color color;
  _Ring({required this.value, required this.track, required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = (size.width * 0.05).clamp(3.0, 4.0);
    final r = (Offset.zero & size).deflate(stroke / 2);
    canvas.drawArc(r, 0, math.pi * 2, false, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..color = track);
    if (value <= 0) return;
    canvas.drawArc(r, -math.pi / 2, math.pi * 2 * value.clamp(0.0, 1.0), false, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round
      ..color = color);
  }

  @override
  bool shouldRepaint(covariant _Ring old) => old.value != value || old.color != color || old.track != track;
}
