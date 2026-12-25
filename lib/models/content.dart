/// Data model for the study content loaded from assets/content/.
library;

enum QKind { pyq, practice }

enum QType { mcq, msq, nat }

QType _parseType(Object? v) {
  switch ((v ?? 'mcq').toString().toLowerCase().trim()) {
    case 'msq':
      return QType.msq;
    case 'nat':
      return QType.nat;
    default:
      return QType.mcq;
  }
}

/// Small stable hash (FNV-1a, 32 bit) so question ids survive reordering.
String stableHash(String s) {
  var h = 0x811c9dc5;
  for (final c in s.codeUnits) {
    h ^= c;
    h = (h * 0x01000193) & 0xFFFFFFFF;
  }
  return h.toRadixString(36);
}

class Reference {
  final String title;
  final String url;
  const Reference(this.title, this.url);

  factory Reference.fromJson(Map<String, dynamic> j) =>
      Reference((j['title'] ?? j['url'] ?? 'Link').toString(), (j['url'] ?? '').toString());
}

class Section {
  final String heading;
  final String body;
  const Section(this.heading, this.body);

  factory Section.fromJson(Map<String, dynamic> j) =>
      Section((j['heading'] ?? '').toString(), (j['body'] ?? '').toString());
}

class Question {
  final String id;
  final QKind kind;
  final QType type;
  final String q;
  final List<String> options;
  final String answer;
  final String explanation;
  final int? year;
  final int? set;
  final String? source;

  // Back links, filled in by the loader.
  final String topicId;
  final String subjectId;
  final String exam;

  const Question({
    required this.id,
    required this.kind,
    required this.type,
    required this.q,
    required this.options,
    required this.answer,
    required this.explanation,
    required this.topicId,
    required this.subjectId,
    required this.exam,
    this.year,
    this.set,
    this.source,
  });

  factory Question.fromJson(
    Map<String, dynamic> j, {
    required QKind kind,
    required String topicId,
    required String subjectId,
    required String exam,
  }) {
    final q = (j['q'] ?? '').toString();
    final year = _toInt(j['year']);
    final set = _toInt(j['set']);
    final prefix = kind == QKind.pyq ? 'pyq' : 'pr';
    return Question(
      id: '$topicId:$prefix:${year ?? ''}${set != null ? '-$set' : ''}:${stableHash(q)}',
      kind: kind,
      type: _parseType(j['type']),
      q: q,
      options: ((j['options'] as List?) ?? const []).map((e) => e.toString()).toList(),
      answer: (j['answer'] ?? '').toString().trim(),
      explanation: (j['explanation'] ?? '').toString(),
      year: year,
      set: set,
      source: (j['source'] as String?)?.trim(),
      topicId: topicId,
      subjectId: subjectId,
      exam: exam,
    );
  }

  String get typeLabel => switch (type) { QType.mcq => 'MCQ', QType.msq => 'MSQ', QType.nat => 'NAT' };

  /// "GATE 2021 · Set 1 · MCQ"
  String get pyqLabel {
    final parts = <String>[];
    if (year != null) parts.add('GATE $year');
    if (set != null) parts.add('Set $set');
    parts.add(typeLabel);
    return parts.join(' · ');
  }

  /// Correct option letters for MCQ/MSQ.
  Set<String> get answerLetters => answer
      .toUpperCase()
      .split(RegExp(r'[;,\s]+'))
      .where((s) => s.isNotEmpty)
      .toSet();

  /// Human readable correct answer, e.g. "B" or "A, C" or "0.24 to 0.26".
  String get answerDisplay {
    if (type == QType.nat) return answer;
    final l = answerLetters.toList()..sort();
    return l.join(', ');
  }
}

int? _toInt(Object? v) {
  if (v == null) return null;
  if (v is int) return v;
  if (v is num) return v.toInt();
  return int.tryParse(v.toString());
}

class Topic {
  final String id;
  final String title;
  final String summary;
  final List<String> syllabusPoints;
  final List<Section> sections;
  final List<String> keyPoints;
  final List<Reference> references;
  final List<Question> practice;
  final List<Question> pyqs;
  final String subjectId;
  final String exam;

  const Topic({
    required this.id,
    required this.title,
    required this.summary,
    required this.syllabusPoints,
    required this.sections,
    required this.keyPoints,
    required this.references,
    required this.practice,
    required this.pyqs,
    required this.subjectId,
    required this.exam,
  });

