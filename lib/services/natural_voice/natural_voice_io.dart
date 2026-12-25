import 'dart:async';
import 'dart:io';
import 'dart:isolate';

import 'package:archive/archive_io.dart';
import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sherpa_onnx/sherpa_onnx.dart' as so;

import '../native_bridge.dart';
import 'clip_audio.dart';
import 'natural_voice.dart';

NaturalVoice createNaturalVoice() =>
    defaultTargetPlatform == TargetPlatform.android && !Platform.environment.containsKey('FLUTTER_TEST')
        ? _AndroidVoice()
        : _NotHere();

/// Desktop builds and tests: no natural voice.
class _NotHere extends NaturalVoice {
  _NotHere() : super.base();
  @override
  NaturalVoiceState get state => NaturalVoiceState.unsupported;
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
  Future<int> speakAll(List<String> texts, {required int sid, double speed = 1.0, void Function(int index)? onSentence}) async => 0;
  @override
  Future<bool> speakSample(String text, {required int sid, double speed = 1.0, void Function()? onStart}) async => false;
  @override
  Future<void> stop() async {}
  @override
  Future<void> warmUp() async {}
}

const _modelName = 'sherpa-onnx-supertonic-3-tts-int8-2026-05-11';
const _modelUrl = 'https://github.com/k2-fsa/sherpa-onnx/releases/download/tts-models/$_modelName.tar.bz2';

const _modelFiles = [
  'duration_predictor.int8.onnx',
  'text_encoder.int8.onnx',
  'vector_estimator.int8.onnx',
  'vocoder.int8.onnx',
  'tts.json',
  'unicode_indexer.bin',
  'voice.bin',
];

/// Unpacks a .tar.bz2 off the UI thread. Kept outside the class: a closure in a
/// method can drag the whole engine along, and that can't cross isolates.
Future<void> unpackVoice(String archive, String into) => Isolate.run(() => extractFileToDisk(archive, into));

class _AndroidVoice extends NaturalVoice {
  _AndroidVoice() : super.base();

  NaturalVoiceState _state = NaturalVoiceState.missing;
  double _progress = 0;
  String? _error;

  _Worker? _worker;
  Future<_Worker?>? _starting;
  final AudioPlayer _player = AudioPlayer();
  int _gen = 0;

  @override
  NaturalVoiceState get state => _state;
  @override
  double get progress => _progress;
  @override
  String? get error => _error;

  void _set(NaturalVoiceState s, {String? error}) {
    _state = s;
    _error = error;
    notifyListeners();
  }

  Future<Directory> _root() async => Directory('${(await getApplicationSupportDirectory()).path}/natural_voice');
  Future<String> _modelDir() async => '${(await _root()).path}/$_modelName';

  Future<bool> _installed() async {
    final d = await _modelDir();
    return _modelFiles.every((f) => File('$d/$f').existsSync());
  }

  static const _idKey = 'natural_voice_download_id';
  Timer? _poll;
  int? _id;
  bool _unpacking = false;

  @override
  Future<void> init() async {
    try {
      // The Kokoro model used before could not keep up on phones.
      final prefs = await SharedPreferences.getInstance();
      final oldId = prefs.getInt('kokoro_download_id');
      if (oldId != null) {
        await NativeBridge.downloadCancel(oldId);
        await prefs.remove('kokoro_download_id');
      }
      final old = Directory('${(await getApplicationSupportDirectory()).path}/kokoro');
      if (old.existsSync()) await old.delete(recursive: true);
    } catch (_) {}
    try {
      if (await _installed()) return _set(NaturalVoiceState.ready);
      // A download that was started earlier keeps running in Android's
      // DownloadManager even if the app was closed: pick it up again.
      final prefs = await SharedPreferences.getInstance();
      _id = prefs.getInt(_idKey);
      if (_id != null) {
        _set(NaturalVoiceState.downloading);
        _startPolling();
      } else {
        _set(NaturalVoiceState.missing);
      }
    } catch (_) {
      _set(NaturalVoiceState.missing);
    }
  }

