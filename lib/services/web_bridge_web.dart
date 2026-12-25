// Browser helpers for focus mode and study reminders (web only).
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:web/web.dart' as web;

bool get webSupported => true;

void webRequestFullscreen() {
  try {
    if (web.document.fullscreenElement != null) return;
    final el = web.document.documentElement;
    el?.requestFullscreen().toDart.catchError((Object _) => null);
  } catch (_) {}
}

void webExitFullscreen() {
  try {
    if (web.document.fullscreenElement == null) return;
    web.document.exitFullscreen().toDart.catchError((Object _) => null);
  } catch (_) {}
}

bool get webIsFullscreen {
  try {
    return web.document.fullscreenElement != null;
  } catch (_) {
    return false;
  }
}

bool get webPageVisible {
  try {
    return web.document.visibilityState != 'hidden';
  } catch (_) {
    return true;
  }
}

void Function() webOnVisibilityChange(void Function(bool visible) onChange) {
  final JSFunction handler = ((web.Event _) => onChange(webPageVisible)).toJS;
  try {
    web.document.addEventListener('visibilitychange', handler);
  } catch (_) {
    return () {};
  }
  return () {
    try {
      web.document.removeEventListener('visibilitychange', handler);
    } catch (_) {}
  };
}

bool get _hasNotifications {
  try {
    return web.window.has('Notification');
  } catch (_) {
    return false;
  }
}

String get webNotificationPermission {
  if (!_hasNotifications) return 'unsupported';
  try {
    return web.Notification.permission;
  } catch (_) {
    return 'unsupported';
  }
}

/// Must be called from a user gesture (a tap), or browsers refuse it.
Future<String> webRequestNotificationPermission() async {
  if (!_hasNotifications) return 'unsupported';
  try {
    final r = await web.Notification.requestPermission().toDart;
    return r.toDart;
  } catch (_) {
    return webNotificationPermission;
  }
}

void webShowNotification(String title, String body, {String? tag, void Function()? onClick}) {
  if (webNotificationPermission != 'granted') return;
  try {
    final n = web.Notification(
      title,
      web.NotificationOptions(body: body, tag: tag ?? 'gate-study-call', requireInteraction: true),
    );
    n.onclick = ((web.Event _) {
      try {
        web.window.focus();
      } catch (_) {}
      n.close();
      onClick?.call();
    }).toJS;
  } catch (_) {}
}

/// True when the browser has the Web Speech API for reading aloud. Android's
/// in-app web views usually do not.
bool get webSpeechSupported {
  try {
    return web.window.has('speechSynthesis');
  } catch (_) {
    return false;
  }
}
