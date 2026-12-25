import 'kokoro_engine.dart';

/// Web: Kokoro's model is too large to fetch here, so the browser voice is used.
KokoroEngine createKokoroEngine() => _Unsupported();

class _Unsupported extends KokoroEngine {
  _Unsupported() : super.base();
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
  Future<bool> speak(String text, {required int sid, double speed = 1.0, String? upcoming, bool sample = false, void Function()? onStart}) async => false;
  @override
  Future<void> stop() async {}
}
