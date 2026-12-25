import 'dart:io';

import 'package:http/http.dart' as http;

/// Downloads [url] into [file], carrying on from what an earlier try left
/// there. A connection that stalls for 30 seconds counts as dropped and is
/// tried again, up to [tries] times without any progress. Throws when it
/// can't finish; the part already fetched is kept for next time.
/// [cancelled] is checked as data arrives and ends the download early.
Future<void> resumableDownload(
  Uri url,
  File file, {
  required int size,
  required void Function(double progress) onProgress,
  bool Function()? cancelled,
  int tries = 3,
}) async {
  if (file.existsSync() && file.lengthSync() > size) file.deleteSync();
  var failed = 0;
  while (true) {
    var got = file.existsSync() ? file.lengthSync() : 0;
    if (got == size) return;
    final before = got;
    final client = http.Client();
    try {
      final req = http.Request('GET', url)..headers['Range'] = 'bytes=$got-';
      final res = await client.send(req).timeout(const Duration(seconds: 30));
      if (res.statusCode == 200) {
        got = 0;
      } else if (res.statusCode != 206) {
        throw HttpException('HTTP ${res.statusCode}');
      }
      final sink = file.openWrite(mode: got == 0 ? FileMode.write : FileMode.append);
      try {
        await for (final chunk in res.stream.timeout(const Duration(seconds: 30))) {
          if (cancelled?.call() ?? false) return;
          sink.add(chunk);
          got += chunk.length;
          onProgress((got / size).clamp(0.0, 1.0));
        }
      } finally {
        await sink.close();
      }
      if (got == size) return;
      throw const HttpException('ended early');
    } catch (_) {
      failed = got > before ? 1 : failed + 1;
      if (failed >= tries || (cancelled?.call() ?? false)) rethrow;
      await Future<void>.delayed(const Duration(seconds: 2));
    } finally {
      client.close();
    }
  }
}
