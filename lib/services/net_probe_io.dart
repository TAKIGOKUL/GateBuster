import 'dart:io';

Future<bool> isOnline() async {
  try {
    final r = await InternetAddress.lookup('www.google.com').timeout(const Duration(seconds: 2));
    return r.isNotEmpty && r.first.rawAddress.isNotEmpty;
  } catch (_) {
    return false;
  }
}
