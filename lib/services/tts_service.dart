import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';

import 'web_bridge.dart' show webSpeechSupported;

import '../state/app_state.dart';
import '../utils/sentences.dart';
import 'net_probe.dart';
import 'natural_voice/natural_voice.dart';

class TtsVoice {
  final String name;
  final String locale;
  final String? quality; // Android: "very high", "high", ...
  final bool network;
  final bool notInstalled;
  final int score;
  const TtsVoice(this.name, this.locale, {this.quality, this.network = false, this.notInstalled = false, this.score = 0});

  Map<String, String> get asMap => {'name': name, 'locale': locale};

  /// Readable label for the voice picker.
  String get label {
    var n = name;
    // Android names look like "en-in-x-ena-local"; make them friendlier.
    if (RegExp(r'^[a-z]{2}-[a-z]{2}-x-').hasMatch(n)) {
      final parts = n.split('-');
      n = 'Voice ${parts.length > 3 ? parts[3].toUpperCase() : n}${network ? ' (online)' : ''}';
    }
    return '$n · $locale';
  }
}

enum SpeakState { idle, playing, paused }

/// One unit of speech: a sentence (split into engine-sized chunks).
class SpeechItem {
  final List<String> chunks;
  final int section;
  final int chars;
  const SpeechItem(this.chunks, {this.section = 0, required this.chars});

  /// The whole sentence, up to its full stop.
  String get text => chunks.join(' ');
}

/// Reads a list of sentences aloud, one at a time, and reports which one is
/// playing. Pause is stop + remembered sentence, which behaves the same on
/// Android and the web. Start times of spoken sentences are kept on a
/// playback clock so [rewind] can step back about ten seconds.
class TtsService extends ChangeNotifier {
  final FlutterTts _tts = FlutterTts();

  /// On-device natural voice (Android). The browser voice is used on the web.
  final NaturalVoice natural = NaturalVoice();
  AppState? _app;

  List<TtsVoice> voices = [];
  TtsVoice? voice;
  bool voicesLoaded = false;

  /// Why nothing can be heard, when the browser offers no voice or speech
  /// never starts. Null when reading aloud works or has not been tried.
  String? noVoice;
  int _fails = 0;

  static const _noVoiceText = 'This browser has no voice for reading aloud. Open the page in Chrome to hear it.';

  SpeakState state = SpeakState.idle;
  String? ownerId; // id of the page that started playback

  /// Index of the sentence being read (or paused on); -1 when idle.
  int sentence = -1;

  List<SpeechItem> _items = [];
  int _chunk = 0;
  int _gen = 0;
  Completer<void>? _done;
  bool _started = false;
  bool _disposed = false;

  /// Voice used for this session instead of [voice] (offline fallback).
  TtsVoice? _override;

  final Stopwatch _clock = Stopwatch();
  late final SpeechTimeline timeline = SpeechTimeline(
    estimate: (i) => i >= 0 && i < _items.length ? estimateSpeech(_items[i].chars, speed) : const Duration(seconds: 3),
  );

  void attach(AppState app) {
    _app = app;
    _init();
  }

  double get speed => _app?.settings.speed ?? 0.9;

  int get sentenceCount => _items.length;

  /// Section of the sentence being read, or -1.
  int get section => sentence >= 0 && sentence < _items.length ? _items[sentence].section : -1;

  bool get isActive => state != SpeakState.idle;

  Future<void> _init() async {
    natural.addListener(_naturalChanged);
    unawaited(natural.init());
    if (kIsWeb && !webSpeechSupported) {
      noVoice = _noVoiceText;
      voicesLoaded = true;
      notifyListeners();
      return;
    }
    try {
      _tts.setStartHandler(() {
        _started = true;
        if (noVoice != null) {
          noVoice = null;
          if (!_disposed) notifyListeners();
        }
      });
      _tts.setCompletionHandler(_complete);
      _tts.setErrorHandler((_) => _complete());
      _tts.setCancelHandler(_complete);
      await _tts.awaitSpeakCompletion(false);
      await _tts.setPitch(1.0);
      await _tts.setVolume(1.0);
    } catch (_) {}
    await _loadVoices();
  }

  NaturalVoiceState? _lastNaturalState;

