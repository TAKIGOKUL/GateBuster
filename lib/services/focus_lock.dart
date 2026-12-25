import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'native_bridge.dart';
import 'web_bridge.dart';

/// Focus lock for reading sessions and timed sessions.
///
/// API: `FocusLock.instance.start(Duration d)`, `stop()`, `isActive`,
/// `remaining` (a `ValueListenable<Duration>`, zero when inactive).
///
/// * Android: pins the app with Activity.startLockTask() (screen pinning;
///   the system's own escape gesture stays) and unpins when the time is up.
/// * Web: asks for fullscreen (call [start] from a tap), shows a countdown
///   and, when the tab was hidden, a gentle "come back" notice on return.
/// * Elsewhere: just the countdown.
class FocusLock extends ChangeNotifier {
  FocusLock._();
  static final FocusLock instance = FocusLock._();

  static const _kEnabled = 'gate.focus.readingLock.v1';
  static const _kMinutes = 'gate.focus.readingMinutes.v1';
  static const _kEndsAt = 'gate.focus.endsAt.v1';

  /// Choices offered in Settings for the reading-session lock.
  static const minuteChoices = [15, 20, 30, 45, 60, 90];

  SharedPreferences? _prefs;
  final ValueNotifier<Duration> _remaining = ValueNotifier(Duration.zero);
  final ValueNotifier<bool> _away = ValueNotifier(false);
  DateTime? _endsAt;
  Timer? _ticker;
  bool _pinned = false;
  bool _wasHidden = false;
  void Function()? _unlistenVisibility;

  bool _readingLockEnabled = true;
  int _readingMinutes = 30;

  /// For tests: a clock that can be replaced.
  @visibleForTesting
  DateTime Function() now = DateTime.now;

  bool get isActive => _endsAt != null;
  ValueListenable<Duration> get remaining => _remaining;

  /// True while the web "come back" notice should be shown.
  ValueListenable<bool> get awayNotice => _away;

  /// Whether Android reported the app as pinned when the lock started.
  bool get pinned => _pinned;

  DateTime? get endsAt => _endsAt;

  bool get readingLockEnabled => _readingLockEnabled;
  int get readingMinutes => _readingMinutes;

  /// Loads settings and resumes (or cleans up) a lock that outlived the app.
  Future<void> init([SharedPreferences? prefs]) async {
    try {
      _prefs = prefs ?? await SharedPreferences.getInstance();
    } catch (_) {
      return;
    }
    final p = _prefs!;
    _readingLockEnabled = p.getBool(_kEnabled) ?? true;
    final m = p.getInt(_kMinutes) ?? 30;
    _readingMinutes = m.clamp(5, 180);
    final ends = DateTime.tryParse(p.getString(_kEndsAt) ?? '');
    if (ends != null && ends.isAfter(now())) {
      _endsAt = ends;
      _pinned = await NativeBridge.isInLockTask();
      _startTicker();
    } else {
      await p.remove(_kEndsAt);
      // The app may have died while pinned; release the pin.
      if (await NativeBridge.isInLockTask()) await NativeBridge.stopLockTask();
    }
    notifyListeners();
  }

  void setReadingLockEnabled(bool v) {
    _readingLockEnabled = v;
    _prefs?.setBool(_kEnabled, v);
    notifyListeners();
  }

  void setReadingMinutes(int m) {
    _readingMinutes = m.clamp(5, 180);
    _prefs?.setInt(_kMinutes, _readingMinutes);
    notifyListeners();
  }

  /// Starts the reading-session lock if it is switched on and no lock runs.
  Future<void> startReading() async {
    if (!_readingLockEnabled || isActive) return;
    await start(Duration(minutes: _readingMinutes));
  }

  /// Starts (or extends) the focus lock for [d]. If a lock is already running
  /// and ends later, it keeps its end time.
  Future<void> start(Duration d) async {
    if (d <= Duration.zero) return;
    final target = now().add(d);
    final wasActive = isActive;
    if (!wasActive || target.isAfter(_endsAt!)) _endsAt = target;
    _prefs?.setString(_kEndsAt, _endsAt!.toIso8601String());
    _away.value = false;
    _wasHidden = false;

    _startTicker();
    notifyListeners();

    if (kIsWeb) {
      // Must run inside the tap that started the session.
      webRequestFullscreen();
      _unlistenVisibility ??= webOnVisibilityChange(_onVisibility);
    } else if (NativeBridge.isAndroid && !wasActive) {
      await NativeBridge.startLockTask();
      // The pin dialog may still be open; check again a moment later.
      Timer(const Duration(seconds: 3), () async {
        if (isActive) {
          _pinned = await NativeBridge.isInLockTask();
          notifyListeners();
        }
      });
    }
  }

  /// Ends the focus lock now.
  Future<void> stop() async {
    final was = isActive;
    _endsAt = null;
    _ticker?.cancel();
    _ticker = null;
    _remaining.value = Duration.zero;
    _away.value = false;
    _wasHidden = false;
    _prefs?.remove(_kEndsAt);
    _unlistenVisibility?.call();
    _unlistenVisibility = null;
    if (kIsWeb) {
      webExitFullscreen();
    } else if (NativeBridge.isAndroid && (was || _pinned)) {
      await NativeBridge.stopLockTask();
    }
    _pinned = false;
    notifyListeners();
  }

  /// Re-checks the pin state, e.g. when the app returns to the foreground.
  Future<void> refresh() async {
    if (!isActive) return;
    _tick();
    if (NativeBridge.isAndroid) {
      final p = await NativeBridge.isInLockTask();
      if (p != _pinned) {
        _pinned = p;
        notifyListeners();
      }
    }
  }

  /// Web: the user tapped "Continue" on the come-back notice.
  void resumeAfterAway() {
    _away.value = false;
    if (kIsWeb && isActive) webRequestFullscreen();
  }

  void _onVisibility(bool visible) {
    if (!isActive) return;
    if (!visible) {
      _wasHidden = true;
    } else if (_wasHidden) {
      _wasHidden = false;
      _tick();
      if (isActive) _away.value = true;
    }
  }

  void _startTicker() {
    _ticker?.cancel();
    _tick();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
  }

  void _tick() {
    final end = _endsAt;
    if (end == null) return;
    final left = end.difference(now());
    if (left <= Duration.zero) {
      stop();
      return;
    }
    // Whole seconds, rounded up, so the pill never shows 0:00 while active.
    final secs = (left.inMilliseconds / 1000).ceil();
    _remaining.value = Duration(seconds: secs);
  }

  /// "24:05" or "1:02:10".
  static String format(Duration d) {
    final h = d.inHours;
    final m = d.inMinutes.remainder(60).toString().padLeft(h > 0 ? 2 : 1, '0');
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return h > 0 ? '$h:$m:$s' : '$m:$s';
  }
}
