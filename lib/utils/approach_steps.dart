import 'text_utils.dart';

final _abbrev = RegExp(r'(?:\b(?:e\.g|i\.e|etc|vs|cf|approx|resp|Fig|Eq|No|Dr|Mr|Ms)|\b[A-Za-z])\.$');

/// Splits plain text into sentences without breaking "e.g.", "i.e.",
/// decimals (3.14), "O(n log n)." inside a sentence or single initials.
List<String> splitSentences(String text) {
  final t = text.replaceAll(RegExp(r'\s+'), ' ').trim();
  if (t.isEmpty) return const [];
  final out = <String>[];
  var start = 0;
  for (var i = 0; i < t.length; i++) {
    final ch = t[i];
    if (ch != '.' && ch != '?' && ch != '!') continue;
    final nextIsEnd = i + 1 >= t.length;
    if (!nextIsEnd && t[i + 1] != ' ') continue; // 3.14, a.b
    if (ch == '.') {
      final head = t.substring(start, i + 1);
      if (_abbrev.hasMatch(head)) continue;
      // A lower-case word after the dot usually means the sentence goes on.
      if (!nextIsEnd && i + 2 < t.length && RegExp(r'[a-z]').hasMatch(t[i + 2])) continue;
    }
    final s = t.substring(start, i + 1).trim();
    if (s.isNotEmpty) out.add(s);
    start = i + 1;
  }
  final tail = t.substring(start).trim();
  if (tail.isNotEmpty) out.add(tail);
  return out;
}

/// The steps of an explanation: its numbered or bulleted lines when it has
/// them, otherwise its sentences (short ones merged into the step before).
List<String> approachSteps(String explanation) {
  final lines = explanation.split('\n').map((l) => l.trim()).where((l) => l.isNotEmpty).toList();
  final listLine = RegExp(r'^(?:\d+[.)]|[-*•]|Step\s+\d+[:.)]?)\s+', caseSensitive: false);
  final listed = lines.where(listLine.hasMatch).toList();
  if (listed.length >= 2) {
    return [for (final l in listed) markdownToPlain(l.replaceFirst(listLine, '')).trim()].where((s) => s.isNotEmpty).toList();
  }
  final sentences = splitSentences(markdownToPlain(explanation));
  final steps = <String>[];
  for (final s in sentences) {
    if (steps.isNotEmpty && s.length < 28) {
      steps[steps.length - 1] = '${steps.last} $s';
    } else {
      steps.add(s);
    }
  }
  return steps;
}

/// The first sentences of an explanation, up to about [maxChars].
String shortExplanation(String explanation, {int maxChars = 320}) {
  final sentences = splitSentences(markdownToPlain(explanation));
  final b = StringBuffer();
  for (final s in sentences) {
    if (b.isNotEmpty && b.length + s.length + 1 > maxChars) break;
    if (b.isNotEmpty) b.write(' ');
    b.write(s);
  }
  var out = b.toString();
  if (out.length > maxChars + 80) out = '${out.substring(0, maxChars).trimRight()}…';
  return out;
}