  void _naturalChanged() {
    final s = natural.state;
    // Just downloaded: load the model now so the first read starts quickly.
    if (s == NaturalVoiceState.ready && _lastNaturalState == NaturalVoiceState.downloading) warmUp();
    _lastNaturalState = s;
    if (!_disposed) notifyListeners();
  }

  /// Loads the natural voice ahead of time (called when a topic opens), so
  /// pressing play doesn't wait for the model to load.
  void warmUp() {
    if (usingNatural) unawaited(natural.warmUp());
  }

  static const naturalPrefix = 'natural:';

  /// True when sentences are spoken by the natural voice: it is downloaded and either
  /// chosen, or the voice is on Automatic.
  bool get usingNatural {
    if (!natural.ready) return false;
    final n = _app?.settings.voiceName;
    return n == null || n.startsWith(naturalPrefix);
  }

  bool get naturalChosen => (_app?.settings.voiceName ?? '').startsWith(naturalPrefix);

  NaturalSpeaker get naturalSpeaker {
    final n = _app?.settings.voiceName;
    return naturalSpeakerById(n != null && n.startsWith(naturalPrefix) ? n.substring(naturalPrefix.length) : null);
  }

  /// Short name of the voice that will read, for settings and the reader.
  String get voiceLabel {
    if (usingNatural) return 'Natural · ${naturalSpeaker.name}';
    if (_app?.settings.voiceName == null || naturalChosen) {
      return bestVoice?.label ?? (voicesLoaded ? 'system default' : 'loading…');
    }
    return voice?.label ?? _app!.settings.voiceName!;
  }

  Future<void> setNaturalSpeaker(NaturalSpeaker v) async {
    final app = _app;
    if (app == null) return;
    app.updateSettings((s) {
      s.voiceName = '$naturalPrefix${v.id}';
      s.voiceLocale = null;
    });
    notifyListeners();
    if (state == SpeakState.playing) {
      _restartCurrent();
    } else {
      await preview();
    }
  }

  void _complete() {
    final d = _done;
    if (d != null && !d.isCompleted) d.complete();
  }

  static bool get _android => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  Future<void> _loadVoices() async {
    // Browsers fill the voice list asynchronously; Android needs the engine
    // to finish binding. Retry for a few seconds.
    final offline = _android ? !(await isOnline()) : false;
    for (var i = 0; i < 16 && !_disposed; i++) {
      try {
        final raw = await _tts.getVoices;
        if (raw is List && raw.isNotEmpty) {
          final list = <TtsVoice>[];
          for (final v in raw) {
            if (v is! Map) continue;
            final name = (v['name'] ?? '').toString();
            final locale = (v['locale'] ?? '').toString();
            if (name.isEmpty) continue;
            final loc = locale.toLowerCase().replaceAll('_', '-');
            if (!loc.startsWith('en')) continue;
            final quality = v['quality']?.toString();
            final network = v['network_required']?.toString() == '1' ||
                v['network_required'] == true ||
                name.toLowerCase().contains('network');
            final notInstalled = (v['features'] ?? '').toString().toLowerCase().contains('notinstalled');
            list.add(TtsVoice(name, locale,
                quality: quality,
                network: network,
                notInstalled: notInstalled,
                score: scoreVoice(name, locale,
                    quality: quality, network: network, notInstalled: notInstalled, android: _android, offline: offline)));
          }
          if (list.isNotEmpty) {
            // Only English (India) device voices are offered. A device with
            // none keeps its other English voices so read-aloud still works.
            final india = list.where((v) => v.locale.toLowerCase().replaceAll('_', '-').startsWith('en-in')).toList();
            if (india.isNotEmpty) {
              list
                ..clear()
                ..addAll(india);
            }
            list.sort((a, b) => b.score != a.score ? b.score.compareTo(a.score) : a.name.compareTo(b.name));
            voices = list;
            break;
          }
        }
      } catch (_) {}
      await Future<void>.delayed(Duration(milliseconds: i < 4 ? 300 : 700));
    }
    voicesLoaded = true;
    if (kIsWeb && voices.isEmpty) noVoice = _noVoiceText;
    await _applyVoice();
    if (!_disposed) notifyListeners();
  }

