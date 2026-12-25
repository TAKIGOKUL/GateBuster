import 'dart:math' as math;

import '../models/attempt.dart';

class DailyPoint {
  final DateTime day;
  final int total;
  final int correct;
  const DailyPoint(this.day, this.total, this.correct);
  double get pct => total == 0 ? 0 : correct * 100 / total;
}

class RollingPoint {
  final DateTime at;
  final double pct;
  const RollingPoint(this.at, this.pct);
}

enum TrendKind { rising, falling, steady, unknown }

class Trend {
  final TrendKind kind;
  final double changePp; // percentage points over the range
  const Trend(this.kind, this.changePp);

  String get label => switch (kind) {
        TrendKind.rising => 'Rising',
        TrendKind.falling => 'Falling',
        TrendKind.steady => 'Steady',
        TrendKind.unknown => 'Not enough data yet',
      };
}

DateTime dayOf(DateTime t) => DateTime(t.year, t.month, t.day);

List<Attempt> attemptsFrom(List<Attempt> all, DateTime? from) =>
    from == null ? List.of(all) : all.where((a) => !a.at.isBefore(dayOf(from))).toList();

List<DailyPoint> dailyAccuracy(List<Attempt> list) {
  final map = <DateTime, List<int>>{};
  for (final a in list) {
    final d = dayOf(a.at);
    final v = map.putIfAbsent(d, () => [0, 0]);
    v[0]++;
    if (a.correct) v[1]++;
  }
  final days = map.keys.toList()..sort();
  return [for (final d in days) DailyPoint(d, map[d]![0], map[d]![1])];
}

/// Rolling accuracy over the last [window] attempts, one point per attempt.
List<RollingPoint> rollingAccuracy(List<Attempt> list, {int window = 7}) {
  final out = <RollingPoint>[];
  var sum = 0;
  for (var i = 0; i < list.length; i++) {
    sum += list[i].correct ? 1 : 0;
    if (i >= window) sum -= list[i - window].correct ? 1 : 0;
    final n = math.min(i + 1, window);
    out.add(RollingPoint(list[i].at, sum * 100 / n));
  }
  return out;
}

/// The rolling average as it stood at the end of each day.
List<RollingPoint> rollingByDay(List<Attempt> list, {int window = 7}) {
  final all = rollingAccuracy(list, window: window);
  final out = <RollingPoint>[];
  for (var i = 0; i < all.length; i++) {
    final last = i == all.length - 1 || dayOf(all[i + 1].at) != dayOf(all[i].at);
    if (last) out.add(RollingPoint(dayOf(all[i].at).add(const Duration(hours: 12)), all[i].pct));
  }
  return out;
}

/// Least-squares slope of y over x.
double _slope(List<double> xs, List<double> ys) {
  final n = xs.length;
  if (n < 2) return 0;
  final mx = xs.reduce((a, b) => a + b) / n;
  final my = ys.reduce((a, b) => a + b) / n;
  var num = 0.0, den = 0.0;
  for (var i = 0; i < n; i++) {
    num += (xs[i] - mx) * (ys[i] - my);
    den += (xs[i] - mx) * (xs[i] - mx);
  }
  return den == 0 ? 0 : num / den;
}

/// Trend of accuracy across the range: a least-squares line through the
/// daily accuracy (or through single attempts when all are on one day).
Trend accuracyTrend(List<Attempt> list) {
  final daily = dailyAccuracy(list);
  double change;
  if (daily.length >= 2) {
    final first = daily.first.day;
    final xs = [for (final d in daily) d.day.difference(first).inHours / 24.0];
    final ys = [for (final d in daily) d.pct];
    change = _slope(xs, ys) * (xs.last - xs.first);
  } else if (list.length >= 6) {
    final xs = [for (var i = 0; i < list.length; i++) i.toDouble()];
    final ys = [for (final a in list) a.correct ? 100.0 : 0.0];
    change = _slope(xs, ys) * (list.length - 1);
  } else {
    return const Trend(TrendKind.unknown, 0);
  }
  change = change.clamp(-100, 100).toDouble();
  if (change >= 3) return Trend(TrendKind.rising, change);
  if (change <= -3) return Trend(TrendKind.falling, change);
  return Trend(TrendKind.steady, change);
}

class TagStat {
  final MistakeTag tag;
  final int count;
  const TagStat(this.tag, this.count);
}

/// Mistake tags by count (largest first), plus how many mistakes are untagged.
(List<TagStat>, int untagged) tagStats(List<Attempt> list) {
  final counts = <MistakeTag, int>{};
  var untagged = 0;
  for (final a in list) {
    if (a.correct) continue;
    if (a.tag == null) {
      untagged++;
    } else {
      counts[a.tag!] = (counts[a.tag!] ?? 0) + 1;
    }
  }
  final stats = [for (final e in counts.entries) TagStat(e.key, e.value)]..sort((a, b) => b.count.compareTo(a.count));
  return (stats, untagged);
}

/// "Your most common slip lately is calculation errors, 6 of the last 15 mistakes."
String? mistakeCallout(List<Attempt> all, {int lastN = 15}) {
  final mistakes = all.where((a) => !a.correct).toList();
  if (mistakes.isEmpty) return null;
  final recent = mistakes.sublist(math.max(0, mistakes.length - lastN));
  final (stats, _) = tagStats(recent);
  if (stats.isEmpty) return null;
  final top = stats.first;
  final tie = stats.length > 1 && stats[1].count == top.count;
  final n = recent.length;
  final of = n == 1 ? 'your only mistake so far' : '${top.count} of the last $n mistakes';
  if (tie) {
    return 'Your most common slips lately are ${top.tag.plural} and ${stats[1].tag.plural}, ${top.count} each of the last $n mistakes.';
  }
  return 'Your most common slip lately is ${top.tag.plural}, $of.';
}

class TopicStat {
  final String topicId;
  final int total;
  final int correct;
  const TopicStat(this.topicId, this.total, this.correct);
  double get pct => total == 0 ? 0 : correct * 100 / total;
}

/// Lowest-accuracy topics with at least [minAttempts] attempts.
List<TopicStat> weakestTopics(List<Attempt> list, {int minAttempts = 3, int limit = 5}) {
  final map = <String, List<int>>{};
  for (final a in list) {
    final v = map.putIfAbsent(a.topicId, () => [0, 0]);
    v[0]++;
    if (a.correct) v[1]++;
  }
  final out = [
    for (final e in map.entries)
      if (e.value[0] >= minAttempts && e.value[1] < e.value[0]) TopicStat(e.key, e.value[0], e.value[1]),
  ]..sort((a, b) => a.pct != b.pct ? a.pct.compareTo(b.pct) : b.total.compareTo(a.total));
  return out.take(limit).toList();
}
