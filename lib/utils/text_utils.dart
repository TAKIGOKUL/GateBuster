/// Helpers that turn markdown into plain text for speech and search queries.
library;

final _fence = RegExp(r'```[\s\S]*?```', multiLine: true);
final _inlineCode = RegExp(r'`([^`]*)`');
final _bold = RegExp(r'(\*\*|__)(.+?)\1');
final _italic = RegExp(r'(?<![\w*])[*_](?!\s)(.+?)(?<!\s)[*_](?![\w*])');
final _link = RegExp(r'\[([^\]]+)\]\([^)]+\)');
final _bullet = RegExp(r'^\s*([-*+]|\d+[.)])\s+', multiLine: true);
final _tableSep = RegExp(r'^\s*\|?\s*:?-{2,}.*$', multiLine: true);
final _heading = RegExp(r'^\s*#{1,6}\s*', multiLine: true);
final _quote = RegExp(r'^\s*>\s?', multiLine: true);

/// Plain text for the speech engine. Code blocks become a short spoken note,
/// and common maths symbols are read out in words.
String markdownToSpeech(String md) {
  var s = md.replaceAll(_fence, '\nHere is a code example.\n');
  s = s.replaceAll(_tableSep, '');
  s = s.replaceAllMapped(RegExp(r'^\s*\|(.*)\|\s*$', multiLine: true),
      (m) => '${m[1]!.split('|').map((c) => c.trim()).where((c) => c.isNotEmpty).join(', ')}.');
  s = _common(s);
  s = _spokenSymbols(s);
  // Each line becomes its own sentence so lists are read with pauses.
  s = s
      .split('\n')
      .map((l) => l.trim())
      .where((l) => l.isNotEmpty)
      .map((l) => RegExp(r'[.!?:;,]$').hasMatch(l) ? l : '$l.')
      .join(' ');
  return s.replaceAll(RegExp(r'\s+'), ' ').trim();
}

/// Plain text (markdown removed, code kept) for search queries.
String markdownToPlain(String md) {
  var s = md.replaceAllMapped(_fence, (m) {
    final body = m[0]!.replaceFirst(RegExp(r'^```[^\n]*\n?'), '').replaceFirst(RegExp(r'```$'), '');
    return '\n$body\n';
  });
  s = _common(s);
  return s.replaceAll(RegExp(r'[ \t]+'), ' ').replaceAll(RegExp(r'\n{2,}'), '\n').trim();
}

String _common(String s) {
  s = s.replaceAllMapped(_inlineCode, (m) => m[1]!);
  s = s.replaceAllMapped(_link, (m) => m[1]!);
  s = s.replaceAllMapped(_bold, (m) => m[2]!);
  s = s.replaceAllMapped(_italic, (m) => m[1]!);
  s = s.replaceAll(_heading, '');
  s = s.replaceAll(_quote, '');
  s = s.replaceAll(_bullet, '');
  return s;
}

const _symbolWords = <String, String>{
  '≤': ' less than or equal to ',
  '≥': ' greater than or equal to ',
  '≠': ' not equal to ',
  '≈': ' approximately ',
  '→': ' to ',
  '←': ' from ',
  '⇒': ' implies ',
  '⇔': ' if and only if ',
  '∑': ' the sum of ',
  '∏': ' the product of ',
  '√': ' square root of ',
  '∞': ' infinity ',
  '×': ' times ',
  '÷': ' divided by ',
  '−': ' minus ',
  '±': ' plus or minus ',
  '∈': ' in ',
  '∉': ' not in ',
  '⊆': ' is a subset of ',
  '∪': ' union ',
  '∩': ' intersection ',
  '∀': ' for all ',
  '∃': ' there exists ',
  '¬': ' not ',
  '∧': ' and ',
  '∨': ' or ',
  'Θ': ' theta ',
  'Ω': ' omega ',
  'φ': ' phi ',
  'π': ' pi ',
  'λ': ' lambda ',
  'ε': ' epsilon ',
  'α': ' alpha ',
  'β': ' beta ',
  '²': ' squared ',
  '³': ' cubed ',
  'ⁿ': ' to the n ',
  '…': '...',
  '|': ' ',
};

const _sub = {'₀': '0', '₁': '1', '₂': '2', '₃': '3', '₄': '4', '₅': '5', '₆': '6', '₇': '7', '₈': '8', '₉': '9', 'ₙ': 'n', 'ᵢ': 'i', 'ⱼ': 'j', 'ₖ': 'k'};

String _spokenSymbols(String s) {
  // log₂ n -> log base 2 of n
  s = s.replaceAllMapped(RegExp(r'log([₀-₉]+)'), (m) {
    final d = m[1]!.split('').map((c) => _sub[c] ?? c).join();
    return 'log base $d of';
  });
  s = s.replaceAllMapped(RegExp('[${_sub.keys.join()}]+'), (m) => ' sub ${m[0]!.split('').map((c) => _sub[c] ?? c).join()} ');
  final b = StringBuffer();
  for (final ch in s.runes) {
    final c = String.fromCharCode(ch);
    b.write(_symbolWords[c] ?? c);
  }
  // O(n) -> O of n, Θ(n log n) handled by "theta (" -> "theta of"
  return b
      .toString()
      .replaceAllMapped(RegExp(r'\b([OΘΩo]|theta|omega)\s*\('), (m) => '${m[1] == 'O' ? 'big O' : m[1]} of (')
      .replaceAll('*', ' ');
}

/// Splits text into chunks of at most [max] characters at sentence
/// boundaries, so speech engines never get an overly long utterance.
List<String> chunkForSpeech(String text, {int max = 220}) {
  final sentences = RegExp(r'[^.!?]+[.!?]*\s*').allMatches(text).map((m) => m[0]!.trim()).where((s) => s.isNotEmpty);
  final out = <String>[];
  var cur = '';
  for (var s in sentences) {
    while (s.length > max) {
      // Split very long sentences at a comma or space.
      var cut = s.lastIndexOf(RegExp(r'[,;:]\s'), max);
      if (cut < max ~/ 3) cut = s.lastIndexOf(' ', max);
      if (cut <= 0) cut = max;
      final head = s.substring(0, cut + 1).trim();
      if (cur.isNotEmpty) {
        out.add(cur);
        cur = '';
      }
      out.add(head);
      s = s.substring(cut + 1).trim();
    }
    if (cur.isEmpty) {
      cur = s;
    } else if (cur.length + 1 + s.length <= max) {
      cur = '$cur $s';
    } else {
      out.add(cur);
      cur = s;
    }
  }
  if (cur.isNotEmpty) out.add(cur);
  return out;
}

/// Speech text for one sentence that is already plain text (no markdown):
/// maths symbols are read out in words and a full stop is added when the
/// sentence has no closing punctuation, so the engine pauses after it.
String plainToSpeech(String plain) {
  var s = _spokenSymbols(plain).replaceAll(RegExp(r'\s+'), ' ').trim();
  if (s.isNotEmpty && !RegExp(r'[.!?:;,…]["”’)\]]*$').hasMatch(s)) s = '$s.';
  return s;
}