  /// Higher is softer / more natural. On Android, high and very high quality
  /// voices that work on the device are preferred; network-only voices lose
  /// a little always and a lot when the device is offline.
  static int scoreVoice(
    String name,
    String locale, {
    String? quality,
    bool network = false,
    bool notInstalled = false,
    bool android = false,
    bool offline = false,
  }) {
    final n = name.toLowerCase();
    final l = locale.toLowerCase().replaceAll('_', '-');
    var s = 0;
    const natural = ['natural', 'neural', 'enhanced', 'premium', 'wavenet', 'studio', 'journey', 'siri'];
    if (natural.any(n.contains)) s += 100;
    const calm = [
      'aria', 'jenny', 'sonia', 'neerja', 'samantha', 'google uk english female', 'libby', 'natasha',
      'ava', 'emma', 'michelle', 'serena', 'karen', 'moira', 'tessa', 'zira', 'hazel', 'susan', 'heera',
      'veena', 'kate', 'fiona', 'victoria', 'allison', 'female', 'clara', 'nancy', 'joanna', 'salli',
    ];
    if (calm.any(n.contains)) s += 50;
    const harsh = ['male', 'david', 'mark', 'guy', 'ryan', 'daniel', 'george', 'james', 'fred', 'ravi', 'prabhat', 'alex', 'thomas', 'rishi'];
    if (harsh.any((h) => RegExp('\\b$h\\b').hasMatch(n)) && !n.contains('female')) s -= 40;
    const robotic = ['espeak', 'compact', 'whisper', 'bad news', 'bells', 'zarvox', 'trinoids', 'albert', 'cellos', 'organ', 'jester', 'bubbles', 'boing'];
    if (robotic.any(n.contains)) s -= 200;
    final q = (quality ?? '').toLowerCase().trim();
    if (q == 'very high') {
      s += 40;
    } else if (q == 'high') {
      s += 30;
    } else if (q == 'very low') {
      s -= 40;
    } else if (q == 'low') {
      s -= 20;
    }
    if (notInstalled) s -= 150;
    if (android && network) s -= offline ? 300 : 15;
    if (l.startsWith('en-in')) {
      s += 12;
    } else if (l.startsWith('en-gb')) {
      s += 10;
    } else if (l.startsWith('en-us')) {
      s += 8;
    }
    if (n.startsWith('google')) s += 6; // Chrome's Google voices are smoother than the OS default
    return s;
  }

  TtsVoice? get bestVoice => voices.isEmpty ? null : voices.first;

  TtsVoice? get _bestLocalVoice {
    for (final v in voices) {
      if (!v.network && !v.notInstalled) return v;
    }
    return null;
  }

  Future<void> _applyVoice() async {
    final app = _app;
    TtsVoice? chosen;
    if (app?.settings.voiceName != null) {
      for (final v in voices) {
        if (v.name == app!.settings.voiceName && (app.settings.voiceLocale == null || v.locale == app.settings.voiceLocale)) {
          chosen = v;
          break;
        }
      }
    }
    chosen ??= bestVoice;
    voice = chosen;
    final use = _override ?? chosen;
    try {
      if (use != null) await _tts.setVoice(use.asMap);
      await _applyRate();
    } catch (_) {}
  }

  Future<void> _applyRate() async {
    // flutter_tts maps Android's 1.0 to 0.5; the browser uses 1.0 as normal.
    final r = kIsWeb ? speed : speed * 0.5;
    try {
      await _tts.setSpeechRate(r);
    } catch (_) {}
  }

  Future<void> setVoice(TtsVoice? v) async {
    final app = _app;
    if (app == null) return;
    app.updateSettings((s) {
      s.voiceName = v?.name;
      s.voiceLocale = v?.locale;
    });
    _override = null;
    await _applyVoice();
    notifyListeners();
    if (state == SpeakState.playing) _restartCurrent();
  }

  Future<void> setSpeed(double v) async {
    final app = _app;
    if (app == null) return;
    app.updateSettings((s) => s.speed = (v * 20).roundToDouble() / 20);
    await _applyRate();
    notifyListeners();
    if (state == SpeakState.playing) _restartCurrent();
  }

