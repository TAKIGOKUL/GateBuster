import 'package:flutter_test/flutter_test.dart';
import 'package:gate_study/data/content_loader.dart';
import 'package:gate_study/main.dart';
import 'package:gate_study/models/attempt.dart';
import 'package:gate_study/models/content.dart';
import 'package:gate_study/screens/reader_screen.dart';
import 'package:gate_study/services/links.dart';
import 'package:gate_study/services/tts_service.dart';
import 'package:gate_study/theme.dart';
import 'package:gate_study/ui.dart';
import 'package:gate_study/state/app_state.dart';
import 'package:gate_study/utils/answer_check.dart';
import 'package:gate_study/utils/stats.dart';
import 'package:gate_study/utils/text_utils.dart';
import 'package:shared_preferences/shared_preferences.dart';

Question _q(QType type, String answer, {List<String> options = const ['a', 'b', 'c', 'd']}) => Question(
      id: 'x',
      kind: QKind.practice,
      type: type,
      q: 'q',
      options: options,
      answer: answer,
      explanation: '',
      topicId: 't',
      subjectId: 's',
      exam: 'CSE',
    );

Attempt _a(DateTime at, bool ok, {MistakeTag? tag, String topic = 't'}) => Attempt(
      id: '${at.microsecondsSinceEpoch}$ok',
      at: at,
      questionId: 'q',
      topicId: topic,
      subjectId: 's',
      exam: 'CSE',
      kind: QKind.practice,
      correct: ok,
      userAnswer: '',
      tag: tag,
    );