  @override
  Future<void> download() async {
    if (_state == NaturalVoiceState.downloading || _state == NaturalVoiceState.ready) return;
    _progress = 0;
    _set(NaturalVoiceState.downloading);
    final id = await NativeBridge.downloadStart(
      url: _modelUrl,
      file: '$_modelName.tar.bz2',
      title: 'Natural voice for Gate Blaster',
      description: 'Soft read-aloud voice, about ${NaturalVoice.downloadMb} MB',
    );
    if (id == null) {
      return _set(NaturalVoiceState.failed, error: "The download couldn't start. Try again.");
    }
    _id = id;
    (await SharedPreferences.getInstance()).setInt(_idKey, id);
    _startPolling();
  }

  void _startPolling() {
    _poll?.cancel();
    _poll = Timer.periodic(const Duration(milliseconds: 800), (_) => _check());
    _check();
  }

  Future<void> _forget() async {
    _poll?.cancel();
    _poll = null;
    _id = null;
    (await SharedPreferences.getInstance()).remove(_idKey);
  }

  Future<void> _check() async {
    final id = _id;
    if (id == null || _unpacking) return;
    final st = await NativeBridge.downloadStatus(id);
    switch (st['status']) {
      case 'done':
        _unpacking = true;
        _poll?.cancel();
        await _unpack(st['path'] as String?);
        _unpacking = false;
      case 'failed':
        await NativeBridge.downloadCancel(id);
        await _forget();
        _set(NaturalVoiceState.failed, error: 'The download stopped. Check the connection and try again.');
      case 'missing':
        // Removed from the system's download list (or cancelled there).
        await _forget();
        _set(await _installed() ? NaturalVoiceState.ready : NaturalVoiceState.missing);
      default:
        final got = (st['got'] as num?)?.toDouble() ?? 0;
        var total = (st['total'] as num?)?.toDouble() ?? -1;
        if (total <= 0) total = NaturalVoice.downloadMb * 1024 * 1024.0;
        final p = (got / total).clamp(0.0, 0.99);
        // Paused means Android is waiting for a connection; it resumes by itself.
        final waiting = st['status'] == 'paused';
        if ((p - _progress).abs() > 0.004 || waiting != _waiting || _state != NaturalVoiceState.downloading) {
          _progress = p;
          _waiting = waiting;
          _set(NaturalVoiceState.downloading);
        }
    }
  }

  bool _waiting = false;

  /// True while Android waits for a connection to carry on the download.
  @override
  bool get waitingForNetwork => _state == NaturalVoiceState.downloading && _waiting;

  Future<void> _unpack(String? path) async {
    final id = _id;
    try {
      if (path == null || !File(path).existsSync()) throw const FileSystemException('missing');
      final root = await _root();
      await root.create(recursive: true);
      await unpackVoice(path, root.path);
      _progress = 1;
      final ok = await _installed();
      _set(ok ? NaturalVoiceState.ready : NaturalVoiceState.failed,
          error: ok ? null : 'The voice files were incomplete. Try the download again.');
    } catch (_) {
      _set(NaturalVoiceState.failed, error: "The voice couldn't be unpacked. Try the download again.");
    } finally {
      if (id != null) await NativeBridge.downloadCancel(id); // also deletes the archive
      await _forget();
    }
  }

  @override
  Future<void> cancelDownload() async {
    final id = _id;
    if (id != null) await NativeBridge.downloadCancel(id);
    await _forget();
    _progress = 0;
    _set(NaturalVoiceState.missing);
  }

  @override
  Future<void> deleteModel() async {
    await stop();
    _worker?.close();
    _worker = null;
    _warming = null;
    try {
      final root = await _root();
      if (root.existsSync()) root.deleteSync(recursive: true);
    } catch (_) {}
    _set(NaturalVoiceState.missing);
  }

  Future<_Worker?> _ensureWorker() async {
    if (_worker != null) return _worker;
    // Quick taps share one start, so the model is only loaded once.
    try {
      return await (_starting ??= _startWorker());
    } finally {
      _starting = null;
    }
  }

