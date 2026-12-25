/// Pure scheduling logic for study-call reminders: when they ring
/// ([reminderSlots]) and which topic each one names ([planRotation]).
/// No Flutter or plugin imports, so it is easy to unit test.
library;

/// Minutes in a day.
const minutesPerDay = 24 * 60;

/// Times at which reminders ring, strictly after [from].
///
/// A window runs from [startMinute] to [endMinute] (minutes after midnight,
/// local time). If the end is earlier than the start, the window crosses
/// midnight (e.g. 20:00–02:00). If both are equal, the window is the whole
/// day. Slots start at the window start and repeat every [intervalHours]
/// while they still fall inside the window (the end itself included).
///
/// Windows that start on today and the following `days - 1` days are used,
/// plus yesterday's window when it crosses midnight into today. At most
/// [max] slots are returned, earliest first.
List<DateTime> reminderSlots({
  required DateTime from,
  required int startMinute,
  required int endMinute,
  required int intervalHours,
  int days = 3,
  int max = 48,
}) {
  final start = startMinute.clamp(0, minutesPerDay - 1);
  final end = endMinute.clamp(0, minutesPerDay - 1);
  final step = intervalHours.clamp(1, 24) * 60;
  final fullDay = start == end;
  final length = fullDay ? minutesPerDay : (end - start + minutesPerDay) % minutesPerDay;

  final out = <DateTime>{};
  for (var d = -1; d < days; d++) {
    for (var offset = 0; fullDay ? offset < length : offset <= length; offset += step) {
      // DateTime normalises overflowing minutes into the next day, and the
      // wall-clock construction keeps times right across DST changes.
      final t = DateTime(from.year, from.month, from.day + d, 0, start + offset);
      if (t.isAfter(from)) out.add(t);
    }
  }
  final list = out.toList()..sort();
  return list.length > max ? list.sublist(0, max) : list;
}

/// A topic as the rotation sees it.
class RotationTopic {
  final String id;

  /// Share of correct answers (0–1) or null when never answered.
  final double? accuracy;
  final int attempts;
  final bool read;
  final DateTime? lastStudied;

  const RotationTopic(this.id, {this.accuracy, this.attempts = 0, this.read = false, this.lastStudied});

  /// Weak: at least 3 answers and under 60 % right.
  bool get weak => attempts >= 3 && (accuracy ?? 1) < 0.6;
}

/// A subject as the rotation sees it.
class RotationSubject {
  final String id;
  final List<RotationTopic> topics;
  final DateTime? lastStudied;

  const RotationSubject(this.id, this.topics, {this.lastStudied});

  int get weakCount => topics.where((t) => t.weak).length;
}

/// One reminder's subject and topic.
class ReminderPick {
  final String subjectId;
  final String topicId;
  const ReminderPick(this.subjectId, this.topicId);

  @override
  String toString() => '$subjectId/$topicId';
}

/// Picks a subject and topic for each of [count] reminders in a row.
///
/// * The subject studied least recently comes first (never studied counts as
///   oldest); ties go to the subject with more weak topics, then to the
///   original order. Each picked subject then counts as just studied, so the
///   reminders walk through all subjects instead of sticking to one.
/// * Never the same subject twice in a row (including [lastSubjectId], the
///   subject of the reminder that rang last), unless there is only one.
/// * Inside a subject: weak topics first (lowest accuracy first), then
///   unread topics in course order, then the rest, least recently studied
///   first. A topic is not repeated until every topic of that subject has had
///   a turn in this plan; topics in [avoidTopicIds] go to the back.
List<ReminderPick> planRotation(
  List<RotationSubject> subjects,
  int count, {
  String? lastSubjectId,
  Set<String> avoidTopicIds = const {},
}) {
  final pool = [for (final s in subjects) if (s.topics.isNotEmpty) s];
  if (pool.isEmpty || count <= 0) return const [];

  final order = {for (var i = 0; i < pool.length; i++) pool[i].id: i};
  // Simulated "last studied" key: real times first, then a counter that
  // grows with each pick so picked subjects move to the back.
  final recency = <String, int>{
    for (final s in pool) s.id: s.lastStudied?.millisecondsSinceEpoch ?? -1 << 52,
  };
  var clock = 1 << 52;
  final used = <String, Set<String>>{for (final s in pool) s.id: <String>{}};
  final ranked = {for (final s in pool) s.id: _rankTopics(s.topics, avoidTopicIds)};

  final out = <ReminderPick>[];
  var prev = lastSubjectId;
  for (var i = 0; i < count; i++) {
    var candidates = pool.where((s) => s.id != prev).toList();
    if (candidates.isEmpty) candidates = pool;
    candidates.sort((a, b) {
      final r = recency[a.id]!.compareTo(recency[b.id]!);
      if (r != 0) return r;
      final w = b.weakCount.compareTo(a.weakCount);
      if (w != 0) return w;
      return order[a.id]!.compareTo(order[b.id]!);
    });
    final s = candidates.first;
    final topics = ranked[s.id]!;
    final seen = used[s.id]!;
    if (seen.length >= topics.length) seen.clear();
    final t = topics.firstWhere((t) => !seen.contains(t.id));
    seen.add(t.id);
    out.add(ReminderPick(s.id, t.id));
    recency[s.id] = clock++;
    prev = s.id;
  }
  return out;
}

List<RotationTopic> _rankTopics(List<RotationTopic> topics, Set<String> avoid) {
  int group(RotationTopic t) => t.weak ? 0 : (!t.read ? 1 : 2);
  final indexed = [for (var i = 0; i < topics.length; i++) (i, topics[i])];
  indexed.sort((a, b) {
    final av = avoid.contains(a.$2.id) ? 1 : 0;
    final bv = avoid.contains(b.$2.id) ? 1 : 0;
    if (av != bv) return av - bv;
    final g = group(a.$2).compareTo(group(b.$2));
    if (g != 0) return g;
    switch (group(a.$2)) {
      case 0:
        final c = (a.$2.accuracy ?? 1).compareTo(b.$2.accuracy ?? 1);
        if (c != 0) return c;
      case 2:
        final at = a.$2.lastStudied?.millisecondsSinceEpoch ?? 0;
        final bt = b.$2.lastStudied?.millisecondsSinceEpoch ?? 0;
        if (at != bt) return at.compareTo(bt);
    }
    return a.$1.compareTo(b.$1);
  });
  return [for (final e in indexed) e.$2];
}
