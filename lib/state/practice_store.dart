import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/content.dart';
import '../utils/spaced_repetition.dart';
import 'app_state.dart';

/// Summary of one finished timed session.
class SessionRecord {
  final DateTime at;
  final int count;
  final int answered;
  final int correct;
  final int overTime;
  final int secondsUsed;
  final int plannedSeconds;

  const SessionRecord({
    required this.at,
    required this.count,
    required this.answered,
    required this.correct,
    required this.overTime,
    required this.secondsUsed,
    required this.plannedSeconds,
  });

  Map<String, dynamic> toJson() => {
        't': at.millisecondsSinceEpoch,
        'n': count,
        'a': answered,
        'c': correct,
        'o': overTime,
        'u': secondsUsed,
        'p': plannedSeconds,
      };

  factory SessionRecord.fromJson(Map<String, dynamic> j) {
    int i(String k) => (j[k] as num?)?.toInt() ?? 0;
    return SessionRecord(
      at: DateTime.fromMillisecondsSinceEpoch(i('t')),
      count: i('n'),
      answered: i('a'),
      correct: i('c'),
      overTime: i('o'),
      secondsUsed: i('u'),
      plannedSeconds: i('p'),
    );
  }
}

/// Practice-side state: the spaced-repetition queue, mastered flashcards,
/// timed-session settings and history. Stored under its own key and kept in
/// step with [AppState.attempts]: every new attempt is fed into the queue.
class PracticeStore extends ChangeNotifier {
  static const _key = 'gate.practice.v1';

  final AppState app;
  final SharedPreferences _prefs;

  final Map<String, ReviewItem> _queue = {};
  final Set<String> _mastered = {};
  final List<SessionRecord> _sessions = [];
  int _processed = 0; // attempts already fed into the queue
  bool _swapSwipe = false;
  int _sessionSize = 25;
  Timer? _saveTimer;

  PracticeStore(this.app, this._prefs) {
    _load();
    // Attempts saved less recently than this store: keep the queue, just
    // line the counter up again.
    if (app.attempts.length < _processed) _processed = app.attempts.length;
    _sync(notify: false);
    app.addListener(_onApp);
  }

  // ------------------------------------------------------------ persistence
  void _load() {
    try {
      final raw = _prefs.getString(_key);
      if (raw == null) return;
      final j = jsonDecode(raw) as Map<String, dynamic>;
      for (final e in ((j['queue'] as List?) ?? const []).whereType<Map>()) {
        final it = ReviewItem.fromJson(e.cast<String, dynamic>());
        if (it.id.isNotEmpty) _queue[it.id] = it;
      }
      _mastered.addAll(((j['mastered'] as List?) ?? const []).map((e) => e.toString()));
      _sessions.addAll(((j['sessions'] as List?) ?? const [])
          .whereType<Map>()
          .map((e) => SessionRecord.fromJson(e.cast<String, dynamic>())));
      _processed = (j['processed'] as num?)?.toInt() ?? 0;
      _swapSwipe = j['swap'] == true;
      _sessionSize = (j['size'] as num?)?.toInt() == 20 ? 20 : 25;
    } catch (_) {}
  }

  Future<void> saveNow() async {
    _saveTimer?.cancel();
    _saveTimer = null;
    await _prefs.setString(
      _key,
      jsonEncode({
        'queue': _queue.values.map((e) => e.toJson()).toList(),
        'mastered': _mastered.toList(),
        'sessions': _sessions.map((e) => e.toJson()).toList(),
        'processed': _processed,
        'swap': _swapSwipe,
        'size': _sessionSize,
      }),
    );
  }

