/// Sentence splitting for read-aloud and the timeline used by "rewind 10 s".
library;

/// Words that end with a full stop but do not end a sentence.
const _abbreviations = {
  'e.g', 'eg', 'i.e', 'ie', 'vs', 'cf', 'approx', 'fig', 'figs', 'eq', 'eqs', 'resp', 'viz', 'al',
  'a.k.a', 'dr', 'mr', 'mrs', 'ms', 'prof', 'st', 'sec', 'ch', 'ca', 'esp', 'incl', 'max', 'min',
};

const _closers = {')', ']', '}', '"', "'", '’', '”', '»'};
const _openers = {'(', '[', '"', "'", '‘', '“', '«'};

bool _isSpace(String c) => c == ' ' || c == '\t' || c == '\n' || c == '\r' || c == '\u00A0';

bool _isUpper(String c) => c.toUpperCase() == c && c.toLowerCase() != c;

bool _isDigit(String c) => c.codeUnitAt(0) >= 48 && c.codeUnitAt(0) <= 57;

/// Splits [text] into sentences and returns their `(start, end)` ranges
/// (end exclusive) in the original string, trimmed of surrounding spaces.
///
/// A sentence ends at `.`, `!`, `?` or `…` (plus any closing brackets or
/// quotes) when it is followed by white space and then by something that
/// can start a sentence: an upper-case letter, a digit or an opening bracket
/// or quote. That keeps decimals (`3.14`), `e.g.`, `i.e.`, `n! = 120`,
/// `approx. ten` and `O(n log n).` sensible. A line break always ends a
/// sentence.
List<(int, int)> splitSentences(String text) {
  final out = <(int, int)>[];
  final n = text.length;
  var start = 0;

  void emit(int end) {
    var s = start, e = end;
    while (s < e && _isSpace(text[s])) {
      s++;
    }
    while (e > s && _isSpace(text[e - 1])) {
      e--;
    }
    if (e > s) out.add((s, e));
  }

  var i = 0;
  while (i < n) {
    final c = text[i];
    if (c == '\n') {
      emit(i);
      start = i + 1;
      i++;
      continue;
    }
    if (c != '.' && c != '!' && c != '?' && c != '…') {
      i++;
      continue;
    }
    // Consume a run of terminators and closing brackets/quotes.
    var j = i + 1;
    while (j < n && (text[j] == '.' || text[j] == '!' || text[j] == '?' || text[j] == '…' || _closers.contains(text[j]))) {
      j++;
    }
    if (j >= n) {
      i = j;
      break;
    }
    if (!_isSpace(text[j])) {
      // "3.14", "a.b", "e.g.," and the like.
      i = j;
      continue;
    }
    var k = j;
    while (k < n && _isSpace(text[k]) && text[k] != '\n') {
      k++;
    }
    if (k >= n) {
      i = k;
      break;
    }
    final next = text[k];
    var boundary = next == '\n' || _isUpper(next) || _isDigit(next) || _openers.contains(next);
    if (boundary && c == '.') {
      // Look at the word in front of the full stop.
      var w = i;
      while (w > 0 && !_isSpace(text[w - 1]) && !_openers.contains(text[w - 1])) {
        w--;
      }
      final word = text.substring(w, i).toLowerCase();
      if (_abbreviations.contains(word)) boundary = false;
    }
    if (boundary) {
      emit(j);
      start = k;
    }
    i = k;
  }
  emit(n);
  return out;
}

/// Convenience: the sentences of [text] as strings.
List<String> sentencesOf(String text) => [for (final (s, e) in splitSentences(text)) text.substring(s, e)];

/// Remembers when each spoken sentence started (on a playback clock that
/// only runs while speaking) and how long finished sentences took, so that
/// "rewind 10 seconds" can find the sentence that was playing about ten
/// seconds of listening earlier.
class SpeechTimeline {
  /// Fallback length for sentences that were never heard in full.
  final Duration Function(int index) estimate;

  final Map<int, Duration> _started = {};
  final Map<int, Duration> _measured = {};
  int? _current;

  SpeechTimeline({required this.estimate});

  int? get current => _current;

  void clear() {
    _started.clear();
    _measured.clear();
    _current = null;
  }

  /// Sentence [index] started at [at] on the playback clock.
  void start(int index, Duration at) {
    _started[index] = at;
    _current = index;
  }

  /// Sentence [index] finished on its own at [at].
  void finish(int index, Duration at) {
    final s = _started[index];
    if (s != null && at > s) _measured[index] = at - s;
  }

  Duration? startOf(int index) => _started[index];

  Duration durationOf(int index) => _measured[index] ?? estimate(index);

  /// The sentence to go back to when the listener asks for [back] earlier,
  /// given that [current] is playing and the playback clock reads [now].
  ///
  /// Time already spent in the current sentence counts first, then the
  /// lengths of the sentences before it. If the current sentence has been
  /// playing for longer than [back], it simply restarts.
  int rewindTarget(int current, Duration now, {Duration back = const Duration(seconds: 10)}) {
    final s = _started[current];
    var acc = s == null || now < s ? Duration.zero : now - s;
    var i = current;
    while (acc < back && i > 0) {
      i--;
      acc += durationOf(i);
    }
    return i;
  }
}

/// Rough speaking time of [chars] characters at [speed] (1.0 = normal),
/// about 14 characters per second at normal speed.
Duration estimateSpeech(int chars, double speed) =>
    Duration(milliseconds: (chars / (14 * (speed <= 0 ? 1 : speed)) * 1000).round() + 250);
