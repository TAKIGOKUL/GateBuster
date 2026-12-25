import '../models/attempt.dart';
import '../models/content.dart';
import '../services/links.dart';
import '../services/tips_service.dart';
import '../state/app_state.dart';
import '../theme.dart';
import '../ui.dart';
import '../utils/text_utils.dart';
import 'common.dart';
import 'countdown_ring.dart';
import 'question_card.dart';

/// Study tab: one topper tip, rotating on every app start, in italic serif
/// with a credit line. Shows nothing when tips.json is missing or empty.
class TipCard extends StatelessWidget {
  const TipCard({super.key});

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<void>(
      future: TipsService.ensureLoaded(),
      builder: (context, snap) {
        final tip = TipsService.current;
        if (tip == null) return const SizedBox.shrink();
        final theme = Theme.of(context);
        final c = AppColors.of(context);
        return GroupCard(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 8, 6),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                IconBadge(icon: Icons.format_quote_rounded, color: c.warm, size: 32),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Semantics(label: 'Topper tip', child: const SizedBox.shrink()),
                      Text(tip.text, maxLines: 4, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 14, height: 1.45, fontWeight: FontWeight.w500, color: theme.colorScheme.onSurface)),
                      Row(
                        children: [
                          Expanded(
                            child: Text(tip.credit.isEmpty ? '' : tip.credit, style: TextStyle(fontSize: 12.5, color: c.muted)),
                          ),
                          if (tip.hasSource)
                            IconButton(
                              tooltip: 'Source',
                              visualDensity: VisualDensity.compact,
                              onPressed: () => openExternal(context, tip.source!),
                              icon: Icon(Icons.north_east_rounded, size: 17, color: c.muted),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ]);
      },
    );
  }
}

/// Reader: due review questions for a topic, shown at the top of its past
/// questions panel and marked "Review".
class ReviewDueTiles extends StatefulWidget {
  final String topicId;
  const ReviewDueTiles({super.key, required this.topicId});

  @override
  State<ReviewDueTiles> createState() => _ReviewDueTilesState();
}

class _ReviewDueTilesState extends State<ReviewDueTiles> {
  // Questions stay listed while the page is open, even after answering
  // moves them out of today's queue, so the feedback stays visible.
  final List<String> _shown = [];

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    return ListenableBuilder(
      listenable: app.practice,
      builder: (context, _) {
        for (final q in app.practice.dueQuestions(topicId: widget.topicId)) {
          if (!_shown.contains(q.id)) _shown.add(q.id);
        }
        final due = [for (final id in _shown) ?app.content.question(id)];
        if (due.isEmpty) return const SizedBox.shrink();
        final theme = Theme.of(context);
        final c = AppColors.of(context);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final q in due)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Card(
                  color: Color.alphaBlend(c.cool.withValues(alpha: 0.10), theme.colorScheme.surface),
                  clipBehavior: Clip.antiAlias,
                  child: Theme(
                    data: theme.copyWith(dividerColor: Colors.transparent),
                    child: ExpansionTile(
                      key: PageStorageKey('review-${q.id}'),
                      maintainState: true,
                      tilePadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                      childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 18),
                      leading: Icon(Icons.event_repeat_rounded, color: c.cool),
                      title: Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Pill('Review', color: theme.colorScheme.tertiaryContainer),
                          Text(q.kind == QKind.pyq ? q.pyqLabel : 'Practice · ${q.typeLabel}', style: theme.textTheme.titleSmall),
                        ],
                      ),
                      subtitle: Text(
                        markdownToPlain(q.q).replaceAll('\n', ' '),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: c.muted, fontSize: 13.5),
                      ),
                      children: [QuestionBody(question: q, showMeta: false)],
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

/// Over-time numbers for a list of attempts.
class OverTimeStats {
  final int total; // over-time answers
  final int wrong;
  final String? slowestTopicId;
  final int slowestTopicCount;
  const OverTimeStats(this.total, this.wrong, this.slowestTopicId, this.slowestTopicCount);

  factory OverTimeStats.of(List<Attempt> list) {
    final over = list.where((a) => a.overTime).toList();
    final byTopic = <String, int>{};
    for (final a in over) {
      byTopic[a.topicId] = (byTopic[a.topicId] ?? 0) + 1;
    }
    String? top;
    var n = 0;
    byTopic.forEach((k, v) {
      if (v > n) {
        top = k;
        n = v;
      }
    });
    return OverTimeStats(over.length, over.where((a) => !a.correct).length, top, n);
  }
}

/// Progress: a line about answers that ran past GATE pace, for the
/// Weaknesses card. Shows nothing when there are none.
class OverTimeInsight extends StatelessWidget {
  final List<Attempt> attempts;
  const OverTimeInsight({super.key, required this.attempts});

  @override
  Widget build(BuildContext context) {
    final s = OverTimeStats.of(attempts);
    if (s.total == 0) return const SizedBox.shrink();
    final app = AppScope.of(context);
    final c = AppColors.of(context);
    final topic = s.slowestTopicId == null ? null : app.content.topic(s.slowestTopicId!);
    final timed = attempts.length;
    final share = timed == 0 ? 0.0 : s.total / timed;
    return Padding(
      padding: const EdgeInsets.only(top: 6, bottom: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.hourglass_bottom_rounded, size: 18, color: overTimeColor(context)),
              const SizedBox(width: 6),
              const Expanded(child: Text('Over time')),
              Text('${s.total} · ${s.wrong} wrong', style: TextStyle(color: c.muted, fontSize: 13)),
            ],
          ),
          const SizedBox(height: 4),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(value: share.clamp(0.0, 1.0), minHeight: 4, color: overTimeColor(context)),
          ),
          const SizedBox(height: 6),
          Text(
            '${plural(s.total, 'answer')} went past the GATE pace of 2:46'
            '${topic != null && s.slowestTopicCount > 1 ? ', most often in ${topic.title} (${s.slowestTopicCount})' : ''}. '
            'Practise those under the timer.',
            style: TextStyle(color: c.muted, fontSize: 13.5, height: 1.45),
          ),
        ],
      ),
    );
  }
}

/// Settings: practice options (timed-session size and swipe direction).
class PracticeSettingsGroup extends StatelessWidget {
  const PracticeSettingsGroup({super.key});

  @override
  Widget build(BuildContext context) {
    final store = AppScope.of(context).practice;
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) => SettingsGroup('Practice', children: [
        SettingBlock(
          icon: Icons.timer_outlined,
          title: 'Timed session',
          subtitle: store.sessionSize == 20 ? '20 questions · 55 min' : '25 questions · 69 min',
          trailing: PillToggle<int>(
            compact: true,
            expand: false,
            items: const [(20, '20'), (25, '25')],
            value: store.sessionSize,
            onChanged: (v) => store.sessionSize = v,
          ),
        ),
        SettingBlock(
          icon: Icons.swipe_outlined,
          title: 'Swap flashcard swipe',
          subtitle: store.swapSwipe ? 'Left mastered, right repeat' : 'Right mastered, left repeat',
          trailing: Switch(value: store.swapSwipe, onChanged: (v) => store.swapSwipe = v),
          onTap: () => store.swapSwipe = !store.swapSwipe,
        ),
      ]),
    );
  }
}
