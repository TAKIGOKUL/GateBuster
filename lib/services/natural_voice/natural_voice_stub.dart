import 'natural_voice.dart';

/// Web: the voice model is too large to fetch here, so the browser voice is used.
NaturalVoice createNaturalVoice() => _Unsupported();

class _Unsupported extends NaturalVoice {
  _Unsupported() : super.base();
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
