// Non-web stand-ins for web_bridge_web.dart. Everything is a no-op.

bool get webSupported => false;

void webRequestFullscreen() {}

void webExitFullscreen() {}

bool get webIsFullscreen => false;

/// Calls [onChange] with `true` when the page becomes visible again and
/// `false` when it is hidden. Returns a function that removes the listener.
void Function() webOnVisibilityChange(void Function(bool visible) onChange) => () {};

bool get webPageVisible => true;

/// 'granted', 'denied', 'default' or 'unsupported'.
String get webNotificationPermission => 'unsupported';

Future<String> webRequestNotificationPermission() async => 'unsupported';

void webShowNotification(String title, String body, {String? tag, void Function()? onClick}) {}

/// Off the web the platform speech engine is used, so this is always true.
bool get webSpeechSupported => true;
