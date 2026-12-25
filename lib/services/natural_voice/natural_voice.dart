import 'package:flutter/foundation.dart';

import 'natural_voice_stub.dart' if (dart.library.io) 'natural_voice_io.dart' as impl;

/// A voice inside the Supertonic 3 model. [sid] is its speaker id there.
class NaturalSpeaker {
  final String id;
  final String name;
  final int sid;
  const NaturalSpeaker(this.id, this.name, this.sid);
}

/// Female voices only: the user asked for soft female voices.
const naturalSpeakers = <NaturalSpeaker>[
  NaturalSpeaker('f1', 'Voice 1', 0),
  NaturalSpeaker('f2', 'Voice 2', 1),
  NaturalSpeaker('f4', 'Voice 4', 3),
  NaturalSpeaker('f5', 'Voice 5', 4),
];

NaturalSpeaker naturalSpeakerById(String? id) =>
    naturalSpeakers.firstWhere((v) => v.id == id, orElse: () => naturalSpeakers.first);

enum NaturalVoiceState { unsupported, missing, downloading, ready, failed }

/// Natural text to speech (Supertonic 3) that runs on the phone itself (Android only).
/// The model (about 130 MB) is downloaded once from the sherpa-onnx releases
/// on GitHub and kept in the app's private storage.
abstract class NaturalVoice extends ChangeNotifier {
  factory NaturalVoice() => impl.createNaturalVoice();
  NaturalVoice.base();

  NaturalVoiceState get state;

  /// Download progress 0..1 while [state] is downloading.
  double get progress;

  /// True while the download waits for a connection (it resumes by itself).
  bool get waitingForNetwork => false;

  /// Last error, in plain words, when [state] is failed.
  String? get error;

  /// Approximate download size, for the button label.
  static const downloadMb = 129;

  bool get supported => state != NaturalVoiceState.unsupported;
  bool get ready => state == NaturalVoiceState.ready;

  /// Checks whether the model is already on the device.
  Future<void> init();

  Future<void> download();

  Future<void> cancelDownload();

  Future<void> deleteModel();

  /// How many sentences are made ready beyond the one being heard.
  static const readAhead = 5;

  /// Speaks [texts] one after another without gaps, each a whole sentence.
  /// [onSentence] runs as each one starts to be heard. Completes with how many
  /// were spoken: fewer than [texts] means the next one could not be made.
  Future<int> speakAll(List<String> texts, {required int sid, double speed = 1.0, void Function(int index)? onSentence});

  /// Speaks a short voice sample. It is kept on the device, so the same voice
  /// and speed play at once the next time. False if it could not be spoken.
  Future<bool> speakSample(String text, {required int sid, double speed = 1.0, void Function()? onStart});

  Future<void> stop();

  /// Loads the model in the background so the first sentence starts quickly.
  /// Does nothing when the voice isn't on the device or is already loaded.
  Future<void> warmUp();
}
