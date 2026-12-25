import '../models/content.dart';
import 'approach_steps.dart';

enum CardKind { keyPoint, question }

/// One flashcard. Key-point cards come from a topic's keyPoints; question
/// cards from questions that were missed.
class Flashcard {
  final String id; // "kp:<topic>:<hash>" or the question id
  final CardKind kind;
  final String topicId;
  final String subjectId;
  final String topicTitle;
  final String front; // markdown
  final String back; // markdown
  final String? questionId;
  /// Question cards: the options shown under the question, and which are right.
  final List<String> options;
  final Set<String> answerLetters;
  final String? questionType; // 'MCQ', 'MSQ' or 'NAT'

  const Flashcard({
    required this.id,
    required this.kind,
    required this.topicId,
    required this.subjectId,
    required this.topicTitle,
    required this.front,
    required this.back,
    this.questionId,
    this.options = const [],
    this.answerLetters = const {},
    this.questionType,
  });
}

String keyPointCardId(String topicId, String point) => 'kp:$topicId:${stableHash(point)}';

const _verbs = [
  ' is ', ' are ', ' has ', ' have ', ' needs ', ' need ', ' uses ', ' use ', ' gives ', ' give ', ' runs ', ' run ',
  ' means ', ' does ', ' can ', ' cannot ', ' moves ', ' equals ', ' counts ', ' takes ', ' stores ', ' holds ',
  ' returns ', ' keeps ', ' always ', ' never ', ' requires ', ' works ', ' finds ', ' must ', ' should ',
];

/// A recall prompt for a key point, from its first clause:
/// "Activity selection: sort by …" → "Activity selection: …"
/// "A static local variable is initialised once …" → "A static local variable is …"
/// "C passes by value; use pointers …" → "C passes by value; …"
String keyPointPrompt(String point) {
  final p = point.trim();
  if (p.isEmpty) return p;
  final colon = p.indexOf(':');
  if (colon > 2 && colon <= 45 && colon < p.length - 8) return '${p.substring(0, colon + 1)} …';

  // The earliest of: a verb after the subject, a semicolon, a comma.
  var cut = -1;
  for (final v in _verbs) {
    final i = p.indexOf(v);
    if (i >= 3 && i <= 55) {
      final end = i + v.length - 1;
      if (end < p.length - 6 && (cut < 0 || end < cut)) cut = end;
    }
  }
  for (final sep in [';', ',', ' — ', ' – ']) {
    final i = p.indexOf(sep);
    if (i >= 8 && i < p.length * 0.7) {
      final end = i + sep.trimRight().length;
      if (cut < 0 || end < cut) cut = end;
    }
  }
  if (cut > 0) return '${p.substring(0, cut).trimRight()} …';

  final words = p.split(RegExp(r'\s+'));
  if (words.length > 7) return '${words.take(5).join(' ')} …';
  return p;
}

List<Flashcard> keyPointCards(Topic t) => [
      for (final k in t.keyPoints)
        if (k.trim().isNotEmpty)
          Flashcard(
            id: keyPointCardId(t.id, k),
            kind: CardKind.keyPoint,
            topicId: t.id,
            subjectId: t.subjectId,
            topicTitle: t.title,
            front: keyPointPrompt(k),
            back: k.trim(),
          ),
    ];

/// What shows once the answer is revealed. The options stay on the card with
/// the right ones marked, so this is the answer line plus a short explanation.
String questionCardBack(Question q, {int maxChars = 320}) {
  final b = StringBuffer('**Answer: ${q.answerDisplay}**');
  final ex = shortExplanation(q.explanation, maxChars: maxChars);
  if (ex.isNotEmpty) b.write('\n\n$ex');
  return b.toString();
}

Flashcard questionCard(Question q, Topic? t) => Flashcard(
      id: q.id,
      kind: CardKind.question,
      topicId: q.topicId,
      subjectId: q.subjectId,
      topicTitle: t?.title ?? q.topicId,
      front: q.q,
      back: questionCardBack(q),
      questionId: q.id,
      options: q.type == QType.nat ? const [] : q.options,
      answerLetters: q.type == QType.nat ? const {} : q.answerLetters,
      questionType: q.typeLabel,
    );
