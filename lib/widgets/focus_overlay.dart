import 'dart:ui' as ui;

import '../services/app_navigator.dart';
import '../services/focus_lock.dart';
import '../services/native_bridge.dart';
import '../theme.dart';
import '../ui.dart';

/// Sits above every route (MaterialApp.builder): a small countdown pill while
/// the focus lock runs, and on web a gentle "come back" notice after the tab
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
            final pad = MediaQuery.paddingOf(context);
            return Positioned(
              top: pad.top + 64,
              right: pad.right + 16,
              child: const _FocusPill(),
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

class _FocusPill extends StatelessWidget {
  const _FocusPill();

  @override
  Widget build(BuildContext context) {
    final lock = FocusLock.instance;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    return Material(
      type: MaterialType.transparency,
      child: ValueListenableBuilder<Duration>(
        valueListenable: lock.remaining,
        builder: (context, left, _) {
          final text = FocusLock.format(left);
          return Semantics(
            button: true,
            label: 'Focus session, ${left.inMinutes} minutes left. Tap for options.',
            excludeSemantics: true,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(Radii.pill),
              child: BackdropFilter(
                filter: ui.ImageFilter.blur(sigmaX: 14, sigmaY: 14),
                child: InkWell(
                  onTap: () => _showOptions(),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: scheme.surface.withValues(alpha: dark ? 0.70 : 0.80),
                      borderRadius: BorderRadius.circular(Radii.pill),
                      border: Border.all(color: AppColors.of(context).hairline),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(lock.pinned ? Icons.lock_outline_rounded : Icons.timer_outlined, size: 15, color: AppColors.of(context).warmText),
                        const SizedBox(width: 6),
                        Text(
                          text,
                          style: theme.textTheme.labelLarge?.copyWith(
                            fontFeatures: const [ui.FontFeature.tabularFigures()],
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          );
        },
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
