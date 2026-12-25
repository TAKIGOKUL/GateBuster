/// Spaced repetition for missed questions and "repeat" flashcards.
///
/// A miss (wrong answer, "Show answer" or a flashcard sent back) puts the item
/// in the queue, due one day later. Each correct review on or after the due
/// day moves it to the next interval: 1 → 3 → 7 → 14 days; a correct review
/// at the 14-day step graduates it out of the queue. A wrong review at any
/// time resets it to 1 day. Correct answers before the due day change nothing.
library;

const reviewIntervalsDays = [1, 3, 7, 14];

DateTime _day(DateTime t) => DateTime(t.year, t.month, t.day);

/// Calendar-day arithmetic that ignores daylight-saving shifts.
DateTime addDays(DateTime t, int days) => DateTime(t.year, t.month, t.day + days);

class ReviewItem {
  final String id; // a question id, or a flashcard id ("kp:…")
  final int stage; // index into [reviewIntervalsDays]
  final DateTime due; // start of the due day
  final DateTime added;
  final int lapses; // how many times it was missed

  const ReviewItem({required this.id, required this.stage, required this.due, required this.added, this.lapses = 1});

  int get intervalDays => reviewIntervalsDays[stage.clamp(0, reviewIntervalsDays.length - 1)];

  bool isDue(DateTime now) => !_day(due).isAfter(_day(now));

  Map<String, dynamic> toJson() => {
        'id': id,
        's': stage,
        'd': due.millisecondsSinceEpoch,
        'a': added.millisecondsSinceEpoch,
        'l': lapses,
      };

  factory ReviewItem.fromJson(Map<String, dynamic> j) => ReviewItem(
        id: (j['id'] ?? '').toString(),
        stage: ((j['s'] as num?)?.toInt() ?? 0).clamp(0, reviewIntervalsDays.length - 1),
        due: DateTime.fromMillisecondsSinceEpoch((j['d'] as num?)?.toInt() ?? 0),
        added: DateTime.fromMillisecondsSinceEpoch((j['a'] as num?)?.toInt() ?? 0),
        lapses: (j['l'] as num?)?.toInt() ?? 1,
      );
}

/// The new state of an item after a result at time [at]. Returns null when
/// the item leaves (or never enters) the queue.
ReviewItem? applyReview(ReviewItem? item, {required String id, required bool correct, required DateTime at}) {
  if (!correct) {
    return ReviewItem(
      id: id,
      stage: 0,
      due: addDays(_day(at), reviewIntervalsDays[0]),
      added: item?.added ?? at,
      lapses: (item?.lapses ?? 0) + 1,
    );
  }
  if (item == null) return null; // a correct answer never adds an item
  if (!item.isDue(at)) return item; // early correct answers don't count
  final next = item.stage + 1;
  if (next >= reviewIntervalsDays.length) return null; // graduated
  return ReviewItem(
    id: id,
    stage: next,
    due: addDays(_day(at), reviewIntervalsDays[next]),
    added: item.added,
    lapses: item.lapses,
  );
}