  /// True while a voice sample is being made (a few seconds the first time).
  bool get preparingPreview => _preparing;
  bool _preparing = false;
  int _previews = 0;

  void _setPreparing(bool v) {
    if (_preparing == v) return;
    _preparing = v;
    notifyListeners();
  }

  Future<void> preview() async {
    final mine = ++_previews;
    if (usingNatural) _setPreparing(true);
    await stop();
    if (mine != _previews) return; // a newer tap took over
    const sample = 'Hello, this is how your notes will sound.';
    if (usingNatural) {
      final gen = ++_gen;
      _setPreparing(true);
      final spoken = await natural.speakSample(sample, sid: naturalSpeaker.sid, speed: speed, onStart: () {
        if (gen == _gen) _setPreparing(false);
      });
      if (gen != _gen) return;
      _setPreparing(false);
      if (spoken) return;
    } else {
      _setPreparing(false);
    }
    await _applyVoice();
    try {
      await _tts.speak(sample);
    } catch (_) {}
  }

  /// When the chosen voice needs the network and the device is offline,
  /// use the best on-device voice for now (the saved choice is kept).
  Future<void> _checkOffline() async {
    if (!_android) return;
    final v = voice;
    if (v == null || !v.network) {
      _override = null;
      return;
    }
    final online = await isOnline();
    final local = _bestLocalVoice;
    _override = online || local == null ? null : local;
  }

  // ------------------------------------------------------------ playback
  bool isPlayingFor(String id) => ownerId == id && state != SpeakState.idle;

  /// Start reading [items] from sentence [from].
  Future<void> play(String owner, List<SpeechItem> items, {int from = 0}) async {
    await _halt();
    ownerId = owner;
    _items = items;
    timeline.clear();
    _clock
      ..stop()
      ..reset();
    sentence = from.clamp(0, items.isEmpty ? 0 : items.length - 1);
    _chunk = 0;
    await _checkOffline();
    await _applyVoice();
    _run();
  }

  Future<void> pause() async {
    if (state != SpeakState.playing) return;
    await _halt();
    state = SpeakState.paused;
    notifyListeners();
  }

  Future<void> resume() async {
    if (state != SpeakState.paused) return;
    _chunk = 0; // restart the sentence that was cut off
    _run();
  }

  Future<void> stop() async {
    await _halt();
    state = SpeakState.idle;
    sentence = -1;
    _chunk = 0;
    ownerId = null;
    timeline.clear();
    if (!_disposed) notifyListeners();
  }

  /// Jump to sentence [i] while playing or paused (starts playing).
  Future<void> jumpTo(int i) async {
    if (_items.isEmpty) return;
    await _halt();
    sentence = i.clamp(0, _items.length - 1);
    _chunk = 0;
    _run();
  }

  /// Forward to the next sentence.
  Future<void> next() async {
    if (_items.isEmpty || sentence < 0) return;
    if (sentence + 1 >= _items.length) return;
    await jumpTo(sentence + 1);
  }

  /// Back to the previous sentence.
  Future<void> previous() async {
    if (_items.isEmpty || sentence < 0) return;
    await jumpTo(sentence > 0 ? sentence - 1 : 0);
  }

  /// Step back to the sentence that was playing about [back] ago.
  Future<void> rewind({Duration back = const Duration(seconds: 10)}) async {
    if (_items.isEmpty || sentence < 0) return;
    final target = timeline.rewindTarget(sentence, _clock.elapsed, back: back);
    await jumpTo(target);
  }

  Future<void> _restartCurrent() async {
    await _halt();
    _chunk = 0;
    _run();
  }

  Future<void> _halt() async {
    _gen++;
    _preparing = false;
    _clock.stop();
    _complete();
    try {
      await natural.stop();
    } catch (_) {}
    try {
      await _tts.stop();
    } catch (_) {}
    // The web engine updates its state asynchronously after cancel.
    await Future<void>.delayed(const Duration(milliseconds: 200));
  }

