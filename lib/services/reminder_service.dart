import 'dart:async';
import 'dart:convert';
import 'dart:ui' show Color;

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/timezone.dart' as tz;

import '../models/content.dart';
import '../state/app_state.dart';
import 'native_bridge.dart';
import 'reminder_plan.dart';
import 'tips_service.dart';
import 'web_bridge.dart';

/// What a study call carries: the topic to study and a topper tip.
class StudyCall {
  final String subjectId;
  final String topicId;
  final String? tip;
  final String? credit;
  final DateTime? at;

  const StudyCall({required this.subjectId, required this.topicId, this.tip, this.credit, this.at});

  Map<String, dynamic> toJson() => {
        's': subjectId,
        't': topicId,
        if (tip != null) 'tip': tip,
        if (credit != null) 'by': credit,
        if (at != null) 'at': at!.toIso8601String(),
      };

  static StudyCall? fromJson(Object? j) {
    if (j is! Map) return null;
    final s = j['s'], t = j['t'];
    if (s is! String || t is! String || t.isEmpty) return null;
    return StudyCall(
      subjectId: s,
      topicId: t,
      tip: j['tip'] as String?,
      credit: j['by'] as String?,
      at: DateTime.tryParse((j['at'] ?? '').toString()),
    );
  }

  static StudyCall? fromPayload(String? payload) {
    if (payload == null || payload.isEmpty) return null;
    try {
      return fromJson(jsonDecode(payload));
    } catch (_) {
      return null;
    }
  }
}

/// Settings for study-call reminders.
class ReminderSettings {
  bool enabled;
  int intervalHours; // 1–6
  int startMinute; // minutes after midnight
  int endMinute;

  ReminderSettings({this.enabled = false, this.intervalHours = 3, this.startMinute = 8 * 60, this.endMinute = 22 * 60});

  Map<String, dynamic> toJson() => {'on': enabled, 'every': intervalHours, 'from': startMinute, 'to': endMinute};

  factory ReminderSettings.fromJson(Map<String, dynamic> j) => ReminderSettings(
        enabled: j['on'] == true,
        intervalHours: ((j['every'] as num?)?.toInt() ?? 3).clamp(1, 6),
        startMinute: ((j['from'] as num?)?.toInt() ?? 480).clamp(0, minutesPerDay - 1),
        endMinute: ((j['to'] as num?)?.toInt() ?? 1320).clamp(0, minutesPerDay - 1),
      );
}

/// Called (in a background isolate) for notification actions that do not
/// open the app, i.e. "Decline". The notification is already dismissed.
@pragma('vm:entry-point')
void studyCallBackgroundResponse(NotificationResponse response) {}

/// Call-style study reminders.
///
/// Android: scheduled full-screen, call-category notifications with a
/// ringtone and Accept / Decline actions. Web: a browser notification while
/// the page is open (only if permission was granted). The topic of each call
/// comes from [planRotation].
class ReminderService extends ChangeNotifier {
  ReminderService._();
  static final ReminderService instance = ReminderService._();

  static const _kSettings = 'gate.reminders.settings.v1';
  static const _kPlan = 'gate.reminders.plan.v1';
  static const _kStudied = 'gate.reminders.studied.v1';
  static const _channelId = 'study_calls_v1';
  static const _idBase = 7100;
  static const _idCount = 200;
  static const _days = 3;
  static const _maxScheduled = 40;

  final _plugin = FlutterLocalNotificationsPlugin();
  SharedPreferences? _prefs;
  AppState? _app;
  ReminderSettings settings = ReminderSettings();
  List<StudyCall> _plan = const [];
  final Map<String, int> _studied = {}; // topicId -> ms since epoch
  String? _lastTopicSeen;
  bool _pluginReady = false;
  bool exactAlarms = false;
  Timer? _webTimer;
  Timer? _debounce;
  DateTime? _lastScheduled;

  /// Opens the call screen (set by the app shell wiring).
  void Function(StudyCall call)? onShowCall;

  /// Opens the topic straight away (Accept on the notification).
  void Function(StudyCall call)? onAccept;

  StudyCall? _pending;
  bool _pendingAccept = false;

  /// Upcoming calls, earliest first.
  List<StudyCall> get upcoming {
    final now = DateTime.now();
    return _plan.where((c) => c.at != null && c.at!.isAfter(now)).toList();
  }

  StudyCall? get nextCall {
    final u = upcoming;
    return u.isEmpty ? null : u.first;
  }

  bool get supported => kIsWeb || NativeBridge.isAndroid;