  Future<_Worker?> _startWorker() async {
    if (!await _installed()) return null;
    final tmp = await getTemporaryDirectory();
    return _worker = await _Worker.start(await _modelDir(), '${tmp.path}/natural_voice');
  }

  /// Where the sample of a voice at a speed is kept.
  Future<File> _sampleFile(int sid, double speed) async =>
      File('${(await _root()).path}/samples/v2-$sid-${speed.toStringAsFixed(2)}.wav');

  @override
  Future<bool> speakSample(String text, {required int sid, double speed = 1.0, void Function()? onStart}) async {
    if (_state != NaturalVoiceState.ready) return false;
    final gen = ++_gen;
    try {
      final kept = await _sampleFile(sid, speed);
      if (!kept.existsSync()) {
        final made = await (await _ensureWorker())?.generate(text, sid, speed);
        if (made == null) return gen != _gen;
        await kept.parent.create(recursive: true);
        // Temporary name first, so a half-written sample is never kept.
        final part = await File(made).copy('${kept.path}.part');
        File(made).deleteSync();
        await part.rename(kept.path);
      }
      if (gen != _gen) return true;
      await _playList(gen, 1, (_) async => kept.path, onSentence: (_) => onStart?.call(), keep: true);
      return true;
    } catch (_) {
      return gen != _gen;
    }
  }

  @override
  Future<int> speakAll(List<String> texts, {required int sid, double speed = 1.0, void Function(int index)? onSentence}) async {
    if (_state != NaturalVoiceState.ready || texts.isEmpty) return 0;
    final gen = ++_gen;
    final w = await _ensureWorker();
    if (w == null || gen != _gen) return 0;
    return _playList(gen, texts.length, (i) => w.generate(texts[i], sid, speed), onSentence: onSentence);
  }

  /// Plays [count] clips back to back. [make] produces them in order, staying
  /// at most [NaturalVoice.readAhead] ahead of the one being heard, and each is
  /// added to the player's playlist while earlier ones play. If the voice
  /// catches up, the player waits and carries on when the next clip arrives.
  /// Returns how many clips were played.
  Future<int> _playList(int gen, int count, Future<String?> Function(int) make,
      {void Function(int)? onSentence, bool keep = false}) async {
    final paths = <String>[];
    var heard = -1;
    var allMade = false;
    var moved = Completer<void>();
    final done = Completer<void>();

    void finishIfOver() {
      final over = allMade && heard >= paths.length - 1 && _player.processingState == ProcessingState.completed;
      if ((gen != _gen || over || (allMade && paths.isEmpty)) && !done.isCompleted) done.complete();
    }

    void hear(int i) {
      if (gen != _gen || i <= heard || i >= paths.length) return;
      if (!keep) {
        for (var k = heard < 0 ? 0 : heard; k < i; k++) {
          _delete(paths[k]);
        }
      }
      heard = i;
      onSentence?.call(i);
      if (!moved.isCompleted) moved.complete();
    }

    final subs = <StreamSubscription<Object?>>[];
    _endRun = () {
      if (!moved.isCompleted) moved.complete();
      if (!done.isCompleted) done.complete();
    };
    try {
      for (var i = 0; i < count && gen == _gen; i++) {
        while (gen == _gen && i > heard + NaturalVoice.readAhead) {
          moved = Completer<void>();
          await moved.future;
        }
        if (gen != _gen) break;
        final path = await make(i);
        if (path == null) break;
        paths.add(path);
        if (gen != _gen) break;
        if (i == 0) {
          await _player.setAudioSources([AudioSource.file(path)]);
          if (gen != _gen) break;
          hear(0);
          subs.add(_player.currentIndexStream.listen((k) {
            if (k != null) hear(k);
          }));
          subs.add(_player.processingStateStream.listen((_) => finishIfOver()));
          unawaited(_player.play());
        } else {
          await _player.addAudioSource(AudioSource.file(path));
        }
      }
      allMade = true;
      finishIfOver();
      await done.future;
      return heard + 1;
    } finally {
      for (final s in subs) {
        await s.cancel();
      }
      if (gen == _gen) {
        // just_audio stays in its playing state after the end.
        try {
          await _player.pause();
        } catch (_) {}
      }
      if (!keep) paths.forEach(_delete);
    }
  }