  factory Topic.fromJson(Map<String, dynamic> j, {required String subjectId, required String exam}) {
    final id = (j['id'] ?? '').toString();
    List<Map<String, dynamic>> list(String k) =>
        ((j[k] as List?) ?? const []).whereType<Map>().map((e) => e.cast<String, dynamic>()).toList();
    return Topic(
      id: id,
      title: (j['title'] ?? id).toString(),
      summary: (j['summary'] ?? '').toString(),
      syllabusPoints: ((j['syllabusPoints'] as List?) ?? const []).map((e) => e.toString()).toList(),
      sections: list('sections').map(Section.fromJson).toList(),
      keyPoints: ((j['keyPoints'] as List?) ?? const []).map((e) => e.toString()).toList(),
      references: list('references').map(Reference.fromJson).where((r) => r.url.isNotEmpty).toList(),
      practice: list('practice')
          .map((e) => Question.fromJson(e, kind: QKind.practice, topicId: id, subjectId: subjectId, exam: exam))
          .toList(),
      pyqs: list('pyqs')
          .map((e) => Question.fromJson(e, kind: QKind.pyq, topicId: id, subjectId: subjectId, exam: exam))
          .toList(),
      subjectId: subjectId,
      exam: exam,
    );
  }
}

class Subject {
  final String id;
  final String exam;
  final String title;
  final List<Topic> topics;
  const Subject({required this.id, required this.exam, required this.title, required this.topics});
}

class SyllabusSection {
  final String title;
  final String? subjectId;
  final List<String> points;
  /// Further subjects that also cover this section (e.g. DA's DSA section).
  final List<String> alsoSubjectIds;
  const SyllabusSection(this.title, this.subjectId, this.points, [this.alsoSubjectIds = const []]);

  List<String> get allSubjectIds => [?subjectId, ...alsoSubjectIds];
}

class ExamSyllabus {
  final String id;
  final String title;
  final String source;
  final List<SyllabusSection> sections;
  const ExamSyllabus(this.id, this.title, this.source, this.sections);
}

/// Everything loaded from the content folder.
class ContentLibrary {
  final List<Subject> subjects;
  final List<ExamSyllabus> exams;
  final List<String> warnings;

  late final Map<String, Subject> _subjectById = {for (final s in subjects) s.id: s};
  late final Map<String, Topic> _topicById = {
    for (final s in subjects)
      for (final t in s.topics) t.id: t,
  };
  late final Map<String, Question> _questionById = {
    for (final t in _topicById.values)
      for (final q in [...t.pyqs, ...t.practice]) q.id: q,
  };

  ContentLibrary({required this.subjects, required this.exams, this.warnings = const []});

  Subject? subject(String id) => _subjectById[id];
  Topic? topic(String id) => _topicById[id];
  Question? question(String id) => _questionById[id];
  Iterable<Topic> get allTopics => _topicById.values;
  Iterable<Question> get allQuestions => _questionById.values;

  ExamSyllabus? exam(String id) {
    for (final e in exams) {
      if (e.id == id) return e;
    }
    return null;
  }

  /// Exam ids known from the syllabus and the subjects, CSE first.
  List<String> get examIds {
    final ids = <String>[...exams.map((e) => e.id)];
    for (final s in subjects) {
      if (!ids.contains(s.exam)) ids.add(s.exam);
    }
    if (ids.isEmpty) ids.addAll(['CSE', 'DA']);
    return ids;
  }

  String examTitle(String id) {
    final e = exam(id);
    if (e != null) return e.title;
    return switch (id) {
      'CSE' => 'GATE Computer Science and IT',
      'DA' => 'GATE Data Science and AI',
      _ => 'GATE $id',
    };
  }

  /// Subjects for an exam: those tagged with the exam, plus any subject the
  /// exam's syllabus points at, in syllabus order.
  List<Subject> subjectsForExam(String examId) {
    final out = <Subject>[];
    final e = exam(examId);
    if (e != null) {
      for (final sec in e.sections) {
        for (final id in sec.allSubjectIds) {
          final s = subject(id);
          if (s != null && !out.contains(s)) out.add(s);
        }
      }
    }
    for (final s in subjects) {
      if (s.exam == examId && !out.contains(s)) out.add(s);
    }
    return out;
  }

  /// Exams whose subject list includes this subject.
  List<String> examsForSubject(String subjectId) =>
      examIds.where((e) => subjectsForExam(e).any((s) => s.id == subjectId)).toList();

  /// Topic that follows [topicId] inside its subject, if any.
  Topic? nextTopic(String topicId) {
    final t = topic(topicId);
    if (t == null) return null;
    final s = subject(t.subjectId);
    if (s == null) return null;
    final i = s.topics.indexWhere((x) => x.id == topicId);
    if (i < 0 || i + 1 >= s.topics.length) return null;
    return s.topics[i + 1];
  }
}
