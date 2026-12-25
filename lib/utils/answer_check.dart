import '../models/content.dart';

const optionLetters = ['A', 'B', 'C', 'D', 'E', 'F', 'G', 'H'];

/// Checks a learner's answer. For MCQ/MSQ pass the selected letters, for NAT
/// pass the typed number.
bool isCorrect(Question q, {Set<String> selected = const {}, String nat = ''}) {
  switch (q.type) {
    case QType.mcq:
    case QType.msq:
      final want = q.answerLetters;
      return want.isNotEmpty && selected.length == want.length && selected.containsAll(want);
    case QType.nat:
      return natMatches(q.answer, nat);
  }
}

double? parseNumber(String s) {
  final t = s.trim().replaceAll(',', '').replaceAll('−', '-');
  if (t.isEmpty) return null;
  // Allow simple fractions like 3/4.
  final frac = RegExp(r'^(-?\d+(?:\.\d+)?)\s*/\s*(-?\d+(?:\.\d+)?)$').firstMatch(t);
  if (frac != null) {
    final a = double.parse(frac[1]!), b = double.parse(frac[2]!);
    return b == 0 ? null : a / b;
  }
  return double.tryParse(t);
}

/// NAT keys are a number ("15") or an inclusive range ("0.24 to 0.26").
bool natMatches(String key, String input) {
  final v = parseNumber(input);
  if (v == null) return false;
  final k = key.trim().replaceAll('−', '-');
  final range = RegExp(r'^\s*(-?[\d.]+)\s*(?:to|–|—|\.\.|-(?=\s))\s*(-?[\d.]+)\s*$', caseSensitive: false).firstMatch(k);
  const eps = 1e-9;
  if (range != null) {
    var lo = double.tryParse(range[1]!), hi = double.tryParse(range[2]!);
    if (lo == null || hi == null) return false;
    if (lo > hi) (lo, hi) = (hi, lo);
    return v >= lo - eps && v <= hi + eps;
  }
  // Several accepted values separated by ";" or "or".
  for (final part in k.split(RegExp(r'\s*(?:;|\bor\b)\s*'))) {
    final n = parseNumber(part);
    if (n != null && (v - n).abs() <= eps + n.abs() * 1e-9) return true;
  }
  return false;
}