  Future<void> _run() async {
    final gen = ++_gen;
    state = SpeakState.playing;
    _clock.start();
    notifyListeners();
    var naturalFailed = false;
    while (gen == _gen && sentence >= 0 && sentence < _items.length) {
      if (usingNatural && !naturalFailed) {
        final spoken = await _runNatural(gen);
        if (gen != _gen) return;
        if (sentence >= _items.length) break;
        // It could not make this sentence: the system voice reads it.
        naturalFailed = !spoken;
        continue;
      }
      naturalFailed = false;
      final item = _items[sentence];
      if (_chunk == 0) timeline.start(sentence, _clock.elapsed);
      while (gen == _gen && _chunk < item.chunks.length) {
        final text = item.chunks[_chunk];
        var ok = await _speakChunk(text, gen);
        if (gen != _gen) return;
        if (!ok) {
          // A network voice may fail when offline: switch to an on-device one.
          final cur = _override ?? voice;
          final local = _bestLocalVoice;
          if (cur != null && cur.network && local != null && local != cur) {
            _override = local;
            try {
              await _tts.setVoice(local.asMap);
            } catch (_) {}
          } else {
            await Future<void>.delayed(const Duration(milliseconds: 300));
          }
          if (gen != _gen) return;
          ok = await _speakChunk(text, gen);
          if (gen != _gen) return;
        }
        if (ok) {
          _fails = 0;
        } else if (++_fails >= 2 && !usingNatural) {
          // Speech never started twice in a row: stop instead of moving the
          // highlight along in silence, and say why.
          _fails = 0;
          noVoice = _noVoiceText;
          _gen++;
          _clock.stop();
          state = SpeakState.paused;
          notifyListeners();
          return;
        }
        _chunk++;
      }
      if (gen != _gen) return;
      timeline.finish(sentence, _clock.elapsed);
      if (sentence + 1 < _items.length) {
        final newSection = _items[sentence + 1].section != item.section;
        sentence++;
        _chunk = 0;
        notifyListeners();
        if (newSection) {
          await Future<void>.delayed(const Duration(milliseconds: 350));
        }
      } else {
        break;
      }
    }
    if (gen == _gen) {
      _clock.stop();
      state = SpeakState.idle;
      sentence = -1;
      _chunk = 0;
      ownerId = null;
      notifyListeners();
    }
  }

  /// Reads on with the natural voice from the current sentence, moving the
  /// highlight as each is heard. Leaves [sentence] at the first one not read;
  /// false when it failed on it.
  Future<bool> _runNatural(int gen) async {
    final at = [
      for (var i = sentence; i < _items.length; i++)
        if (_items[i].text.trim().isNotEmpty) i,
    ];
    final spoken = await natural.speakAll([for (final i in at) _items[i].text], sid: naturalSpeaker.sid, speed: speed, onSentence: (k) {
      if (gen != _gen) return;
      if (k > 0) timeline.finish(at[k - 1], _clock.elapsed);
      timeline.start(at[k], _clock.elapsed);
      if (sentence != at[k]) {
        sentence = at[k];
        notifyListeners();
      }
    });
    if (gen != _gen) return true;
    if (spoken > 0) timeline.finish(at[spoken - 1], _clock.elapsed);
    sentence = spoken < at.length ? at[spoken] : _items.length;
    _chunk = 0;
    if (sentence < _items.length) notifyListeners();
    return spoken == at.length;
  }

  /// Speaks one chunk and waits for it to finish. Returns false when the
  /// engine never started speaking.
  Future<bool> _speakChunk(String text, int gen) async {
    _started = false;
    final done = Completer<void>();
    _done = done;
    try {
      await _tts.speak(text);
    } catch (_) {
      return false;
    }
    // Generous timeout: about 12 characters per second at normal speed.
    final expected = Duration(milliseconds: (text.length / (12 * speed) * 1000).round() * 2 + 4000);
    var startWait = 0;
    final sw = Stopwatch()..start();
    while (!done.isCompleted && gen == _gen) {
      await Future.any([done.future, Future<void>.delayed(const Duration(milliseconds: 200))]);
      if (!_started && !done.isCompleted) {
        startWait += 200;
        if (startWait > 4000) return false;
      }
      if (sw.elapsed > expected) break;
    }
    return true;
  }

  @override
  void dispose() {
    _disposed = true;
    _gen++;
    try {
      _tts.stop();
    } catch (_) {}
    natural.removeListener(_naturalChanged);
    natural.dispose();
    super.dispose();
  }
}
