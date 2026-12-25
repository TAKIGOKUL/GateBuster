import 'package:flutter_test/flutter_test.dart';
import 'package:gate_study/models/content.dart';
import 'package:gate_study/reader/reading_doc.dart';
import 'package:gate_study/reader/reflow_zoom.dart';
import 'package:gate_study/services/tts_service.dart';
import 'package:gate_study/ui.dart';
import 'package:gate_study/utils/sentences.dart';

Topic _topic(List<Section> sections) => Topic.fromJson(
      {
        'id': 't1',
        'title': 'Topic',
        'sections': [for (final s in sections) {'heading': s.heading, 'body': s.body}],
      },
      subjectId: 's',
      exam: 'CSE',
    );

void main() {
  group('sentence splitter', () {
    test('splits plain sentences and keeps offsets', () {
      const t = 'A stack is LIFO. A queue is FIFO! Is a deque both? Yes.';
      final r = splitSentences(t);
      expect([for (final (s, e) in r) t.substring(s, e)],
          ['A stack is LIFO.', 'A queue is FIFO!', 'Is a deque both?', 'Yes.']);
    });

    test('does not split on e.g., i.e. or other abbreviations', () {
      expect(sentencesOf('Use a graph search, e.g. BFS or DFS. Then stop.'),
          ['Use a graph search, e.g. BFS or DFS.', 'Then stop.']);
      expect(sentencesOf('Pick the smaller one, i.e. Kruskal here. Done.'),
          ['Pick the smaller one, i.e. Kruskal here.', 'Done.']);
      expect(sentencesOf('It is approx. ten steps vs. twelve. Next.'), ['It is approx. ten steps vs. twelve.', 'Next.']);
      expect(sentencesOf('See (e.g. Dijkstra) above. Fine.'), ['See (e.g. Dijkstra) above.', 'Fine.']);
    });

    test('keeps decimals and big-O together', () {
      expect(sentencesOf('The load factor is 0.75 here. Merge sort is O(n log n). It is stable.'),
          ['The load factor is 0.75 here.', 'Merge sort is O(n log n).', 'It is stable.']);
      expect(sentencesOf('Runs in Θ(n²). 7 / 2 is 3.'), ['Runs in Θ(n²).', '7 / 2 is 3.']);
      expect(sentencesOf('Ends with O(n log n).'), ['Ends with O(n log n).']);
    });

    test('lower-case continuation, factorials and ellipses stay in one sentence', () {
      expect(sentencesOf('So 5! = 120 and n! grows fast. Next one.'), ['So 5! = 120 and n! grows fast.', 'Next one.']);
      expect(sentencesOf('Wait... then it loops. Done.'), ['Wait... then it loops.', 'Done.']);
    });

    test('closing quotes and brackets belong to the sentence', () {
      expect(sentencesOf('He said "stop." Then left. (It was late.) Fine.'),
          ['He said "stop."', 'Then left.', '(It was late.)', 'Fine.']);
    });

    test('line breaks end sentences; no punctuation is fine; trims spaces', () {
      expect(sentencesOf('  first line\nsecond line  '), ['first line', 'second line']);
      expect(sentencesOf(''), isEmpty);
      expect(sentencesOf('   '), isEmpty);
    });
  });

  group('rewind 10 seconds', () {
    SpeechTimeline timeline() => SpeechTimeline(estimate: (_) => const Duration(seconds: 3));

    test('finds the sentence that was playing about 10 s earlier', () {
      final tl = timeline();
      // 0: 0–4 s, 1: 4–9 s, 2: 9–12 s, 3: started at 12 s.
      tl.start(0, Duration.zero);
      tl.finish(0, const Duration(seconds: 4));
      tl.start(1, const Duration(seconds: 4));
      tl.finish(1, const Duration(seconds: 9));
      tl.start(2, const Duration(seconds: 9));
      tl.finish(2, const Duration(seconds: 12));
      tl.start(3, const Duration(seconds: 12));
      // At 15 s, 10 s earlier (5 s) sentence 1 was playing.
      expect(tl.rewindTarget(3, const Duration(seconds: 15)), 1);
      // At 13 s, 10 s earlier (3 s) sentence 0 was playing.
      expect(tl.rewindTarget(3, const Duration(seconds: 13)), 0);
      // At 20 s, 10 s earlier (10 s) sentence 2 was playing.
      expect(tl.rewindTarget(3, const Duration(seconds: 20)), 2);
    });

    test('a long sentence restarts itself; the start clamps at 0', () {
      final tl = timeline();
      tl.start(0, Duration.zero);
      tl.finish(0, const Duration(seconds: 2));
      tl.start(1, const Duration(seconds: 2));
      expect(tl.rewindTarget(1, const Duration(seconds: 14)), 1);
      expect(tl.rewindTarget(1, const Duration(seconds: 3)), 0);
    });

    test('pressing again right after a rewind goes further back', () {
      final tl = timeline();
      for (var i = 0; i < 6; i++) {
        tl.start(i, Duration(seconds: i * 4));
        tl.finish(i, Duration(seconds: i * 4 + 4));
      }
      tl.start(6, const Duration(seconds: 24));
      final first = tl.rewindTarget(6, const Duration(seconds: 25)); // 1 s in
      expect(first, 3); // 1 s + 4 + 4 + 4 >= 10 s
      // Jumping back to [first] restarts it on the playback clock.
      tl.start(first, const Duration(seconds: 25));
      final second = tl.rewindTarget(first, const Duration(seconds: 25, milliseconds: 500));
      expect(second, lessThan(first));
      expect(second, first - 3);
    });

    test('sentences never heard use the estimate', () {
      final tl = SpeechTimeline(estimate: (_) => const Duration(seconds: 2));
      tl.start(10, Duration.zero); // jumped straight to sentence 10
      expect(tl.rewindTarget(10, const Duration(seconds: 1)), 5); // 1 + 2*5 >= 10
    });

    test('speech estimate grows with length and shrinks with speed', () {
      expect(estimateSpeech(140, 1.0), greaterThan(estimateSpeech(70, 1.0)));
      expect(estimateSpeech(140, 2.0), lessThan(estimateSpeech(140, 1.0)));
    });
  });

  group('reading document', () {
    test('blocks and sentences from markdown', () {
      final doc = ReadingDoc.fromTopic(_topic(const [
        Section('Stacks', 'A **stack** is LIFO. Push adds, e.g. push(3).\n\n- first item\n- second item. More.\n\n'
            '```c\nint x;\n```\n\n| Op | Cost |\n|---|---|\n| push | O(1) |'),
        Section('Queues', 'A queue is FIFO.'),
      ]));
      expect(doc.sections.length, 2);
      final texts = doc.sentences.map((s) => s.display).toList();
      expect(texts, [
        'Stacks',
        'A stack is LIFO.',
        'Push adds, e.g. push(3).',
        'first item',
        'second item.',
        'More.',
        'Code example',
        'Op, Cost',
        'push, O(1)',
        'Queues',
        'A queue is FIFO.',
      ]);
      expect(doc.sections[1].firstSentence, 9);
      expect(doc.sentences[10].ordinal, 1);
      final para = doc.blocks[1] as TextBlock;
      expect(para.runs.any((r) => r.bold && r.text == 'stack'), isTrue);
      expect(doc.blocks.whereType<CodeBlock>().single.code, 'int x;');
      expect(doc.sentences[6].chunks.single, 'Here is a code example.');
      expect(doc.sentences[3].chunks.single, 'first item.');
    });

    test('saved sentences are found again after edits', () {
      final doc = ReadingDoc.fromTopic(_topic(const [
        Section('One', 'New first sentence. Alpha beta. Gamma.'),
      ]));
      // Saved at its current place -> found there.
      expect(doc.locate(0, 2, 'Alpha beta.'), doc.sentenceAt(0, 2));
      // Saved at ordinal 1 before a sentence was inserted -> found by text.
      expect(doc.locate(0, 1, 'Gamma.'), doc.sentenceAt(0, 3));
      expect(doc.locate(0, 1, 'Not there'), isNull);
    });
  });

  testWidgets('ReflowZoom scales the whole child and reflows its width', (tester) async {
    await tester.pumpWidget(const Directionality(
      textDirection: TextDirection.ltr,
      child: Align(
        alignment: Alignment.topLeft,
        child: SizedBox(
          width: 400,
          child: ReflowZoom(scale: 2, child: SizedBox(key: ValueKey('c'), height: 50)),
        ),
      ),
    ));
    final child = tester.renderObject<RenderBox>(find.byKey(const ValueKey('c')));
    expect(child.size, const Size(200, 50)); // laid out at width / scale
    final zoom = tester.renderObject<RenderBox>(find.byType(ReflowZoom));
    expect(zoom.size, const Size(400, 100)); // painted twice as large
    expect(child.localToGlobal(const Offset(100, 25)), const Offset(200, 50));
  });

  test('Android voice ranking prefers high quality, installed, on-device voices', () {
    final local = TtsService.scoreVoice('en-gb-x-gba-local', 'en-GB', quality: 'very high', android: true);
    final network = TtsService.scoreVoice('en-gb-x-gbb-network', 'en-GB', quality: 'very high', network: true, android: true);
    final offlineNet = TtsService.scoreVoice('en-gb-x-gbb-network', 'en-GB',
        quality: 'very high', network: true, android: true, offline: true);
    final missing = TtsService.scoreVoice('en-gb-x-gbc-local', 'en-GB', quality: 'very high', notInstalled: true, android: true);
    final normal = TtsService.scoreVoice('en-gb-x-gbd-local', 'en-GB', quality: 'normal', android: true);
    expect(local, greaterThan(network));
    expect(network, greaterThan(offlineNet));
    expect(local, greaterThan(missing));
    expect(local, greaterThan(normal));
    expect(normal, greaterThan(offlineNet));
  });
}
