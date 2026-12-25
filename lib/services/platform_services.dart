import 'dart:async';

import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../screens/incoming_call_screen.dart';
import '../screens/reader_screen.dart';
import '../state/app_state.dart';
import '../ui.dart';
import '../widgets/focus_overlay.dart';
import 'app_navigator.dart';
import 'focus_lock.dart';
import 'native_bridge.dart';
import 'reminder_service.dart';

/// Wires the platform features (immersive mode, focus lock, study calls)
/// into the app with a few lines in main.dart:
///
/// ```dart
/// await PlatformServices.init(state, prefs);
/// MaterialApp(
///   navigatorKey: PlatformServices.navigatorKey,
///   navigatorObservers: PlatformServices.observers,
///   builder: PlatformServices.builder,
/// ```
class PlatformServices {
  PlatformServices._();

  static GlobalKey<NavigatorState> get navigatorKey => appNavigatorKey;

  static final List<NavigatorObserver> observers = [
    FocusRouteObserver(onReaderOpened: ReminderService.instance.markStudied),
  ];

  static AppLifecycleListener? _lifecycle;
  static bool _callOpen = false;

  /// Wraps every route with the focus countdown pill and web notices.
  static Widget builder(BuildContext context, Widget? child) => FocusOverlay(child: child ?? const SizedBox.shrink());

  static Future<void> init(AppState app, [SharedPreferences? prefs]) async {
    await applyImmersive();
    if (NativeBridge.isAndroid) {
      SystemChrome.setSystemUIChangeCallback((barsVisible) async {
        if (barsVisible) {
          await Future<void>.delayed(const Duration(seconds: 3));
          await applyImmersive();
        }
      });
    }
    _lifecycle ??= AppLifecycleListener(onResume: _onResume);

    await FocusLock.instance.init(prefs);

    final reminders = ReminderService.instance;
    reminders.onShowCall = _showCall;
    reminders.onAccept = _acceptCall;
    // Notification handling needs the navigator: finish after the first frame.
    unawaited(reminders.init(app, prefs).then((_) {
      WidgetsBinding.instance.addPostFrameCallback((_) => reminders.flushPending());
      WidgetsBinding.instance.scheduleFrame();
    }));
  }

  /// Hides the status and navigation bars on Android (immersive sticky).
  static Future<void> applyImmersive() async {
    if (!NativeBridge.isAndroid) return;
    try {
      await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    } catch (_) {}
  }

  static DateTime _lastResumeReschedule = DateTime.now();

  static void _onResume() {
    applyImmersive();
    FocusLock.instance.refresh();
    final now = DateTime.now();
    if (now.difference(_lastResumeReschedule) > const Duration(hours: 3)) {
      _lastResumeReschedule = now;
      ReminderService.instance.reschedule();
    }
  }

  static void _showCall(StudyCall call) {
    final nav = appNavigatorKey.currentState;
    if (nav == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _showCall(call));
      return;
    }
    if (_callOpen) return;
    _callOpen = true;
    nav.push(IncomingCallScreen.route(call)).whenComplete(() => _callOpen = false);
  }

  static void _acceptCall(StudyCall call) {
    final nav = appNavigatorKey.currentState;
    if (nav == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _acceptCall(call));
      return;
    }
    NativeBridge.dismissKeyguard();
    final app = AppScope.read(nav.context);
    if (app.content.topic(call.topicId) == null) return;
    nav.push(ReaderScreen.route(call.topicId));
  }
}
