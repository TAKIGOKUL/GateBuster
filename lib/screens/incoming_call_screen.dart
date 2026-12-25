import 'dart:math' as math;

import '../services/native_bridge.dart';
import '../services/reminder_service.dart';
import '../state/app_state.dart';
import '../theme.dart';
import '../ui.dart';
import 'reader_screen.dart';

/// Full-screen "incoming call" for a study reminder: avatar ring, topic,
/// a topper tip and Accept / Decline.
class IncomingCallScreen extends StatefulWidget {
  final StudyCall call;
  const IncomingCallScreen({super.key, required this.call});

  static Route<void> route(StudyCall call) => PageRouteBuilder<void>(
        settings: const RouteSettings(name: 'incoming-call'),
        opaque: true,
        transitionDuration: const Duration(milliseconds: 320),
        pageBuilder: (_, _, _) => IncomingCallScreen(call: call),
        transitionsBuilder: (_, a, _, child) => FadeTransition(
          opacity: CurvedAnimation(parent: a, curve: Curves.easeOut),
          child: child,
        ),
      );

  @override
  State<IncomingCallScreen> createState() => _IncomingCallScreenState();
}

class _IncomingCallScreenState extends State<IncomingCallScreen> with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(vsync: this, duration: const Duration(milliseconds: 2400))
    ..repeat();
  bool _answered = false;

  @override
  void dispose() {
    _pulse.dispose();
    NativeBridge.setShowOverLock(false);
    super.dispose();
  }

  void _accept() {
    if (_answered) return;
    _answered = true;
    NativeBridge.dismissKeyguard();
    final app = AppScope.read(context);
    if (app.content.topic(widget.call.topicId) == null) {
      Navigator.of(context).pop();
      return;
    }
    Navigator.of(context).pushReplacement(ReaderScreen.route(widget.call.topicId));
  }

  void _decline() {
    if (_answered) return;
    _answered = true;
    final messenger = ScaffoldMessenger.maybeOf(context);
    final next = ReminderService.instance.nextCall;
    String? msg;
    if (next?.at != null) {
      final t = MaterialLocalizations.of(context).formatTimeOfDay(
        TimeOfDay.fromDateTime(next!.at!),
        alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
      );
      msg = 'Okay. Next study call at $t.';
    }
    Navigator.of(context).pop();
    if (msg != null) messenger?.showSnackBar(SnackBar(content: Text(msg)));
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final c = AppColors.of(context);
    final dark = theme.brightness == Brightness.dark;
    final topic = app.content.topic(widget.call.topicId);
    final subject = app.content.subject(widget.call.subjectId);
    final tip = widget.call.tip;

    return PopScope(
      canPop: true,
      child: Scaffold(
        body: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Color.alphaBlend(scheme.primary.withValues(alpha: dark ? 0.16 : 0.20), theme.scaffoldBackgroundColor),
                theme.scaffoldBackgroundColor,
                Color.alphaBlend(c.cool.withValues(alpha: dark ? 0.14 : 0.18), theme.scaffoldBackgroundColor),
              ],
            ),
          ),
          child: SafeArea(
            child: LayoutBuilder(
              builder: (context, box) {
                final compact = box.maxHeight < 560;
                final avatar = compact ? 64.0 : 88.0;
                return Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 480),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 16),
                      child: Column(
                        children: [
                          SizedBox(height: compact ? 8 : 28),
                          Text('Incoming study call',
                              style: theme.textTheme.titleSmall?.copyWith(color: c.muted, letterSpacing: 0.4)),
                          SizedBox(height: compact ? 12 : 28),
                          _PulseAvatar(animation: _pulse, size: avatar),
                          SizedBox(height: compact ? 12 : 24),
                          Text(
                            subject?.title ?? 'GATE',
                            textAlign: TextAlign.center,
                            style: theme.textTheme.headlineSmall,
                          ),
                          const SizedBox(height: 6),
                          Text(
                            topic?.title ?? 'A topic is waiting',
                            textAlign: TextAlign.center,
                            style: theme.textTheme.titleMedium?.copyWith(color: c.muted),
                          ),
                          const Spacer(),
                          if (tip != null && tip.isNotEmpty)
                            Flexible(
                              flex: 6,
                              child: SingleChildScrollView(
                                child: Container(
                                  padding: const EdgeInsets.all(16),
                                  decoration: BoxDecoration(
                                    color: scheme.surface.withValues(alpha: dark ? 0.7 : 0.8),
                                    borderRadius: BorderRadius.circular(20),
                                    border: Border.all(color: scheme.outline.withValues(alpha: 0.6)),
                                  ),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Row(children: [
                                        Icon(Icons.lightbulb_outline_rounded, size: 18, color: c.muted),
                                        const SizedBox(width: 6),
                                        Text('Topper tip', style: theme.textTheme.labelLarge?.copyWith(color: c.muted)),
                                      ]),
                                      const SizedBox(height: 8),
                                      Text(tip, style: serif(20, italic: true, height: 1.3, color: scheme.onSurface)),
                                      if (widget.call.credit != null) ...[
                                        const SizedBox(height: 6),
                                        Text('— ${widget.call.credit}',
                                            style: theme.textTheme.bodySmall?.copyWith(color: c.muted)),
                                      ],
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          SizedBox(height: compact ? 16 : 32),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                            children: [
                              _CallButton(
                                label: 'Decline',
                                icon: Icons.call_end_rounded,
                                color: AppColors.of(context).wrong,
                                onTap: _decline,
                              ),
                              _CallButton(
                                label: 'Accept',
                                icon: Icons.call_rounded,
                                color: AppColors.of(context).correct,
                                onTap: _accept,
                                autofocus: true,
                              ),
                            ],
                          ),
                          SizedBox(height: compact ? 8 : 24),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _PulseAvatar extends StatelessWidget {
  final Animation<double> animation;
  final double size;
  const _PulseAvatar({required this.animation, required this.size});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final reduce = MediaQuery.disableAnimationsOf(context);
    return SizedBox(
      width: size * 2.1,
      height: size * 2.1,
      child: AnimatedBuilder(
        animation: animation,
        builder: (context, child) => CustomPaint(
          painter: _RingPainter(reduce ? 0.35 : animation.value, scheme.primary),
          child: child,
        ),
        child: Center(
          child: Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: scheme.primaryContainer,
              border: Border.all(color: scheme.primary.withValues(alpha: 0.6), width: 2),
            ),
            child: Icon(Icons.spa_outlined, size: size * 0.46, color: scheme.onPrimaryContainer),
          ),
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  final double t;
  final Color color;
  _RingPainter(this.t, this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final maxR = size.shortestSide / 2;
    final minR = maxR / 2.1;
    for (var i = 0; i < 3; i++) {
      final p = (t + i / 3) % 1.0;
      final r = minR + (maxR - minR) * p;
      final paint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = color.withValues(alpha: 0.45 * (1 - p));
      canvas.drawCircle(center, r, paint);
    }
    // Soft glow behind the avatar.
    final glow = Paint()..color = color.withValues(alpha: 0.10 + 0.05 * math.sin(t * math.pi * 2).abs());
    canvas.drawCircle(center, minR * 1.08, glow);
  }

  @override
  bool shouldRepaint(_RingPainter old) => old.t != t || old.color != color;
}

class _CallButton extends StatelessWidget {
  final String label;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;
  final bool autofocus;
  const _CallButton({required this.label, required this.icon, required this.color, required this.onTap, this.autofocus = false});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      button: true,
      label: label,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Material(
            color: color,
            shape: const CircleBorder(),
            elevation: 0,
            child: InkWell(
              customBorder: const CircleBorder(),
              autofocus: autofocus,
              onTap: onTap,
              child: SizedBox(
                width: 72,
                height: 72,
                child: Icon(icon, size: 32, color: Theme.of(context).brightness == Brightness.dark ? const Color(0xFF1F1A15) : Colors.white),
              ),
            ),
          ),
          const SizedBox(height: 8),
          ExcludeSemantics(
            child: GestureDetector(
              onTap: onTap,
              behavior: HitTestBehavior.opaque,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                child: Text(label, style: theme.textTheme.labelLarge),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