  void _changed() {
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(milliseconds: 400), saveNow);
    notifyListeners();
  }

  // ------------------------------------------------------- attempts → queue
  void _onApp() => _sync();

  /// Feeds attempts recorded since the last sync into the queue. When the
  /// attempt list shrank while the app runs, progress was reset: the practice
  /// data goes too.
  bool _sync({bool notify = true}) {
    final list = app.attempts;
    var changed = false;
    if (list.length < _processed) {
      _queue.clear();
      _mastered.clear();
      _sessions.clear();
      _processed = 0;
      changed = true;
    }
    for (var i = _processed; i < list.length; i++) {
      final a = list[i];
      final next = applyReview(_queue[a.questionId], id: a.questionId, correct: a.correct, at: a.at);
      if (next == null) {
        _queue.remove(a.questionId);
      } else {
        _queue[a.questionId] = next;
      }
      changed = true;
    }
    _processed = list.length;
    if (changed && notify) _changed();
    if (changed && !notify) {
      _saveTimer?.cancel();
      _saveTimer = Timer(const Duration(milliseconds: 400), saveNow);
    }
    return changed;
  }

  // ------------------------------------------------------------------ queue
  ReviewItem? item(String id) {
    _sync(notify: false);
    return _queue[id];
  }

  bool inQueue(String id) => item(id) != null;

  bool isDue(String id, [DateTime? now]) => item(id)?.isDue(now ?? DateTime.now()) ?? false;

  /// Every queued item, soonest due first.
  List<ReviewItem> get queue {
    _sync(notify: false);
    return _queue.values.toList()..sort((a, b) => a.due.compareTo(b.due));
  }

  List<ReviewItem> dueItems([DateTime? now]) {
    final t = now ?? DateTime.now();
    return queue.where((e) => e.isDue(t)).toList();
  }

  /// Due questions that still exist in the notes, soonest due first.
  List<Question> dueQuestions({String? topicId, DateTime? now}) => [
        for (final it in dueItems(now))
          if (app.content.question(it.id) case final q?)
            if (topicId == null || q.topicId == topicId) q,
      ];

  /// Due flashcard ids that are not questions (key-point cards).
  List<String> dueCardIds([DateTime? now]) =>
      [for (final it in dueItems(now)) if (app.content.question(it.id) == null) it.id];

  int get dueCount => dueQuestions().length + dueCardIds().length;

  /// A flashcard result: a miss (re)enters the queue, a correct swipe counts
  /// as a review when the card is due.
  void recordCardResult(String id, {required bool correct, DateTime? at}) {
    _sync(notify: false);
    final next = applyReview(_queue[id], id: id, correct: correct, at: at ?? DateTime.now());
    final before = _queue[id];
    if (next == null) {
      if (before == null) return;
      _queue.remove(id);
    } else {
      if (identical(next, before)) return;
      _queue[id] = next;
    }
    _changed();
  }

  // ------------------------------------------------------------- flashcards
  bool isMastered(String cardId) => _mastered.contains(cardId);

  int masteredCount(Iterable<String> cardIds) => cardIds.where(_mastered.contains).length;

  void setMastered(String cardId, bool v) {
    if (v ? _mastered.add(cardId) : _mastered.remove(cardId)) _changed();
  }

  void clearMastered(Iterable<String> cardIds) {
    var any = false;
    for (final id in cardIds) {
      any = _mastered.remove(id) || any;
    }
    if (any) _changed();
  }

  /// When true, swiping left means "mastered" and right means "repeat".
  bool get swapSwipe => _swapSwipe;
  set swapSwipe(bool v) {
    if (v == _swapSwipe) return;
    _swapSwipe = v;
    _changed();
  }

  // -------------------------------------------------------- timed sessions
  /// Questions per timed session: 20 or 25.
  int get sessionSize => _sessionSize;
  set sessionSize(int v) {
    final n = v == 20 ? 20 : 25;
    if (n == _sessionSize) return;
    _sessionSize = n;
    _changed();
  }

  List<SessionRecord> get sessions => List.unmodifiable(_sessions);

  void addSession(SessionRecord r) {
    _sessions.add(r);
    if (_sessions.length > 50) _sessions.removeRange(0, _sessions.length - 50);
    _changed();
  }

  @override
  void dispose() {
    app.removeListener(_onApp);
    if (_saveTimer != null) saveNow();
    _saveTimer?.cancel();
    super.dispose();
  }
}