  /// Releases a run that is waiting, when [stop] ends it.
  void Function()? _endRun;

  void _delete(String path) {
    try {
      File(path).deleteSync();
    } catch (_) {}
  }

  Future<void>? _warming;

  @override
  Future<void> warmUp() {
    if (_state != NaturalVoiceState.ready) return Future.value();
    return _warming ??= () async {
      try {
        final w = await _ensureWorker();
        // A tiny sentence makes the isolate load the model and the phoneme
        // data now, instead of when the learner presses play.
        final path = await w?.generate('Ready.', naturalSpeakers.first.sid, 1.0);
        if (path != null) {
          try {
            File(path).deleteSync();
          } catch (_) {}
        }
      } catch (_) {
        _warming = null;
      }
    }();
  }

  @override
  Future<void> stop() async {
    _gen++;
    _worker?.dropWaiting();
    _endRun?.call();
    _endRun = null;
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

/// A background isolate that keeps the voice model loaded and writes each
/// generated sentence to a WAV file.
class _Worker {
  final Isolate _isolate;
  final SendPort _send;
  final ReceivePort _inbox;
  final Map<int, Completer<String?>> _pending = {};

  /// Jobs not handed to the isolate yet. It cannot be interrupted while it
  /// generates, so it gets one job at a time and the rest can be dropped.
  final List<List<Object>> _waiting = [];
  bool _busy = false;
  int _next = 0;

  _Worker._(this._isolate, this._send, this._inbox) {
    _inbox.listen((msg) {
      if (msg is List && msg.length == 2) {
        _busy = false;
        _pending.remove(msg[0] as int)?.complete(msg[1] as String?);
        _sendNext();
      }
    });
  }

  static Future<_Worker> start(String modelDir, String outDir) async {
    final out = Directory(outDir);
    if (out.existsSync()) out.deleteSync(recursive: true); // clips left from last time
    out.createSync(recursive: true);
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
    _waiting.add([id, text, sid, speed]);
    _sendNext();
    return c.future;
  }

  void _sendNext() {
    if (_busy || _waiting.isEmpty) return;
    _busy = true;
    _send.send(_waiting.removeAt(0));
  }

  /// Forgets jobs that have not started; their futures complete with null.
  void dropWaiting() {
    final ids = [for (final job in _waiting) job[0] as int];
    _waiting.clear();
    for (final id in ids) {
      _pending.remove(id)?.complete(null);
    }
  }

  void close() {
    for (final c in _pending.values) {
      if (!c.isCompleted) c.complete(null);
    }
    _pending.clear();
    _waiting.clear();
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
              supertonic: so.OfflineTtsSupertonicModelConfig(
                durationPredictor: '$modelDir/duration_predictor.int8.onnx',
                textEncoder: '$modelDir/text_encoder.int8.onnx',
                vectorEstimator: '$modelDir/vector_estimator.int8.onnx',
                vocoder: '$modelDir/vocoder.int8.onnx',
                ttsJson: '$modelDir/tts.json',
                unicodeIndexer: '$modelDir/unicode_indexer.bin',
                voiceStyle: '$modelDir/voice.bin',
              ),
              // Phones have few fast cores. More threads land on slow ones
              // and make it slower: 2 took 0.60 s per second of speech on a
              // Dimensity 7200, 4 took 0.92.
              numThreads: 2,
            ),
          ));
        }
        final audio = tts!.generate(text: msg[1] as String, sid: msg[2] as int, speed: msg[3] as double);
        if (audio.samples.isNotEmpty) {
          final speed = msg[3] as double;
          path = '$outDir/s${n++}.wav';
          final clip = tidyClip(audio.samples, audio.sampleRate, pause: 0.25 / speed);
          if (!so.writeWave(filename: path, samples: clip, sampleRate: audio.sampleRate)) path = null;
        }
      } catch (_) {
        path = null;
      }
      reply?.send([id, path]);
    });
  }
}
