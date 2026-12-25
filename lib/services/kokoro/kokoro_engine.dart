import 'package:flutter/foundation.dart';

import 'kokoro_engine_stub.dart' if (dart.library.io) 'kokoro_engine_io.dart' as impl;

/// A Kokoro voice inside the sherpa-onnx "kokoro-int8-en-v0_19" model.
/// [sid] is the speaker id in the model's voices.bin.
class KokoroVoice {
  final String id;
  final String name;
  final String accent;
  final int sid;
  const KokoroVoice(this.id, this.name, this.accent, this.sid);
}

/// Female voices only: the user asked for a soft female voice.
const kokoroVoices = <KokoroVoice>[
  KokoroVoice('af_bella', 'Bella', 'US', 1),
  KokoroVoice('af_nicole', 'Nicole', 'US', 2),
  KokoroVoice('af_sarah', 'Sarah', 'US', 3),
  KokoroVoice('af_sky', 'Sky', 'US', 4),
  KokoroVoice('bf_emma', 'Emma', 'UK', 7),
  KokoroVoice('bf_isabella', 'Isabella', 'UK', 8),
];

KokoroVoice kokoroVoiceById(String? id) =>
    kokoroVoices.firstWhere((v) => v.id == id, orElse: () => kokoroVoices.first);

enum KokoroState { unsupported, missing, downloading, ready, failed }

/// Kokoro text to speech that runs on the phone itself (Android only).
/// The model (about 100 MB) is downloaded once from the sherpa-onnx releases
/// on GitHub and kept in the app's private storage.
abstract class KokoroEngine extends ChangeNotifier {
  factory KokoroEngine() => impl.createKokoroEngine();
  KokoroEngine.base();

  KokoroState get state;

  /// Download progress 0..1 while [state] is downloading.
  double get progress;

  /// Last error, in plain words, when [state] is failed.
  String? get error;

  /// Approximate download size, for the button label.
  static const downloadMb = 103;

  bool get supported => state != KokoroState.unsupported;
  bool get ready => state == KokoroState.ready;

  /// True while the download waits for a connection (it resumes by itself).
  bool get waitingForNetwork => false;

  /// Checks whether the model is already on the device.
  Future<void> init();

  Future<void> download();

  Future<void> cancelDownload();

  Future<void> deleteModel();

  /// Speaks [text] and completes when the audio has finished playing, or
  /// returns false if it could not be spoken. [upcoming] is generated in the
  /// background so the next sentence starts without a gap. [onStart] runs
  /// when the audio is ready to play. A [sample] is kept on the device, so the
  /// same voice and speed play at once the next time.
  Future<bool> speak(String text, {required int sid, double speed = 1.0, String? upcoming, bool sample = false, void Function()? onStart});

  Future<void> stop();
}
