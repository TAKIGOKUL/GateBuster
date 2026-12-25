import 'dart:async';
import 'dart:io';
import 'dart:isolate';

import 'package:archive/archive_io.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:just_audio/just_audio.dart';
import 'package:path_provider/path_provider.dart';
import 'package:sherpa_onnx/sherpa_onnx.dart' as so;

import 'kokoro_engine.dart';

KokoroEngine createKokoroEngine() =>
    defaultTargetPlatform == TargetPlatform.android ? _KokoroAndroid() : _NotHere();

/// Desktop builds and tests: no Kokoro.
class _NotHere extends KokoroEngine {
  _NotHere() : super.base();
  @override
  KokoroState get state => KokoroState.unsupported;
  @override
  double get progress => 0;
  @override
  String? get error => null;
  @override
  Future<void> init() async {}
  @override
  Future<void> download() async {}
  @override
  Future<void> cancelDownload() async {}
  @override
  Future<void> deleteModel() async {}
  @override
  Future<bool> speak(String text, {required int sid, double speed = 1.0, String? upcoming}) async => false;
  @override
  Future<void> stop() async {}
}

const _modelName = 'kokoro-int8-en-v0_19';
const _modelUrl = 'https://github.com/k2-fsa/sherpa-onnx/releases/download/tts-models/$_modelName.tar.bz2';

class _KokoroAndroid extends KokoroEngine {
  _KokoroAndroid() : super.base();

  KokoroState _state = KokoroState.missing;
  double _progress = 0;
  String? _error;
  http.Client? _client;
  bool _cancel = false;

  _Worker? _worker;
  final AudioPlayer _player = AudioPlayer();
  int _gen = 0;

  /// Audio already generated (or being generated) for upcoming text.
  final Map<String, Future<String?>> _cache = {};

  @override
  KokoroState get state => _state;
  @override
  double get progress => _progress;
  @override
  String? get error => _error;

  void _set(KokoroState s, {String? error}) {
    _state = s;
    _error = error;
    notifyListeners();
  }

  Future<Directory> _root() async => Directory('${(await getApplicationSupportDirectory()).path}/kokoro');
  Future<String> _modelDir() async => '${(await _root()).path}/$_modelName';

  Future<bool> _installed() async {
    final d = await _modelDir();
    return File('$d/model.int8.onnx').existsSync() &&
        File('$d/voices.bin').existsSync() &&
        File('$d/tokens.txt').existsSync() &&
        Directory('$d/espeak-ng-data').existsSync();
  }

  @override
  Future<void> init() async {
    try {
      _set(await _installed() ? KokoroState.ready : KokoroState.missing);
    } catch (_) {
      _set(KokoroState.missing);
    }
  }

  @override
  Future<void> download() async {
    if (_state == KokoroState.downloading || _state == KokoroState.ready) return;
    _cancel = false;
    _progress = 0;
    _set(KokoroState.downloading);
    final root = await _root();
    await root.create(recursive: true);
    final archive = File('${root.path}/$_modelName.tar.bz2');
    try {
      final client = _client = http.Client();
      final res = await client.send(http.Request('GET', Uri.parse(_modelUrl)));
      if (res.statusCode != 200) throw HttpException('HTTP ${res.statusCode}');
      final total = res.contentLength ?? KokoroEngine.downloadMb * 1024 * 1024;
      final sink = archive.openWrite();
      var got = 0;
      var lastNotify = 0.0;
      await for (final chunk in res.stream) {
        if (_cancel) break;
        sink.add(chunk);
        got += chunk.length;
        _progress = (got / total).clamp(0.0, 0.99);
        if (_progress - lastNotify > 0.01) {
          lastNotify = _progress;
          notifyListeners();
        }
      }
      await sink.close();
      client.close();
      _client = null;
      if (_cancel) {
        if (archive.existsSync()) archive.deleteSync();
        _set(KokoroState.missing);
        return;
      }
      // Unpack off the UI thread.
      final out = root.path;
      final path = archive.path;
      await Isolate.run(() => extractFileToDisk(path, out));
      archive.deleteSync();
      _progress = 1;
      _set(await _installed() ? KokoroState.ready : KokoroState.failed,
          error: await _installed() ? null : 'The voice files were incomplete. Try the download again.');
    } catch (e) {
      _client?.close();
      _client = null;
      try {
        if (archive.existsSync()) archive.deleteSync();
      } catch (_) {}
      _set(KokoroState.failed, error: 'The download stopped. Check the connection and try again.');
    }
  }

  @override
  Future<void> cancelDownload() async {
    _cancel = true;
    _client?.close();
  }

  @override
  Future<void> deleteModel() async {
    await stop();
    _worker?.close();
    _worker = null;
    try {
      final root = await _root();
      if (root.existsSync()) root.deleteSync(recursive: true);
    } catch (_) {}
    _set(KokoroState.missing);
  }

