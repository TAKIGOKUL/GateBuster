import 'dart:math' as math;
import 'dart:ui' as ui;

import '../services/app_navigator.dart';
import '../services/focus_lock.dart';
import '../services/native_bridge.dart';
import '../theme.dart';
import '../ui.dart';

/// Sits above every route (MaterialApp.builder): a black countdown island
/// around the front camera while the focus lock runs, and on web a gentle "come back" notice after the tab
/// was hidden.
class FocusOverlay extends StatelessWidget {
  final Widget child;
  const FocusOverlay({super.key, required this.child});

  /// Screens that show their own countdown (the timed session) hide the pill
  /// while they are open: increment on open, decrement on close.
  static final pillHiders = ValueNotifier<int>(0);

  @override
  Widget build(BuildContext context) {
    final lock = FocusLock.instance;
    return Stack(
      children: [
        child,
        ListenableBuilder(
          listenable: Listenable.merge([lock, pillHiders]),
          builder: (context, _) {
            if (!lock.isActive || pillHiders.value > 0) return const SizedBox.shrink();
            return Positioned.fromRect(
              rect: focusIslandRect(MediaQuery.of(context), long: lock.remaining.value.inHours > 0),
              child: const _FocusIsland(),
            );
          },
        ),
        ValueListenableBuilder<bool>(
          valueListenable: lock.awayNotice,
          builder: (context, away, _) => away ? const Positioned.fill(child: _ComeBackNotice()) : const SizedBox.shrink(),
        ),
      ],
    );
  }
}

const _islandHeight = 37.0;

/// Clear space in the middle of the island for the camera (about 24 wide). The
/// icon and the time both start at its edges, equally far from the lens.
const _cameraGap = 44.0;

/// Where the island goes: centred on a camera hole at the top of the screen,
/// otherwise centred at the top. [long] makes room for hours.
@visibleForTesting
Rect focusIslandRect(MediaQueryData mq, {bool long = false}) {
  final width = _cameraGap + 2 * (long ? 68.0 : 52.0);
  var center = Offset(mq.size.width / 2, math.max(mq.padding.top / 2, 8 + _islandHeight / 2));
  for (final f in mq.displayFeatures) {
    final b = f.bounds;
    // Only a small hole near the middle of the top edge; the island cannot
    // wrap a wide notch or a corner camera.
    if (f.type == ui.DisplayFeatureType.cutout &&
        b.width <= 60 &&
        b.top < 60 &&
        (b.center.dx - mq.size.width / 2).abs() < 40) {
      // Reported bounds can be lopsided (the Nothing Phone (2a) ends its box at
      // the middle of the lens) or reach the screen edge, so use the screen's
      // midline across and keep the island fully on screen.
      center = Offset(center.dx, math.max(b.center.dy, 4 + _islandHeight / 2));
      break;
    }
  }
  return Rect.fromCenter(center: center, width: width, height: _islandHeight);
}

/// The countdown, styled after the iPhone's Dynamic Island: solid black in
/// every theme, icon on the left of the camera and time on the right.
class _FocusIsland extends StatelessWidget {
  const _FocusIsland();

  static const _accent = Color(0xFFFF9F0A);

  @override
  Widget build(BuildContext context) {
    final lock = FocusLock.instance;
    final still = MediaQuery.disableAnimationsOf(context);
    return TweenAnimationBuilder<double>(
      // Grows out of the camera when a session starts.
      tween: Tween(begin: still ? 1 : 0.25, end: 1),
      duration: const Duration(milliseconds: 420),
      curve: Curves.easeOutBack,
      builder: (context, t, child) => Transform.scale(scaleX: t, scaleY: math.min(1, 0.6 + 0.4 * t), child: child),
      child: Material(
        color: Colors.black,
        clipBehavior: Clip.antiAlias,
        // A faint rim keeps the shape visible on the black theme.
        shape: StadiumBorder(side: BorderSide(color: Colors.white.withValues(alpha: 0.14), width: 0.8)),
        child: InkWell(
          onTap: _showOptions,
          child: ValueListenableBuilder<Duration>(
            valueListenable: lock.remaining,
            builder: (context, left, _) => Semantics(
              button: true,
              label: 'Focus session, ${left.inMinutes} minutes left. Tap for options.',
              excludeSemantics: true,
              child: Row(
                children: [
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerRight,
                      child: Icon(lock.pinned ? Icons.lock_rounded : Icons.timer_rounded, size: 23, color: _accent),
                    ),
                  ),
                  const SizedBox(width: _cameraGap),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.only(right: 12),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          FocusLock.format(left),
                          maxLines: 1,
                          style: Theme.of(context).textTheme.labelLarge?.copyWith(
                            color: _accent,
                            fontSize: 15,
                            fontFeatures: const [ui.FontFeature.tabularFigures()],
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  static Future<void> _showOptions() async {
    final ctx = appNavigatorKey.currentContext;
    if (ctx == null) return;
    final lock = FocusLock.instance;
    final mins = (lock.remaining.value.inSeconds / 60).ceil();
    final end = await showDialog<bool>(
      context: ctx,
      builder: (ctx) => AlertDialog(
        icon: const Icon(Icons.self_improvement_rounded),
        title: const Text('Focus session'),
        content: Text(
          '$mins min left. Stay with it until the timer ends.'
          '${NativeBridge.isAndroid ? (lock.pinned ? '\n\nThe app is pinned. Android\'s own unpin gesture still works if you really need to leave.' : '\n\nAndroid did not pin the app (pinning may be off in system settings), so the timer keeps you honest.') : ''}',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('End now')),
          FilledButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Keep going')),
        ],
      ),
    );
    if (end == true) await lock.stop();
  }
}

class _ComeBackNotice extends StatelessWidget {
  const _ComeBackNotice();

  @override
  Widget build(BuildContext context) {
    final lock = FocusLock.instance;
    final theme = Theme.of(context);
    final c = AppColors.of(context);
    return Material(
      color: Colors.black.withValues(alpha: 0.35),
      child: BackdropFilter(
        filter: ui.ImageFilter.blur(sigmaX: 6, sigmaY: 6),
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(24, 24, 24, 16),
                  child: ValueListenableBuilder<Duration>(
                    valueListenable: lock.remaining,
                    builder: (context, left, _) {
                      final mins = (left.inSeconds / 60).ceil();
                      return Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(Icons.spa_outlined, color: theme.colorScheme.primary, size: 32),
                          const SizedBox(height: 12),
                          Text('Come back, $mins min left', style: theme.textTheme.titleLarge),
                          const SizedBox(height: 8),
                          Text(
                            'You stepped away from your focus session. Take a breath and pick up where you left off.',
                            style: theme.textTheme.bodyMedium?.copyWith(color: c.muted),
                          ),
                          const SizedBox(height: 16),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.end,
                            children: [
                              TextButton(onPressed: lock.stop, child: const Text('End session')),
                              const SizedBox(width: 8),
                              FilledButton(onPressed: lock.resumeAfterAway, child: const Text('Continue')),
                            ],
                          ),
                        ],
                      );
                    },
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
