import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gate_study/data/content_loader.dart';
import 'package:gate_study/reader/reading_doc.dart';
import 'package:gate_study/screens/reader_screen.dart';
import 'package:gate_study/screens/saved_screen.dart';
import 'package:gate_study/services/saved_store.dart';
import 'package:gate_study/services/tts_service.dart';
import 'package:gate_study/state/app_state.dart';
import 'package:gate_study/theme.dart';
import 'package:gate_study/ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  Future<AppState> setUp(WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final content = await tester.runAsync(ContentLoader.load);
    return AppState(content!, prefs);
  }

  Widget app(AppState state, Widget home) =>
      AppScope(state: state, child: MaterialApp(theme: buildTheme(Brightness.light), home: home));

  testWidgets('reader: highlight a sentence, bookmark a section, keyboard zoom', (tester) async {
    final state = await setUp(tester);
    final topic = state.content.subjects.first.topics.first;
    final doc = ReadingDoc.fromTopic(topic);
    await tester.pumpWidget(app(state, ReaderScreen(topicId: topic.id)));
    await tester.pump();

    // Long-press the first body sentence and save a highlight.
    final firstBody = doc.sentences[1];
    final para = find.byWidgetPredicate((w) => w is Text && w.textSpan != null && w.textSpan!.toPlainText().contains(firstBody.display));
    expect(para, findsWidgets);
    // The serif header is taller now; bring the paragraph into view first.
    await tester.ensureVisible(para.first);
    await tester.pump();
    await tester.longPress(para.first);
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    expect(find.text('Save highlight'), findsOneWidget);
    await tester.tap(find.text('Lavender'));
    await tester.pump();
    await tester.tap(find.text('Save highlight'));
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    final store = SavedStore.instance;
    final mine = store.highlightsFor(topic.id);
    expect(mine.length, 1);
    expect(mine.single.color, 2);
    expect(mine.single.section, 0);

    // Bookmark the first section.
    await tester.ensureVisible(find.byTooltip('Bookmark this section').first);
    await tester.pump();
    await tester.tap(find.byTooltip('Bookmark this section').first);
    await tester.pump();
    expect(store.isBookmarked(topic.id, 0), isTrue);

    // Ctrl+= zooms the whole page.
    expect(state.settings.textScale, 1.0);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.equal);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pump();
    expect(state.settings.textScale, closeTo(1.1, 0.001));

    // Open the read-aloud player: rewind, forward and the time pill are there.
    await tester.tap(find.byTooltip('Read aloud'));
    await tester.pump();
    expect(find.byType(AppBar), findsNothing);
    expect(find.byTooltip('Back 10 seconds'), findsOneWidget);
    expect(find.byTooltip('Forward 10 seconds'), findsOneWidget);
    expect(find.byTooltip('Reading speed'), findsOneWidget);
    // Its back button returns to the notes.
    await tester.tap(find.byTooltip('Back to notes'));
    await tester.pump();
    expect(find.byType(AppBar), findsOneWidget);

    await store.clear();
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 20));
    state.dispose();
  });

  testWidgets('reader: phone in landscape shows the transcript view', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    tester.view.physicalSize = const Size(820, 380);
    tester.view.devicePixelRatio = 1;
    final state = await setUp(tester);
    final topic = state.content.subjects.first.topics.first;
    await tester.pumpWidget(app(state, ReaderScreen(topicId: topic.id)));
    await tester.pump();
    expect(find.byType(AppBar), findsNothing);
    expect(find.byTooltip('Back 10 seconds'), findsOneWidget);
    expect(find.byTooltip('Reading speed'), findsOneWidget);
    expect(find.text('Previous year questions'), findsNothing);

    // Back to portrait: the normal reader returns.
    tester.view.physicalSize = const Size(380, 820);
    await tester.pump();
    expect(find.byType(AppBar), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 20));
    state.dispose();
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('saved screen lists highlights and bookmarks and opens the topic', (tester) async {
    final state = await setUp(tester);
    final topic = state.content.subjects.first.topics.first;
    final doc = ReadingDoc.fromTopic(topic);
    final s = doc.sentences[2];
    final store = SavedStore.instance;
    await tester.pumpWidget(app(state, const SavedScreen()));
    await tester.pump();
    store.addHighlight(
        topicId: topic.id, section: s.section, ordinal: s.ordinal, count: 1, color: 0, text: s.display, anchor: s.display, note: 'remember me');
    store.toggleBookmark(topic.id, 1, topic.sections[1].heading);
    await tester.pump();
    expect(find.text(s.display), findsOneWidget);
    expect(find.text('remember me'), findsOneWidget);
    expect(find.text(topic.sections[1].heading), findsWidgets);
    await tester.tap(find.text(s.display));
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    expect(find.byType(ReaderScreen), findsOneWidget);
    await store.clear();
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 20));
    state.dispose();
  });

  for (final sideways in [false, true]) {
    testWidgets('reader: Show goes to the past questions while reading aloud${sideways ? ', phone sideways' : ''}', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      tester.view.physicalSize = const Size(380, 820);
      tester.view.devicePixelRatio = 1;
      final state = await setUp(tester);
      final topic = state.content.subjects.expand((s) => s.topics).firstWhere((t) => t.pyqs.isNotEmpty);
      state.addReadSeconds(topic.id, state.gateSeconds - 1);
      await tester.pumpWidget(app(state, ReaderScreen(topicId: topic.id)));
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Show'), findsOneWidget);
      // A voice that starts and never finishes its sentence.
      const channel = MethodChannel('flutter_tts');
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (_) async => 1);
      addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, null));
      const items = [
        SpeechItem(['One.'], chars: 4),
        SpeechItem(['Two.'], chars: 4),
      ];
      await tester.runAsync(() => state.tts.play(topic.id, items));
      await tester.pump(const Duration(milliseconds: 50));
      expect(state.tts.state, SpeakState.playing);
      if (sideways) {
        tester.view.physicalSize = const Size(820, 380);
        await tester.pump();
        expect(find.text('Previous year questions'), findsNothing);
      }
      await tester.tap(find.text('Show'));
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 400)));
      for (var i = 0; i < 12; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(state.tts.state, SpeakState.paused);
      final y = tester.getTopLeft(find.text(topic.pyqs.first.pyqLabel).first).dy;
      expect(y, inInclusiveRange(0, tester.view.physicalSize.height));

      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 20));
      state.dispose();
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
      debugDefaultTargetPlatformOverride = null;
    });
  }
}
