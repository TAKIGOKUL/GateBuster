import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:gate_study/models/attempt.dart';
import 'package:gate_study/models/content.dart';
import 'package:gate_study/screens/session_screen.dart';
import 'package:gate_study/services/links.dart';
import 'package:gate_study/services/tips_service.dart';
import 'package:gate_study/state/app_state.dart';
import 'package:gate_study/theme.dart';
import 'package:gate_study/ui.dart';
import 'package:gate_study/utils/approach_steps.dart';
import 'package:gate_study/utils/flashcards.dart';
import 'package:gate_study/utils/session_plan.dart';
import 'package:gate_study/utils/spaced_repetition.dart';
import 'package:gate_study/widgets/question_card.dart';
import 'package:shared_preferences/shared_preferences.dart';

Question _q(String id, {QKind kind = QKind.practice, String answer = 'B', String topic = 't1', int? year}) => Question(
      id: id,
      kind: kind,
      type: QType.mcq,
      q: 'Question $id?',
      options: const ['one', 'two', 'three', 'four'],
      answer: answer,
      explanation: 'First find the base case. Then count the calls, e.g. with a recurrence. The answer is 3.5 here.',
      topicId: topic,
      subjectId: 's1',
      exam: 'CSE',
      year: year,
    );

ContentLibrary _library({int questions = 6}) {
  final qs = [for (var i = 0; i < questions; i++) _q('q$i', kind: i.isEven ? QKind.pyq : QKind.practice, year: i.isEven ? 2020 + i : null)];
  final topic = Topic(
    id: 't1',
    title: 'Recursion',
    summary: '',
    syllabusPoints: const [],
    sections: const [],
    keyPoints: const ['Every recursive function needs a base case.', 'Activity selection: sort by finish time.'],
    references: const [],
    practice: qs.where((q) => q.kind == QKind.practice).toList(),
    pyqs: qs.where((q) => q.kind == QKind.pyq).toList(),
    subjectId: 's1',
    exam: 'CSE',
  );
  return ContentLibrary(subjects: [Subject(id: 's1', exam: 'CSE', title: 'Programming', topics: [topic])], exams: const []);
}