  Future<void> init(AppState app, [SharedPreferences? prefs]) async {
    _app = app;
    try {
      _prefs = prefs ?? await SharedPreferences.getInstance();
    } catch (_) {
      return;
    }
    final p = _prefs!;
    try {
      final s = p.getString(_kSettings);
      if (s != null) settings = ReminderSettings.fromJson(jsonDecode(s) as Map<String, dynamic>);
    } catch (_) {}
    try {
      final s = p.getString(_kPlan);
      if (s != null) _plan = (jsonDecode(s) as List).map(StudyCall.fromJson).whereType<StudyCall>().toList();
    } catch (_) {}
    try {
      final s = p.getString(_kStudied);
      if (s != null) (jsonDecode(s) as Map).forEach((k, v) => _studied[k.toString()] = (v as num).toInt());
    } catch (_) {}

    _lastTopicSeen = app.lastTopicId;
    app.addListener(_onAppChanged);

    if (NativeBridge.isAndroid) {
      await _initAndroid();
    }
    // Reschedule on every start so topics and tips stay fresh.
    unawaited(reschedule());
  }

  Future<void> _initAndroid() async {
    try {
      await _plugin.initialize(
        settings: const InitializationSettings(android: AndroidInitializationSettings('ic_stat_study')),
        onDidReceiveNotificationResponse: _onResponse,
        onDidReceiveBackgroundNotificationResponse: studyCallBackgroundResponse,
      );
      _pluginReady = true;
      final android = _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
      await android?.createNotificationChannel(const AndroidNotificationChannel(
        _channelId,
        'Study calls',
        description: 'Call-style reminders that name a topic to study',
        importance: Importance.max,
        sound: UriAndroidNotificationSound('content://settings/system/ringtone'),
        audioAttributesUsage: AudioAttributesUsage.notificationRingtone,
        enableVibration: true,
      ));
      exactAlarms = await android?.canScheduleExactNotifications() ?? false;
      final launch = await _plugin.getNotificationAppLaunchDetails();
      final r = launch?.notificationResponse;
      if (launch?.didNotificationLaunchApp == true && r != null) _onResponse(r);
    } catch (e) {
      debugPrint('Study calls unavailable: $e');
    }
  }

  // ------------------------------------------------------------- responses

  void _onResponse(NotificationResponse r) {
    if (r.actionId == 'decline') return;
    final call = StudyCall.fromPayload(r.payload);
    if (call == null) return;
    _deliver(call, accept: r.actionId == 'accept');
  }

  void _deliver(StudyCall call, {required bool accept}) {
    final handler = accept ? onAccept : onShowCall;
    if (handler == null) {
      _pending = call;
      _pendingAccept = accept;
      return;
    }
    handler(call);
  }

  /// Hands over a call that arrived before the UI was ready.
  void flushPending() {
    final c = _pending;
    if (c == null) return;
    _pending = null;
    _deliver(c, accept: _pendingAccept);
  }

  // ------------------------------------------------------- study tracking

  void _onAppChanged() {
    final app = _app;
    if (app == null) return;
    final t = app.lastTopicId;
    if (t != null && t != _lastTopicSeen) {
      _lastTopicSeen = t;
      markStudied(t);
    }
  }

  /// Records that [topicId] was studied now (reader opened).
  void markStudied(String topicId) {
    if (topicId.isEmpty) return;
    _studied[topicId] = DateTime.now().millisecondsSinceEpoch;
    _prefs?.setString(_kStudied, jsonEncode(_studied));
    // Refresh the upcoming topics a little later, at most every 10 minutes.
    final last = _lastScheduled;
    if (settings.enabled && (last == null || DateTime.now().difference(last) > const Duration(minutes: 10))) {
      _debounce?.cancel();
      _debounce = Timer(const Duration(seconds: 5), reschedule);
    }
  }

  /// Builds the rotation input from the content, answers and reading history.
  List<RotationSubject> rotationInput() {
    final app = _app;
    if (app == null) return const [];
    final topicStudied = <String, int>{..._studied};
    final right = <String, int>{};
    final total = <String, int>{};
    for (final a in app.attempts) {
      final ms = a.at.millisecondsSinceEpoch;
      if ((topicStudied[a.topicId] ?? 0) < ms) topicStudied[a.topicId] = ms;
      total[a.topicId] = (total[a.topicId] ?? 0) + 1;
      if (a.correct) right[a.topicId] = (right[a.topicId] ?? 0) + 1;
    }
    DateTime? dt(int? ms) => ms == null ? null : DateTime.fromMillisecondsSinceEpoch(ms);
    final out = <RotationSubject>[];
    for (final Subject s in app.content.subjects) {
      if (s.topics.isEmpty) continue;
      int? subjectMs;
      final topics = <RotationTopic>[];
      for (final t in s.topics) {
        final ms = topicStudied[t.id];
        if (ms != null && (subjectMs == null || ms > subjectMs)) subjectMs = ms;
        final n = total[t.id] ?? 0;
        topics.add(RotationTopic(
          t.id,
          attempts: n,
          accuracy: n == 0 ? null : (right[t.id] ?? 0) / n,
          read: app.isRead(t.id),
          lastStudied: dt(ms),
        ));
      }
      out.add(RotationSubject(s.id, topics, lastStudied: dt(subjectMs)));
    }
    return out;
  }