void main() {
  group('answer checking', () {
    test('mcq', () {
      expect(isCorrect(_q(QType.mcq, 'B'), selected: {'B'}), isTrue);
      expect(isCorrect(_q(QType.mcq, 'B'), selected: {'A'}), isFalse);
    });
    test('msq needs the exact set', () {
      final q = _q(QType.msq, 'A;C');
      expect(isCorrect(q, selected: {'A', 'C'}), isTrue);
      expect(isCorrect(q, selected: {'A'}), isFalse);
      expect(isCorrect(q, selected: {'A', 'C', 'D'}), isFalse);
    });
    test('nat values and ranges', () {
      expect(natMatches('15', '15'), isTrue);
      expect(natMatches('15', '15.0'), isTrue);
      expect(natMatches('15', '14'), isFalse);
      expect(natMatches('0.24 to 0.26', '0.25'), isTrue);
      expect(natMatches('0.24 to 0.26', '0.26'), isTrue);
      expect(natMatches('0.24 to 0.26', '0.3'), isFalse);
      expect(natMatches('-2 to -1', '-1.5'), isTrue);
      expect(natMatches('7', 'abc'), isFalse);
    });
  });

  group('speech text', () {
    test('code blocks are replaced and markdown stripped', () {
      final s = markdownToSpeech('**Bold** text.\n\n```c\nint x;\n```\n\n- item one');
      expect(s.contains('Here is a code example.'), isTrue);
      expect(s.contains('int x'), isFalse);
      expect(s.contains('**'), isFalse);
      expect(s.contains('Bold text.'), isTrue);
    });
    test('chunks stay short', () {
      final text = List.filled(40, 'This is a sentence that goes on for a while.').join(' ');
      final chunks = chunkForSpeech(text);
      expect(chunks.every((c) => c.length <= 220), isTrue);
      expect(chunks.join(' ').length, greaterThan(text.length - 50));
    });
  });

  test('voice ranking prefers natural, calm English voices', () {
    final names = [
      ('Microsoft David - English (United States)', 'en-US'),
      ('Google UK English Male', 'en-GB'),
      ('Google UK English Female', 'en-GB'),
      ('Microsoft Aria Online (Natural) - English (United States)', 'en-US'),
      ('eSpeak English', 'en'),
    ];
    final ranked = [...names]..sort((a, b) => TtsService.scoreVoice(b.$1, b.$2).compareTo(TtsService.scoreVoice(a.$1, a.$2)));
    expect(ranked.first.$1, contains('Aria'));
    expect(ranked[1].$1, 'Google UK English Female');
    expect(ranked.last.$1, 'eSpeak English');
    expect(TtsService.scoreVoice('en-in-x-ena-local', 'en-IN', quality: 'very high'),
        greaterThan(TtsService.scoreVoice('en-us-x-iol-local', 'en-US', quality: 'normal')));
  });

  test('google AI mode link', () {
    final q = _q(QType.mcq, 'B');
    final url = googleAiModeUrl(q);
    expect(url, startsWith('https://www.google.com/search?udm=50&q='));
    expect(Uri.parse(url).queryParameters['q'], contains('step-by-step approach'));
  });

  group('stats', () {
    test('rising trend', () {
      final d = DateTime(2026, 12, 1, 10);
      final list = [
        _a(d, false), _a(d, false), _a(d, true),
        _a(d.add(const Duration(days: 1)), true), _a(d.add(const Duration(days: 1)), false),
        _a(d.add(const Duration(days: 2)), true), _a(d.add(const Duration(days: 2)), true),
      ];
      final t = accuracyTrend(list);
      expect(t.kind, TrendKind.rising);
      expect(t.changePp, greaterThan(3));
    });
    test('mistake callout', () {
      final d = DateTime(2026, 12, 1);
      final list = [
        for (var i = 0; i < 3; i++) _a(d.add(Duration(minutes: i)), false, tag: MistakeTag.calculation),
        _a(d.add(const Duration(minutes: 9)), false, tag: MistakeTag.logical),
        _a(d.add(const Duration(minutes: 10)), false),
      ];
      expect(mistakeCallout(list), 'Your most common slip lately is calculation errors, 3 of the last 5 mistakes.');
    });
    test('weakest topics need 3 attempts', () {
      final d = DateTime(2026, 12, 1);
      final list = [
        _a(d, false, topic: 'a'), _a(d, false, topic: 'a'), _a(d, true, topic: 'a'),
        _a(d, false, topic: 'b'), _a(d, false, topic: 'b'),
      ];
      final w = weakestTopics(list);
      expect(w.map((e) => e.topicId), ['a']);
    });
  });

  testWidgets('app loads placeholder content and shows home', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final content = await tester.runAsync(ContentLoader.load);
    expect(content!.subjects.map((s) => s.id), containsAll(['pds', 'algo']));
    expect(content.topic('pds-recursion')!.pyqs.length, greaterThanOrEqualTo(2));
    final state = AppState(content, prefs);
    await tester.pumpWidget(GateStudyApp(state: state));
    await tester.pump();
    // Study tab: exam toggle, syllabus bar and the classes of the exam.
    expect(find.text('CSE'), findsWidgets);
    expect(find.text('Programming and Data Structures'), findsWidgets);
    // Subjects are picture cards; opening one lists its topics.
    expect(find.text('Recursion'), findsNothing);
    await tester.ensureVisible(find.text('Programming and Data Structures').first);
    await tester.pump();
    await tester.tap(find.text('Programming and Data Structures').first);
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Recursion'), findsWidgets);
    await tester.pageBack();
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    // The bottom bar is away at the end of the page; scrolling up returns it.
    final mainScroll = find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down).first;
    await tester.drag(mainScroll, const Offset(0, 300));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    // Practice tab: the four start cards, then review and the progress
    // graph on the same page.
    await tester.tap(find.byTooltip('Practice').first);
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Past questions'), findsOneWidget);
    expect(find.text('Timed session'), findsOneWidget);
    expect(find.text('Review'), findsOneWidget);
    expect(find.text('Progress, last 30 days'), findsOneWidget);
    // No separate Home, Syllabus or Progress destinations any more.
    expect(find.text('Home'), findsNothing);
    expect(find.text('Syllabus'), findsNothing);
    // Let the voice loader finish its retries.
    await tester.pump(const Duration(seconds: 20));
    state.dispose();
  });

  testWidgets('reader: timer gate opens PYQs and unlocks after attempts', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final content = await tester.runAsync(ContentLoader.load);
    final state = AppState(content!, prefs);
    final topic = content.topic('pds-recursion')!;
    final next = content.nextTopic(topic.id);
    await tester.pumpWidget(AppScope(
      state: state,
      child: MaterialApp(theme: buildTheme(Brightness.light), home: ReaderScreen(topicId: topic.id)),
    ));
    await tester.pump();
    expect(find.text(topic.sections.first.heading), findsWidgets);
    expect(find.text('Quick check'), findsWidgets);
    expect(find.textContaining('They open after 5 minutes'), findsOneWidget);
    for (var i = 0; i < 301; i++) {
      await tester.pump(const Duration(seconds: 1));
    }
    expect(state.gateOpen(topic.id), isTrue);
    for (final q in topic.pyqs) {
      expect(find.text(q.pyqLabel), findsWidgets);
    }
    Finder nextButton() => next == null
        ? find.widgetWithText(OutlinedButton, 'Last topic of this subject · back to topics')
        : find.ancestor(of: find.text('Next topic: ${next.title}'), matching: find.byWidgetPredicate((w) => w is ButtonStyleButton));
    expect(tester.widget<ButtonStyleButton>(nextButton()).onPressed, isNull);

    // Answer the first PYQ through its dropdown with "Show answer", and tag it.
    final first = topic.pyqs.first;
    await tester.ensureVisible(find.text(first.pyqLabel).first);
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    await tester.tap(find.text(first.pyqLabel).first);
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    final reveal = find.descendant(
      of: find.ancestor(of: find.text(first.pyqLabel).first, matching: find.byType(ExpansionTile)),
      matching: find.widgetWithText(TextButton, 'Show answer'),
    );
    await tester.ensureVisible(reveal);
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    await tester.tap(reveal);
    await tester.pump();
    expect(find.text('What went wrong?'), findsOneWidget);
    await tester.tap(find.text('Concept gap'));
    await tester.pump();
    expect(state.isAttempted(first.id), isTrue);
    expect(state.attempts.last.tag, MistakeTag.conceptGap);
    expect(state.practice.inQueue(first.id), isTrue); // a miss enters spaced repetition

    // The rest are answered elsewhere; the next-topic button unlocks.
    for (final q in topic.pyqs.skip(1)) {
      state.recordAttempt(q, correct: true, userAnswer: q.answer);
    }
    await tester.pump();
    expect(state.pyqsDone(topic), isTrue);
    expect(tester.widget<ButtonStyleButton>(nextButton()).onPressed, isNotNull);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 20));
    state.dispose();
  });
}
