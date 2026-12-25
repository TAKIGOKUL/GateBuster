import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Thin wrapper around the Android MethodChannel in MainActivity.kt.
///
/// Every call is a no-op (returning a safe default) on web and on platforms
/// other than Android, and never throws.
class NativeBridge {
  NativeBridge._();

  static const _channel = MethodChannel('gate_study/platform');

  static bool get isAndroid => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  static Future<T?> _call<T>(String method, [Object? args]) async {
    if (!isAndroid) return null;
    try {
      return await _channel.invokeMethod<T>(method, args);
    } catch (_) {
      return null;
    }
  }

  /// Pins the app (Activity.startLockTask). Android shows its own "pin app"
  /// confirmation and keeps its own escape gesture.
  static Future<bool> startLockTask() async => await _call<bool>('startLockTask') ?? false;

  /// Unpins the app (Activity.stopLockTask) if it is pinned.
  static Future<bool> stopLockTask() async => await _call<bool>('stopLockTask') ?? false;

  /// Whether the app is currently pinned or in lock task mode.
  static Future<bool> isInLockTask() async => await _call<bool>('isInLockTask') ?? false;

  /// Lets the activity show over the lock screen and turn the screen on
  /// (used only while the incoming study call screen is up).
  static Future<void> setShowOverLock(bool on) => _call<void>('setShowOverLock', {'on': on});

  /// Asks the system to dismiss the keyguard (the user unlocks as usual).
  static Future<void> dismissKeyguard() => _call<void>('dismissKeyguard');

  /// Hands a download to Android's DownloadManager, which carries on in the
  /// background with its own progress notification. Returns its id.
  static Future<int?> downloadStart({required String url, required String file, required String title, String description = ''}) =>
      _call<int>('downloadStart', {'url': url, 'file': file, 'title': title, 'description': description});

  /// {status: running|pending|paused|done|failed|missing, got, total, reason, path}
  static Future<Map<String, Object?>> downloadStatus(int id) async {
    final m = await _call<Map<Object?, Object?>>('downloadStatus', {'id': id});
    return m == null ? const {'status': 'missing'} : m.map((k, v) => MapEntry('$k', v));
  }

  static Future<void> downloadCancel(int id) => _call<void>('downloadCancel', {'id': id});

  /// Build number of the installed app.
  static Future<int?> appBuild() => _call<int>('appBuild');

  /// Opens Android's installer for a downloaded APK. False when the learner
  /// must first allow installs; the system page for that is opened instead.
  static Future<bool> installApk(String path) async => await _call<bool>('installApk', {'path': path}) ?? false;
}