  // ------------------------------------------------------------- settings

  Future<void> _saveSettings() async {
    await _prefs?.setString(_kSettings, jsonEncode(settings.toJson()));
  }

  /// Turns reminders on (asking for notification permission) or off.
  /// Returns false when permission was refused.
  Future<bool> setEnabled(bool on) async {
    if (on) {
      final ok = await requestPermission();
      if (!ok) {
        settings.enabled = false;
        await _saveSettings();
        notifyListeners();
        return false;
      }
    }
    settings.enabled = on;
    await _saveSettings();
    notifyListeners();
    await reschedule();
    return true;
  }

  Future<void> update(void Function(ReminderSettings s) f) async {
    f(settings);
    await _saveSettings();
    notifyListeners();
    await reschedule();
  }

  /// Asks for notification permission (call from a tap).
  Future<bool> requestPermission() async {
    if (kIsWeb) {
      final r = await webRequestNotificationPermission();
      return r == 'granted';
    }
    if (!NativeBridge.isAndroid || !_pluginReady) return false;
    final android = _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    final granted = await android?.requestNotificationsPermission() ?? false;
    exactAlarms = await android?.canScheduleExactNotifications() ?? false;
    return granted;
  }

  /// Android 12+: opens the system page that allows exact alarms.
  Future<void> requestExactAlarms() async {
    final android = _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    await android?.requestExactAlarmsPermission();
    exactAlarms = await android?.canScheduleExactNotifications() ?? false;
    notifyListeners();
    await reschedule();
  }

  /// Android 14+: opens the system page that allows full-screen calls.
  Future<void> requestFullScreen() async {
    final android = _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    await android?.requestFullScreenIntentPermission();
  }

  /// Web: current browser permission ('granted', 'denied', 'default', 'unsupported').
  String get webPermission => webNotificationPermission;

  // ----------------------------------------------------------- scheduling

  /// Cancels the scheduled calls and plans the next few days again.
  Future<void> reschedule() async {
    _debounce?.cancel();
    _webTimer?.cancel();
    _webTimer = null;
    final now = DateTime.now();
    _lastScheduled = now;

    // The subject of the call that rang last, so the next one differs.
    StudyCall? lastRung;
    for (final c in _plan) {
      if (c.at != null && !c.at!.isAfter(now)) lastRung = c;
    }

    await _cancelScheduled();
    if (!settings.enabled || _app == null) {
      _plan = lastRung == null ? const [] : [lastRung];
      await _savePlan();
      notifyListeners();
      return;
    }

    final slots = reminderSlots(
      from: now,
      startMinute: settings.startMinute,
      endMinute: settings.endMinute,
      intervalHours: settings.intervalHours,
      days: _days,
      max: _maxScheduled,
    );
    final picks = planRotation(rotationInput(), slots.length, lastSubjectId: lastRung?.subjectId);
    final oldTips = {
      for (final c in _plan)
        if (c.at != null && c.tip != null) c.at!.millisecondsSinceEpoch: c,
    };
    await TipsService.ensureLoaded();
    final plan = <StudyCall>[];
    for (var i = 0; i < picks.length; i++) {
      final at = slots[i];
      final keep = oldTips[at.millisecondsSinceEpoch];
      String? tip = keep?.tip, credit = keep?.credit;
      if (keep == null) {
        final t = TipsService.next();
        tip = t?.text;
        credit = (t == null || t.credit.isEmpty) ? null : t.credit;
      }
      plan.add(StudyCall(subjectId: picks[i].subjectId, topicId: picks[i].topicId, tip: tip, credit: credit, at: at));
    }
    _plan = [?lastRung, ...plan];
    await _savePlan();

    if (NativeBridge.isAndroid && _pluginReady) {
      await _scheduleAndroid(plan);
    } else if (kIsWeb) {
      _armWebTimer();
    }
    notifyListeners();
  }

  Future<void> _savePlan() async {
    await _prefs?.setString(_kPlan, jsonEncode(_plan.map((c) => c.toJson()).toList()));
  }

  Future<void> _cancelScheduled() async {
    if (!NativeBridge.isAndroid || !_pluginReady) return;
    try {
      final pending = await _plugin.pendingNotificationRequests();
      for (final p in pending) {
        if (p.id >= _idBase && p.id < _idBase + _idCount) await _plugin.cancel(id: p.id);
      }
    } catch (_) {}
  }