  Future<_Worker?> _ensureWorker() async {
    if (_worker != null) return _worker;
    if (!await _installed()) return null;
    final tmp = await getTemporaryDirectory();
    _worker = await _Worker.start(await _modelDir(), '${tmp.path}/kokoro');
    return _worker;
  }

  Future<String?> _audioFor(String text, int sid, double speed) {
    final key = '$sid|$speed|$text';
    return _cache.putIfAbsent(key, () async {
      final w = await _ensureWorker();
      return w?.generate(text, sid, speed);
    });
  }

  @override
  Future<bool> speak(String text, {required int sid, double speed = 1.0, String? upcoming}) async {
    if (_state != KokoroState.ready) return false;
    final gen = ++_gen;
    try {
      final path = await _audioFor(text, sid, speed);
      _cache.remove('$sid|$speed|$text');
      if (upcoming != null && upcoming.trim().isNotEmpty) {
        // Start the next sentence now so it is ready when this one ends.
        unawaited(_audioFor(upcoming, sid, speed));
      }
      if (path == null || gen != _gen) return gen != _gen;
      await _player.setFilePath(path);
      if (gen != _gen) return true;
      await _player.play(); // completes when playback ends or is stopped
      try {
        File(path).deleteSync();
      } catch (_) {}
      return true;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<void> stop() async {
    _gen++;
    _cache.clear();
    try {
      await _player.stop();
    } catch (_) {}
  }

  @override
  void dispose() {
    _player.dispose();
    _worker?.close();
    super.dispose();
  }
}

/// A background isolate that keeps the Kokoro model loaded and writes each
/// generated sentence to a WAV file.
class _Worker {
  final Isolate _isolate;
  final SendPort _send;
  final ReceivePort _inbox;
  final Map<int, Completer<String?>> _pending = {};
  int _next = 0;

  _Worker._(this._isolate, this._send, this._inbox) {
    _inbox.listen((msg) {
      if (msg is List && msg.length == 2) {
        _pending.remove(msg[0] as int)?.complete(msg[1] as String?);
      }
    });
  }

  static Future<_Worker> start(String modelDir, String outDir) async {
    await Directory(outDir).create(recursive: true);
    final inbox = ReceivePort();
    final first = Completer<SendPort>();
    final isolate = await Isolate.spawn(_main, [inbox.sendPort, modelDir, outDir]);
    late StreamSubscription sub;
    // The first message is the worker's own port.
    final ports = inbox.asBroadcastStream();
    sub = ports.listen((m) {
      if (m is SendPort && !first.isCompleted) {
        first.complete(m);
        sub.cancel();
      }
    });
    final send = await first.future;
    final rest = ReceivePort();
    send.send(rest.sendPort);
    inbox.close();
    return _Worker._(isolate, send, rest);
  }

  Future<String?> generate(String text, int sid, double speed) {
    final id = _next++;
    final c = Completer<String?>();
    _pending[id] = c;
    _send.send([id, text, sid, speed]);
    return c.future;
  }

  void close() {
    for (final c in _pending.values) {
      if (!c.isCompleted) c.complete(null);
    }
    _pending.clear();
    _inbox.close();
    _isolate.kill(priority: Isolate.immediate);
  }

  static void _main(List args) {
    final hello = args[0] as SendPort;
    final modelDir = args[1] as String;
    final outDir = args[2] as String;
    final port = ReceivePort();
    hello.send(port.sendPort);
    SendPort? reply;
    so.OfflineTts? tts;
    var n = 0;
    port.listen((msg) {
      if (msg is SendPort) {
        reply = msg;
        return;
      }
      if (msg is! List) return;
      final id = msg[0] as int;
      String? path;
      try {
        if (tts == null) {
          so.initBindings();
          tts = so.OfflineTts(so.OfflineTtsConfig(
            model: so.OfflineTtsModelConfig(
              kokoro: so.OfflineTtsKokoroModelConfig(
                model: '$modelDir/model.int8.onnx',
                voices: '$modelDir/voices.bin',
                tokens: '$modelDir/tokens.txt',
                dataDir: '$modelDir/espeak-ng-data',
              ),
              numThreads: 2,
            ),
          ));
        }
        final audio = tts!.generate(text: msg[1] as String, sid: msg[2] as int, speed: msg[3] as double);
        if (audio.samples.isNotEmpty) {
          path = '$outDir/s${n++ % 8}.wav';
          if (!so.writeWave(filename: path, samples: audio.samples, sampleRate: audio.sampleRate)) path = null;
        }
      } catch (_) {
        path = null;
      }
      reply?.send([id, path]);
    });
  }
}
