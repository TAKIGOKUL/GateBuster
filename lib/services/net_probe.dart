/// Tells whether the device can reach the internet right now. Used to avoid
/// network-only speech voices when offline. Always true on the web.
library;

export 'net_probe_stub.dart' if (dart.library.io) 'net_probe_io.dart';
