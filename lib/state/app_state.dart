import 'dart:async';
import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/attempt.dart';
import '../models/content.dart';
import '../services/tts_service.dart';
import 'practice_store.dart';
import '../ui.dart';

class Settings {
  ThemeMode themeMode;
  DateTime examDate; // GATE CSE
  DateTime daExamDate; // GATE DA
  int pyqMinutes; // 5 or 10
  double speed; // 0.5 – 2.0, 1.0 = normal
  String? voiceName;
  String? voiceLocale;
  double textScale; // 0.8 – 2.0
  String palette; // AppPalette id

  Settings({
    this.themeMode = ThemeMode.system,
    DateTime? examDate,
    DateTime? daExamDate,
    this.pyqMinutes = 5,
    this.speed = 0.9,
    this.voiceName,
    this.voiceLocale,
    this.textScale = 1.0,
    this.palette = 'sage',
  })  : examDate = examDate ?? DateTime(2027, 2, 6),
        daExamDate = daExamDate ?? DateTime(2027, 2, 14);

  Map<String, dynamic> toJson() => {
        'theme': themeMode.name,
        'exam': examDate.toIso8601String(),
        'examDA': daExamDate.toIso8601String(),
        'pyqMin': pyqMinutes,
        'speed': speed,
        'voice': voiceName,
        'voiceLocale': voiceLocale,
        'scale': textScale,
        'palette': palette,
        'pv': 2,
      };

  factory Settings.fromJson(Map<String, dynamic> j) => Settings(
        themeMode: ThemeMode.values.firstWhere((m) => m.name == j['theme'], orElse: () => ThemeMode.system),
        examDate: DateTime.tryParse((j['exam'] ?? '').toString()),
        daExamDate: DateTime.tryParse((j['examDA'] ?? '').toString()),
        pyqMinutes: (j['pyqMin'] as num?)?.toInt() == 10 ? 10 : 5,
        speed: ((j['speed'] as num?)?.toDouble() ?? 0.9).clamp(0.5, 2.0),
        // Kokoro voices are gone: those readers get the new natural voice.
        voiceName: '${j['voice']}'.startsWith('kokoro:') ? null : j['voice'] as String?,
        voiceLocale: j['voiceLocale'] as String?,
        textScale: ((j['scale'] as num?)?.toDouble() ?? 1.0).clamp(0.8, 2.0),
        // Build 3 briefly defaulted to Ember glow; settings saved before the
        // palette version existed move to the Soft sage default.
        palette: j['pv'] == null && j['palette'] == 'ember' ? 'sage' : (j['palette'] as String?) ?? 'sage',
      );
}

/// App-wide state: content, settings, reading progress and answer history.
class AppState extends ChangeNotifier {
  static const _kSettings = 'gate.settings.v1';
  static const _kProgress = 'gate.progress.v1';
  static const _kAttempts = 'gate.attempts.v1';

  final ContentLibrary content;
  final SharedPreferences _prefs;
  final TtsService tts = TtsService();

  /// Spaced repetition, flashcards and timed sessions (practice_store.dart).
  late final PracticeStore practice = PracticeStore(this, _prefs);

  Settings settings = Settings();
  final Set<String> readTopics = {};
  final Map<String, bool> lastResult = {}; // questionId -> last answer correct
  final Map<String, int> readSeconds = {};
  final Map<String, double> scrollOffsets = {};
  /// Reading seconds per calendar day, keyed 'yyyy-mm-dd' (for the week strip).
  final Map<String, int> dailySeconds = {};
  String? lastTopicId;
  final List<Attempt> attempts = [];

  Timer? _saveTimer;

  AppState(this.content, this._prefs) {
    _load();
    tts.attach(this);
  }

  // ---------------------------------------------------------------- loading
  void _load() {
    try {
      final s = _prefs.getString(_kSettings);
      if (s != null) settings = Settings.fromJson(jsonDecode(s) as Map<String, dynamic>);
    } catch (_) {}
    try {
      final p = _prefs.getString(_kProgress);
      if (p != null) {
        final j = jsonDecode(p) as Map<String, dynamic>;
        readTopics.addAll(((j['read'] as List?) ?? const []).map((e) => e.toString()));
        (j['results'] as Map?)?.forEach((k, v) => lastResult[k.toString()] = v == true);
        (j['secs'] as Map?)?.forEach((k, v) => readSeconds[k.toString()] = (v as num).toInt());
        (j['scroll'] as Map?)?.forEach((k, v) => scrollOffsets[k.toString()] = (v as num).toDouble());
        (j['days'] as Map?)?.forEach((k, v) => dailySeconds[k.toString()] = (v as num).toInt());
        lastTopicId = j['last'] as String?;
      }
    } catch (_) {}
    try {
      final a = _prefs.getString(_kAttempts);
      if (a != null) {
        attempts.addAll((jsonDecode(a) as List).whereType<Map>().map((e) => Attempt.fromJson(e.cast<String, dynamic>())));
        attempts.sort((x, y) => x.at.compareTo(y.at));
      }
    } catch (_) {}
  }