void main() {
  group('spaced repetition', () {
    final t0 = DateTime(2026, 12, 1, 10);

    test('a miss is due after 1 day, then 3, 7 and 14 days, then graduates', () {
      var it = applyReview(null, id: 'q', correct: false, at: t0)!;
      expect(it.due, DateTime(2026, 12, 2));
      expect(it.isDue(DateTime(2026, 12, 1, 23)), isFalse);
      expect(it.isDue(DateTime(2026, 12, 2, 0, 1)), isTrue);

      var at = DateTime(2026, 12, 2, 9);
      it = applyReview(it, id: 'q', correct: true, at: at)!;
      expect(it.due, DateTime(2026, 12, 5));
      at = DateTime(2026, 12, 5, 9);
      it = applyReview(it, id: 'q', correct: true, at: at)!;
      expect(it.due, DateTime(2026, 12, 12));
      at = DateTime(2026, 12, 12, 9);
      it = applyReview(it, id: 'q', correct: true, at: at)!;
      expect(it.due, DateTime(2026, 12, 26));
      expect(applyReview(it, id: 'q', correct: true, at: DateTime(2026, 12, 26, 9)), isNull);
    });

    test('a wrong review resets to 1 day; early correct answers do not count', () {
      var it = applyReview(null, id: 'q', correct: false, at: t0)!;
      it = applyReview(it, id: 'q', correct: true, at: DateTime(2026, 12, 2, 8))!; // due 5th
      final early = applyReview(it, id: 'q', correct: true, at: DateTime(2026, 12, 3));
      expect(identical(early, it), isTrue);
      it = applyReview(it, id: 'q', correct: false, at: DateTime(2026, 12, 3, 20))!;
      expect(it.stage, 0);
      expect(it.due, DateTime(2026, 12, 4));
      expect(it.lapses, 2);
    });

    test('a correct answer never adds an item', () {
      expect(applyReview(null, id: 'q', correct: true, at: t0), isNull);
    });

    test('json round trip', () {
      final it = applyReview(null, id: 'kp:t:1', correct: false, at: t0)!;
      final back = ReviewItem.fromJson(it.toJson());
      expect(back.id, it.id);
      expect(back.due, it.due);
      expect(back.stage, 0);
    });
  });

  group('GATE pace', () {
    test('about 2:46 per question; 20 q ≈ 55 min, 25 q ≈ 69 min', () {
      expect(GatePace.perQuestionSeconds, 166);
      expect(formatClock(Duration(seconds: GatePace.perQuestionSeconds)), '2:46');
      expect(GatePace.sessionLength(20).inMinutes, 55);
      expect(GatePace.sessionLength(25).inMinutes, 69);
      expect(GatePace.sessionLength(65).inMinutes, 180);
      expect(formatClock(GatePace.sessionLength(25)), '1:09:14');
    });

    test('question clock turns over time and counts up; answering freezes it', () {
      final c = QuestionClock();
      c.tick(100);
      expect(c.overTime, isFalse);
      expect(c.displaySeconds, 66);
      expect(c.ringValue, closeTo(1 - 100 / 166, 1e-9));
      c.tick(66);
      expect(c.overTime, isTrue);
      expect(c.displaySeconds, 0);
      c.tick(10);
      expect(c.displaySeconds, 10);
      c.frozen = true;
      c.tick(30);
      expect(c.elapsedSeconds, 176);
    });
  });

  test('session plan puts due reviews in, has no duplicates and keeps the count', () {
    final pool = [for (var i = 0; i < 40; i++) _q('q$i', kind: i.isEven ? QKind.pyq : QKind.practice)];
    final due = {'q3', 'q7', 'q11'};
    final plan = planSession(pool: pool, count: 25, dueIds: due, lastResult: const {}, random: math.Random(1));
    expect(plan.length, 25);
    expect(plan.map((q) => q.id).toSet().length, 25);
    expect(plan.map((q) => q.id).toSet().containsAll(due), isTrue);
    final small = planSession(pool: pool.take(5).toList(), count: 20, dueIds: const {}, lastResult: const {});
    expect(small.length, 5);
  });

  test('key point prompts come from the first clause', () {
    expect(keyPointPrompt('Activity selection: sort by finish time and keep picking.'), 'Activity selection: …');
    expect(keyPointPrompt('A static local variable is initialised only once and keeps its value.'), 'A static local variable is …');
    expect(keyPointPrompt('C always passes arguments by value; use pointers to change the caller.'), 'C always passes arguments by value; …');
    expect(keyPointPrompt('With lower bounds, use (i − Lr) and (j − Lc) in place of i and j.'), 'With lower bounds, …');
  });

  test('sentences and approach steps', () {
    expect(splitSentences('Use e.g. a heap. It costs 3.5 units. Done!'), ['Use e.g. a heap.', 'It costs 3.5 units.', 'Done!']);
    expect(approachSteps('1. Find n.\n2. Count calls.\n3. Add one.'), ['Find n.', 'Count calls.', 'Add one.']);
    expect(approachSteps(_q('x').explanation), [
      'First find the base case.',
      'Then count the calls, e.g. with a recurrence. The answer is 3.5 here.',
    ]);
    expect(shortExplanation('One. Two. Three.', maxChars: 8), 'One.');
  });

  test('google AI mode asks for the answer, then a reusable approach', () {
    final url = googleAiModeUrl(_q('x', kind: QKind.pyq, year: 2024));
    expect(url, startsWith('https://www.google.com/search?udm=50&q='));
    final q = Uri.parse(url).queryParameters['q']!;
    expect(q, startsWith('GATE 2024 question: Question x?'));
    expect(q, contains('Options: (A) one'));
    expect(q, contains('First give the correct answer. Then explain the general step-by-step approach for this type of problem'));
    expect(q, contains('numbers or variables change, and the common traps.'));
  });

  test('attempt keeps the over-time flag', () {
    final a = Attempt(
      id: '1',
      at: DateTime(2026),
      questionId: 'q',
      topicId: 't',
      subjectId: 's',
      exam: 'CSE',
      kind: QKind.pyq,
      correct: false,
      userAnswer: 'A',
      overTime: true,
    );
    expect(Attempt.fromJson(a.toJson()).overTime, isTrue);
    expect(Attempt.fromJson({...a.toJson()}..remove('ot')).overTime, isFalse);
  });

  test('tips rotate and credit the topper', () {
    TipsService.debugSetTips(const [
      Tip(text: 'Solve PYQs twice.', who: 'A. Kumar', rank: 'AIR 18', paper: 'CS', year: 2026, source: 'https://example.org/a'),
      Tip(text: 'Revise formulas daily.'),
    ]);
    final a = TipsService.next()!;
    final b = TipsService.next()!;
    expect(a.text, 'Solve PYQs twice.');
    expect(a.credit, 'A. Kumar, AIR 18, GATE CS 2026');
    expect(a.hasSource, isTrue);
    expect(b.credit, isEmpty);
    expect(TipsService.next()!.text, a.text);
  });

  group('practice store', () {
    test('wrong answers enter the review queue, flashcard results feed it, reset clears it', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final lib = _library();
      final app = AppState(lib, prefs);
      final store = app.practice;
      app.recordAttempt(lib.question('q0')!, correct: false, userAnswer: 'A');
      app.recordAttempt(lib.question('q1')!, correct: true, userAnswer: 'B');
      expect(store.inQueue('q0'), isTrue);
      expect(store.inQueue('q1'), isFalse);
      expect(store.dueQuestions(), isEmpty);
      final tomorrow = DateTime.now().add(const Duration(days: 1, hours: 1));
      expect(store.dueQuestions(now: tomorrow).map((q) => q.id), ['q0']);
      expect(store.dueQuestions(topicId: 'other', now: tomorrow), isEmpty);

      final kp = keyPointCards(lib.topic('t1')!).first.id;
      store.recordCardResult(kp, correct: false);
      expect(store.dueCardIds(tomorrow), [kp]);
      store.setMastered(kp, true);
      expect(store.isMastered(kp), isTrue);

      await store.saveNow();
      final again = AppState(lib, prefs).practice;
      expect(again.inQueue('q0'), isTrue);
      expect(again.isMastered(kp), isTrue);

      await app.resetProgress();
      expect(store.queue, isEmpty);
      expect(store.isMastered(kp), isFalse);
    });
  });

  testWidgets('timed session: ring runs down from 2:46, flags over time, records it', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final lib = _library(questions: 2);
    final app = AppState(lib, prefs);
    await tester.pumpWidget(AppScope(
      state: app,
      child: MaterialApp(theme: buildTheme(Brightness.light), home: const SessionScreen(questionIds: ['q0', 'q1'])),
    ));
    await tester.pump();
    expect(find.text('2:46'), findsOneWidget);
    expect(find.text('Question 1 of 2'), findsOneWidget);
    for (var i = 0; i < 170; i++) {
      await tester.pump(const Duration(seconds: 1));
    }
    expect(find.text('Over time'), findsOneWidget);
    expect(find.text('+0:04'), findsOneWidget);

    // Picking an option submits it: there is no Check button.
    expect(find.widgetWithText(FilledButton, 'Check'), findsNothing);
    await tester.tap(find.text('two').first);
    await tester.pump();
    expect(app.attempts.single.overTime, isTrue);
    expect(app.attempts.single.correct, isTrue);

    await tester.tap(find.widgetWithText(OutlinedButton, 'Finish').first);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Finish').last);
    await tester.pumpAndSettle();
    expect(find.text('Session complete'), findsOneWidget);
    expect(find.text('1 of 2'), findsOneWidget); // over-time count
    expect(app.practice.sessions.single.correct, 1);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 2));
  });

  testWidgets('a question with several right options waits for Check', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final app = AppState(_library(), await SharedPreferences.getInstance());
    const q = Question(
      id: 'm1',
      kind: QKind.practice,
      type: QType.msq,
      q: 'Pick two',
      options: ['one', 'two', 'three'],
      answer: 'A,B',
      explanation: '',
      topicId: 't1',
      subjectId: 's1',
      exam: 'CSE',
    );
    await tester.pumpWidget(AppScope(
      state: app,
      child: MaterialApp(
        theme: buildTheme(Brightness.light),
        home: const Scaffold(body: SingleChildScrollView(child: QuestionCard(question: q))),
      ),
    ));
    await tester.tap(find.text('one'));
    await tester.pump();
    await tester.tap(find.text('two'));
    await tester.pump();
    expect(app.attempts, isEmpty);
    await tester.tap(find.widgetWithText(FilledButton, 'Check'));
    await tester.pump();
    expect(app.attempts.single.correct, isTrue);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 2));
  });
}
