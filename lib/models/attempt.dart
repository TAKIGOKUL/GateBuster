import 'content.dart';

/// Why a question went wrong, as tagged by the learner.
enum MistakeTag {
  conceptGap('Concept gap', 'concept gaps'),
  logical('Logical mistake', 'logical mistakes'),
  calculation('Calculation error', 'calculation errors'),
  overAssumption('Over-assumption', 'over-assumptions'),
  misread('Misread the question', 'misreading the question'),
  careless('Careless slip', 'careless slips'),
  guessed('Guessed', 'guesses');

  final String label;
  final String plural;
  const MistakeTag(this.label, this.plural);

  static MistakeTag? byName(String? n) {
    if (n == null) return null;
    for (final t in values) {
      if (t.name == n) return t;
    }
    return null;
  }
}

/// One answered question.
class Attempt {
  final String id; // unique per attempt
  final DateTime at;
  final String questionId;
  final String topicId;
  final String subjectId;
  final String exam;
  final QKind kind;
  final bool correct;
  final String userAnswer;
  final bool revealed; // "Show answer" without answering
  MistakeTag? tag;
  /// Answered after the GATE-pace time for the question ran out (timed sessions).
  bool overTime;

  Attempt({
    required this.id,
    required this.at,
    required this.questionId,
    required this.topicId,
    required this.subjectId,
    required this.exam,
    required this.kind,
    required this.correct,
    required this.userAnswer,
    this.revealed = false,
    this.tag,
    this.overTime = false,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        't': at.millisecondsSinceEpoch,
        'q': questionId,
        'topic': topicId,
        'subj': subjectId,
        'exam': exam,
        'kind': kind.name,
        'ok': correct,
        'ans': userAnswer,
        if (revealed) 'rev': true,
        if (tag != null) 'tag': tag!.name,
        if (overTime) 'ot': true,
      };

  factory Attempt.fromJson(Map<String, dynamic> j) => Attempt(
        id: (j['id'] ?? '${j['t']}-${j['q']}').toString(),
        at: DateTime.fromMillisecondsSinceEpoch((j['t'] as num?)?.toInt() ?? 0),
        questionId: (j['q'] ?? '').toString(),
        topicId: (j['topic'] ?? '').toString(),
        subjectId: (j['subj'] ?? '').toString(),
        exam: (j['exam'] ?? '').toString(),
        kind: j['kind'] == 'pyq' ? QKind.pyq : QKind.practice,
        correct: j['ok'] == true,
        userAnswer: (j['ans'] ?? '').toString(),
        revealed: j['rev'] == true,
        tag: MistakeTag.byName(j['tag'] as String?),
        overTime: j['ot'] == true,
      );
}
