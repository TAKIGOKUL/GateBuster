import 'package:flutter_test/flutter_test.dart';
import 'package:gate_study/data/content_loader.dart';
import 'package:gate_study/services/tts_service.dart';
import 'package:gate_study/state/app_state.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('read-aloud stops and explains when no voice ever speaks', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final content = await tester.runAsync(ContentLoader.load);
    final state = AppState(content!, prefs);
    final tts = state.tts;
    await tester.runAsync(() async {
      await tts.play('t', const [
        SpeechItem(['First sentence.'], chars: 15),
        SpeechItem(['Second sentence.'], chars: 16),
        SpeechItem(['Third sentence.'], chars: 15),
      ]);
      for (var i = 0; i < 60 && tts.noVoice == null; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 500));
      }
    });
    expect(tts.noVoice, isNotNull);
    expect(tts.state, isNot(SpeakState.playing));
    expect(tts.sentence, lessThan(2), reason: 'the highlight should not run on in silence');
    await tester.pump(const Duration(seconds: 30));
  }, timeout: const Timeout(Duration(seconds: 90)));
}