  void _scheduleSave() {
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(milliseconds: 400), saveNow);
  }

  Future<void> saveNow() async {
    _saveTimer?.cancel();
    _saveTimer = null;
    await _prefs.setString(_kSettings, jsonEncode(settings.toJson()));
    await _prefs.setString(
      _kProgress,
      jsonEncode({
        'read': readTopics.toList(),
        'results': lastResult,
        'secs': readSeconds,
        'scroll': scrollOffsets,
        'days': dailySeconds,
        'last': lastTopicId,
      }),
    );
    await _prefs.setString(_kAttempts, jsonEncode(attempts.map((a) => a.toJson()).toList()));
  }

  void _changed({bool save = true}) {
    if (save) _scheduleSave();
    notifyListeners();
  }

  // --------------------------------------------------------------- settings
  void updateSettings(void Function(Settings s) f) {
    f(settings);
    _changed();
  }

  void setTextScale(double v, {bool save = true}) {
    final c = (v.clamp(0.8, 2.0) * 100).roundToDouble() / 100;
    if (c == settings.textScale) return;
    settings.textScale = c;
    _changed(save: save);
  }

  /// Exam date for an exam id: 'DA' is GATE DA, anything else GATE CSE.
  DateTime examDateFor(String examId) => examId == 'DA' ? settings.daExamDate : settings.examDate;

  int daysTo(DateTime e) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    return DateTime(e.year, e.month, e.day).difference(today).inDays;
  }

  int daysToExamFor(String examId) => daysTo(examDateFor(examId));

  /// Days to the nearer exam still ahead (GATE CSE unless it has passed).
  int get daysToExam {
    final cse = daysTo(settings.examDate), da = daysTo(settings.daExamDate);
    if (cse >= 0 && (da < 0 || cse <= da)) return cse;
    return da >= 0 ? da : cse;
  }

  // --------------------------------------------------------------- progress
  bool isRead(String topicId) => readTopics.contains(topicId);

  void setRead(String topicId, bool read) {
    if (read ? readTopics.add(topicId) : readTopics.remove(topicId)) _changed();
  }

  bool isAttempted(String questionId) => lastResult.containsKey(questionId);

  bool pyqsDone(Topic t) => t.pyqs.every((q) => isAttempted(q.id));

  int pyqsAttemptedCount(Topic t) => t.pyqs.where((q) => isAttempted(q.id)).length;

  int secondsRead(String topicId) => readSeconds[topicId] ?? 0;

  static String dayKey(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  /// Seconds read on [day], plus a minute for each question answered that day,
  /// so a practice-only day still counts as studied.
  int studiedSeconds(DateTime day) {
    final k = dayKey(day);
    final q = attempts.where((a) => dayKey(a.at) == k).length;
    return (dailySeconds[k] ?? 0) + q * 60;
  }

  int get gateSeconds => settings.pyqMinutes * 60;

  bool gateOpen(String topicId) => secondsRead(topicId) >= gateSeconds;

  /// Adds reading time. Only notifies when the gate state flips, so the
  /// reader can drive its own ring without rebuilding the whole tree.
  void addReadSeconds(String topicId, int secs, {bool save = false}) {
    final before = gateOpen(topicId);
    readSeconds[topicId] = secondsRead(topicId) + secs;
    final k = dayKey(DateTime.now());
    dailySeconds[k] = (dailySeconds[k] ?? 0) + secs;
    if (save) _scheduleSave();
    if (gateOpen(topicId) != before) {
      _scheduleSave();
      notifyListeners();
    }
  }

  /// Persists pending reading time soon.
  void persistSoon() => _scheduleSave();

  void openTopic(String topicId) {
    if (lastTopicId == topicId) return;
    lastTopicId = topicId;
    _changed();
  }

  void saveScroll(String topicId, double offset) {
    scrollOffsets[topicId] = offset;
    _scheduleSave();
  }

  /// Subject progress as (read topics, total topics).
  (int, int) subjectProgress(Subject s) => (s.topics.where((t) => isRead(t.id)).length, s.topics.length);

  // ---------------------------------------------------------------- answers
  int _seq = 0;

  Attempt recordAttempt(Question q, {required bool correct, required String userAnswer, bool revealed = false}) {
    final a = Attempt(
      id: '${DateTime.now().microsecondsSinceEpoch}-${_seq++}',
      at: DateTime.now(),
      questionId: q.id,
      topicId: q.topicId,
      subjectId: q.subjectId,
      exam: q.exam,
      kind: q.kind,
      correct: correct,
      userAnswer: userAnswer,
      revealed: revealed,
    );
    attempts.add(a);
    lastResult[q.id] = correct;
    _changed();
    return a;
  }

  void tagAttempt(String attemptId, MistakeTag? tag) {
    for (final a in attempts) {
      if (a.id == attemptId) {
        a.tag = tag;
        _changed();
        return;
      }
    }
  }

  Attempt? attemptById(String id) {
    for (final a in attempts.reversed) {
      if (a.id == id) return a;
    }
    return null;
  }

  Future<void> resetProgress() async {
    readTopics.clear();
    lastResult.clear();
    readSeconds.clear();
    dailySeconds.clear();
    scrollOffsets.clear();
    attempts.clear();
    lastTopicId = null;
    _changed(save: false);
    await saveNow();
  }

  @override
  void dispose() {
    _saveTimer?.cancel();
    tts.dispose();
    super.dispose();
  }
}

/// Makes [AppState] available to the widget tree.
class AppScope extends InheritedNotifier<AppState> {
  const AppScope({super.key, required AppState state, required super.child}) : super(notifier: state);

  /// Reads the state and rebuilds when it changes.
  static AppState of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppScope>()!.notifier!;

  /// Reads the state without listening.
  static AppState read(BuildContext context) =>
      (context.getElementForInheritedWidgetOfExactType<AppScope>()!.widget as AppScope).notifier!;
}