  /// Notification title and body for a call.
  (String, String) texts(StudyCall c) {
    final app = _app;
    final topic = app?.content.topic(c.topicId);
    final subject = app?.content.subject(c.subjectId);
    final title = 'Study call · ${subject?.title ?? 'GATE'}';
    final b = StringBuffer(topic?.title ?? 'Time for a topic');
    if (c.tip != null && c.tip!.isNotEmpty) {
      b.write('\nTip: ${c.tip}');
      if (c.credit != null) b.write(' (${c.credit})');
    }
    return (title, b.toString());
  }

  Future<void> _scheduleAndroid(List<StudyCall> plan) async {
    final android = _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    exactAlarms = await android?.canScheduleExactNotifications() ?? false;
    final mode = exactAlarms ? AndroidScheduleMode.exactAllowWhileIdle : AndroidScheduleMode.inexactAllowWhileIdle;
    for (var i = 0; i < plan.length && i < _idCount; i++) {
      final c = plan[i];
      final (title, body) = texts(c);
      try {
        await _plugin.zonedSchedule(
          id: _idBase + i,
          scheduledDate: tz.TZDateTime.from(c.at!.toUtc(), tz.UTC),
          notificationDetails: NotificationDetails(android: _details(body)),
          androidScheduleMode: mode,
          title: title,
          body: body,
          payload: jsonEncode(c.toJson()),
        );
      } catch (e) {
        debugPrint('Could not schedule study call: $e');
      }
    }
  }

  AndroidNotificationDetails _details(String body) => AndroidNotificationDetails(
        _channelId,
        'Study calls',
        channelDescription: 'Call-style reminders that name a topic to study',
        icon: 'ic_stat_study',
        importance: Importance.max,
        priority: Priority.max,
        category: AndroidNotificationCategory.call,
        fullScreenIntent: true,
        visibility: NotificationVisibility.public,
        sound: const UriAndroidNotificationSound('content://settings/system/ringtone'),
        audioAttributesUsage: AudioAttributesUsage.notificationRingtone,
        vibrationPattern: Int64List.fromList([0, 900, 700, 900, 700, 900]),
        // FLAG_INSISTENT (4): keep ringing like a call until answered or timed out.
        additionalFlags: Int32List.fromList([4]),
        timeoutAfter: 45000,
        ticker: 'Study call',
        color: const Color(0xFFF0A07A),
        styleInformation: BigTextStyleInformation(body),
        actions: const [
          AndroidNotificationAction('accept', 'Accept', showsUserInterface: true, titleColor: Color(0xFF4F7A57)),
          AndroidNotificationAction('decline', 'Decline', titleColor: Color(0xFFB05A5A)),
        ],
      );

  void _armWebTimer() {
    _webTimer?.cancel();
    final next = nextCall;
    if (next == null) return;
    var wait = next.at!.difference(DateTime.now());
    if (wait.isNegative) wait = Duration.zero;
    // Long timers drift in background tabs; wake at least hourly to re-check.
    final capped = wait > const Duration(hours: 1) ? const Duration(hours: 1) : wait;
    _webTimer = Timer(capped, () {
      if (capped < wait) {
        _armWebTimer();
        return;
      }
      if (settings.enabled && webNotificationPermission == 'granted') {
        final (title, body) = texts(next);
        webShowNotification(title, body, tag: 'gate-call-${next.at!.millisecondsSinceEpoch}', onClick: () => _deliver(next, accept: false));
      }
      // Move on to the following call (re-planning keeps topics fresh).
      reschedule();
    });
  }

  /// Rings a test call in a few seconds (Settings → "Try a call").
  Future<void> testCall() async {
    final picks = planRotation(rotationInput(), 1, lastSubjectId: nextCall?.subjectId);
    if (picks.isEmpty) return;
    await TipsService.ensureLoaded();
    final t = TipsService.next();
    final call = StudyCall(
      subjectId: picks.first.subjectId,
      topicId: picks.first.topicId,
      tip: t?.text,
      credit: (t == null || t.credit.isEmpty) ? null : t.credit,
      at: DateTime.now().add(const Duration(seconds: 8)),
    );
    final (title, body) = texts(call);
    if (NativeBridge.isAndroid && _pluginReady) {
      // A few seconds' wait, so the phone can be locked to see the full call.
      Timer(const Duration(seconds: 8), () async {
        try {
          await _plugin.show(
            id: _idBase + _idCount - 1,
            title: title,
            body: body,
            notificationDetails: NotificationDetails(android: _details(body)),
            payload: jsonEncode(call.toJson()),
          );
        } catch (e) {
          debugPrint('Test call failed: $e');
        }
      });
    } else if (kIsWeb && webNotificationPermission == 'granted') {
      Timer(const Duration(seconds: 5), () {
        webShowNotification(title, body, tag: 'gate-call-test', onClick: () => _deliver(call, accept: false));
      });
    } else {
      // No notifications here: show the in-app call screen directly.
      _deliver(call, accept: false);
    }
  }
}
