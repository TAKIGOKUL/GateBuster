import 'package:flutter_test/flutter_test.dart';
import 'package:gate_study/services/reminder_plan.dart';

String hm(DateTime t) => '${t.day}@${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

void main() {
  group('reminderSlots', () {
    test('default window 08:00–22:00 every 3 h', () {
      final from = DateTime(2026, 12, 25, 6, 0);
      final slots = reminderSlots(from: from, startMinute: 8 * 60, endMinute: 22 * 60, intervalHours: 3, days: 1);
      expect(slots.map(hm), ['25@08:00', '25@11:00', '25@14:00', '25@17:00', '25@20:00']);
    });

    test('only slots after now, and the window end itself is included', () {
      final from = DateTime(2026, 12, 25, 15, 30);
      final slots = reminderSlots(from: from, startMinute: 9 * 60, endMinute: 21 * 60, intervalHours: 4, days: 2);
      expect(slots.map(hm), ['25@17:00', '25@21:00', '26@09:00', '26@13:00', '26@17:00', '26@21:00']);
    });

    test('window crossing midnight continues into the next day', () {
      final from = DateTime(2026, 12, 25, 12, 0);
      final slots = reminderSlots(from: from, startMinute: 20 * 60, endMinute: 2 * 60, intervalHours: 2, days: 2);
      expect(slots.map(hm), ['25@20:00', '25@22:00', '26@00:00', '26@02:00', '26@20:00', '26@22:00', '27@00:00', '27@02:00']);
    });

    test("after midnight, the rest of yesterday's window still rings", () {
      final from = DateTime(2026, 12, 26, 0, 30);
      final slots = reminderSlots(from: from, startMinute: 22 * 60, endMinute: 3 * 60, intervalHours: 1, days: 1);
      expect(slots.map(hm), ['26@01:00', '26@02:00', '26@03:00', '26@22:00', '26@23:00', '27@00:00', '27@01:00', '27@02:00', '27@03:00']);
    });

    test('interval longer than the window gives one call per window', () {
      final from = DateTime(2026, 12, 25, 0, 0);
      final slots = reminderSlots(from: from, startMinute: 18 * 60, endMinute: 20 * 60, intervalHours: 6, days: 3);
      expect(slots.map(hm), ['25@18:00', '26@18:00', '27@18:00']);
    });

    test('start equal to end means the whole day, without duplicates', () {
      final from = DateTime(2026, 12, 25, 0, 0);
      final slots = reminderSlots(from: from, startMinute: 0, endMinute: 0, intervalHours: 6, days: 2);
      expect(slots.map(hm), ['25@06:00', '25@12:00', '25@18:00', '26@00:00', '26@06:00', '26@12:00', '26@18:00']);
      expect(slots.toSet().length, slots.length);
    });

    test('interval is clamped and max limits the count', () {
      final from = DateTime(2026, 12, 25, 0, 0);
      final slots = reminderSlots(from: from, startMinute: 0, endMinute: 23 * 60 + 59, intervalHours: 1, days: 5, max: 10);
      expect(slots.length, 10);
      for (var i = 1; i < slots.length; i++) {
        expect(slots[i].isAfter(slots[i - 1]), isTrue);
      }
    });

    test('odd minutes are kept', () {
      final from = DateTime(2026, 12, 25, 7, 0);
      final slots = reminderSlots(from: from, startMinute: 7 * 60 + 45, endMinute: 12 * 60, intervalHours: 2, days: 1);
      expect(slots.map(hm), ['25@07:45', '25@09:45', '25@11:45']);
    });
  });

  group('planRotation', () {
    final now = DateTime(2026, 12, 25, 12);
    List<RotationTopic> topics(String p, int n) => [for (var i = 1; i <= n; i++) RotationTopic('$p$i')];

    test('never the same subject twice in a row and walks through all subjects', () {
      final subjects = [
        RotationSubject('algo', topics('a', 3), lastStudied: now.subtract(const Duration(hours: 1))),
        RotationSubject('pds', topics('p', 3), lastStudied: now.subtract(const Duration(days: 3))),
        RotationSubject('os', topics('o', 3)), // never studied
        RotationSubject('dbms', topics('d', 3), lastStudied: now.subtract(const Duration(days: 1))),
      ];
      final plan = planRotation(subjects, 12);
      expect(plan.length, 12);
      // Least recently studied first: never, 3 days, 1 day, 1 hour.
      expect(plan.take(4).map((p) => p.subjectId), ['os', 'pds', 'dbms', 'algo']);
      for (var i = 1; i < plan.length; i++) {
        expect(plan[i].subjectId, isNot(plan[i - 1].subjectId));
      }
      // Every subject gets three calls in twelve.
      final counts = <String, int>{};
      for (final p in plan) {
        counts[p.subjectId] = (counts[p.subjectId] ?? 0) + 1;
      }
      expect(counts.values.toSet(), {3});
    });

    test('respects the subject of the call that rang last', () {
      final subjects = [
        RotationSubject('os', topics('o', 2)),
        RotationSubject('pds', topics('p', 2), lastStudied: now),
      ];
      final plan = planRotation(subjects, 3, lastSubjectId: 'os');
      expect(plan.map((p) => p.subjectId), ['pds', 'os', 'pds']);
    });

    test('weak topics come first inside a subject, weakest first', () {
      final subjects = [
        RotationSubject('algo', const [
          RotationTopic('sorting', read: true, attempts: 5, accuracy: 0.8),
          RotationTopic('graphs', read: true, attempts: 4, accuracy: 0.5),
          RotationTopic('dp', read: true, attempts: 6, accuracy: 0.2),
          RotationTopic('greedy'), // unread
          RotationTopic('hashing', attempts: 2, accuracy: 0.0), // too few answers to call weak
        ]),
      ];
      final plan = planRotation(subjects, 5);
      expect(plan.map((p) => p.topicId), ['dp', 'graphs', 'greedy', 'hashing', 'sorting']);
    });

    test('a subject with weak topics wins a tie on recency', () {
      final subjects = [
        RotationSubject('a', topics('a', 2)),
        RotationSubject('b', const [RotationTopic('b1', attempts: 3, accuracy: 0.0)]),
      ];
      expect(planRotation(subjects, 1).single.subjectId, 'b');
    });

    test('topics do not repeat until the subject has had them all', () {
      final subjects = [
        RotationSubject('x', topics('x', 3)),
        RotationSubject('y', topics('y', 1)),
      ];
      final plan = planRotation(subjects, 8);
      final xs = plan.where((p) => p.subjectId == 'x').map((p) => p.topicId).toList();
      expect(xs, ['x1', 'x2', 'x3', 'x1']);
      expect(plan.where((p) => p.subjectId == 'y').map((p) => p.topicId).toSet(), {'y1'});
    });

    test('a single subject is allowed to repeat', () {
      final plan = planRotation([RotationSubject('only', topics('t', 2))], 3, lastSubjectId: 'only');
      expect(plan.map((p) => p.subjectId), ['only', 'only', 'only']);
      expect(plan.map((p) => p.topicId), ['t1', 't2', 't1']);
    });

    test('subjects without topics are skipped; empty input gives no plan', () {
      expect(planRotation(const [RotationSubject('empty', [])], 3), isEmpty);
      final plan = planRotation([const RotationSubject('empty', []), RotationSubject('s', topics('s', 1))], 2);
      expect(plan.map((p) => p.subjectId), ['s', 's']);
    });

    test('least recently studied read topics come before recent ones', () {
      final subjects = [
        RotationSubject('s', [
          RotationTopic('recent', read: true, lastStudied: now),
          RotationTopic('old', read: true, lastStudied: now.subtract(const Duration(days: 9))),
        ]),
      ];
      expect(planRotation(subjects, 1).single.topicId, 'old');
    });
  });
}
