import 'dart:math' as math;

import '../theme.dart';
import '../ui.dart';

/// Small progress ring showing time until the PYQ panel opens.
class TimerRing extends StatelessWidget {
  final double progress; // 0..1
  final double size;
  final Widget? child;
  const TimerRing({super.key, required this.progress, this.size = 34, this.child});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _RingPainter(
          progress.clamp(0, 1).toDouble(),
          track: scheme.surfaceContainer,
          color: progress >= 1 ? AppColors.of(context).sage : scheme.primary,
        ),
        child: Center(child: child),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  final double progress;
  final Color track;
  final Color color;
  _RingPainter(this.progress, {required this.track, required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = size.width * 0.11;
    final rect = Offset.zero & size;
    final r = rect.deflate(stroke / 2);
    canvas.drawArc(r, 0, math.pi * 2, false, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..color = track);
    canvas.drawArc(r, -math.pi / 2, math.pi * 2 * progress, false, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round
      ..color = color);
  }

  @override
  bool shouldRepaint(covariant _RingPainter old) =>
      old.progress != progress || old.color != color || old.track != track;
}
