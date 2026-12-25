/// Browser-only helpers (fullscreen, page visibility, notifications), with
/// no-op stand-ins everywhere else.
library;

export 'web_bridge_stub.dart' if (dart.library.js_interop) 'web_bridge_web.dart';
