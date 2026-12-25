import '../models/content.dart';
import '../state/app_state.dart';
import '../theme.dart';
import '../ui.dart';
import '../utils/spaced_repetition.dart';
import '../utils/stats.dart';
import '../widgets/accuracy_chart.dart';
import '../widgets/common.dart';
import '../widgets/question_card.dart';
import 'flashcards_screen.dart';
import 'progress_screen.dart';
import 'reader_screen.dart';
import 'session_setup_screen.dart';

/// Review tab: questions due in the spaced-repetition queue, one at a time.
class ReviewDeck extends StatefulWidget {
  /// Shows the 30-day accuracy graph under the counts (the Review page).
  final bool showProgress;

  /// Laid out as a plain column inside another scrolling page (Practice).
  final bool embedded;
  const ReviewDeck({super.key, this.showProgress = false, this.embedded = false});

  @override
  State<ReviewDeck> createState() => _ReviewDeckState();
}

class _ReviewDeckState extends State<ReviewDeck> with AutomaticKeepAliveClientMixin {
  // A snapshot, so cards do not vanish while you answer them.
  List<String>? _ids;
  int _index = 0;
  final Map<String, bool> _session = {};

  @override
  bool get wantKeepAlive => true;

  void _refresh() => setState(() {
    _ids = null;
    _index = 0;
    _session.clear();
  });

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final app = AppScope.of(context);
    final store = app.practice;
    final theme = Theme.of(context);
    final c = AppColors.of(context);
    final dueNow = store.dueQuestions();
    _ids ??= [for (final q in dueNow) q.id];
    final deck = [for (final id in _ids!) ?app.content.question(id)];
    final upcoming = store.queue.where((e) => !e.isDue(DateTime.now())).toList();
    final dueCards = store.dueCardIds().length;
    final fresh = dueNow.where((q) => !_ids!.contains(q.id)).length;

    final header = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        GroupCard(
          dividerIndent: 0,
          children: [
            Padding(
              padding: const EdgeInsets.all(Space.l),
              child: Row(
                children: [
                  Expanded(
                    child: StatCell(value: '${dueNow.length}', label: 'due now', color: dueNow.isEmpty ? null : c.warmText),
                  ),
                  Expanded(
                    child: StatCell(value: '${upcoming.length}', label: 'coming later'),
                  ),
                  Expanded(
                    child: StatCell(value: '$dueCards', label: 'cards due'),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(Space.l, Space.m, Space.l, Space.m),
              child: Row(
                children: [
                  Icon(Icons.event_repeat_rounded, size: 17, color: c.muted),
                  const SizedBox(width: Space.s),
                  Expanded(
                    child: Text('Misses return after 1, 3, 7 and 14 days', style: TextStyle(color: c.muted, fontSize: 13)),
                  ),
                ],
              ),
            ),
          ],
        ),
        if (dueCards > 0 || fresh > 0) ...[
          const SizedBox(height: Space.m),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (dueCards > 0)
                SelectChip(
                  label: '${plural(dueCards, 'flashcard')} due',
                  icon: Icons.style_outlined,
                  selected: false,
                  onTap: () => Navigator.of(context).push(FlashcardsScreen.route()),
                ),
              if (fresh > 0) SelectChip(label: '$fresh more due', icon: Icons.refresh_rounded, selected: false, onTap: _refresh),
            ],
          ),
        ],
        if (widget.showProgress && !widget.embedded) const _ProgressPeek(),
        const SizedBox(height: Space.l),
      ],
    );

    Widget body;
    if (deck.isEmpty || _index >= deck.length) {
      final finished = deck.isNotEmpty;
      final right = _session.values.where((v) => v).length;
      body = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          GroupCard(
            children: [
              EmptyState(
                icon: finished ? Icons.task_alt_rounded : Icons.spa_outlined,
                title: finished ? 'Reviews done for now' : 'Nothing due today',
                message: finished ? '$right of ${_session.length} right' : (upcoming.isEmpty ? null : 'Next on ${shortDate(upcoming.first.due)}'),
                action: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  alignment: WrapAlignment.center,
                  children: [
                    if (finished) OutlinedButton(onPressed: _refresh, child: const Text('Check again')),
                    if (!widget.embedded)
                      FilledButton.tonalIcon(
                        onPressed: () => Navigator.of(context).push(SessionSetupScreen.route()),
                        icon: const Icon(Icons.timer_outlined),
                        label: const Text('Timed session'),
                      ),
                  ],
                ),
              ),
            ],
          ),
          if (upcoming.isNotEmpty) ...[
            const SectionLabel('Coming up'),
            GroupCard(children: [for (final it in upcoming.take(8)) _UpcomingRow(item: it)]),
          ],
        ],
      );
    } else {
      final q = deck[_index];
      final topic = app.content.topic(q.topicId);
      final item = store.item(q.id);
      body = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text(
                '${_index + 1}',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: theme.colorScheme.onSurface,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              Text(
                ' / ${deck.length}',
                style: TextStyle(fontSize: 15, color: c.muted, fontFeatures: const [FontFeature.tabularFigures()]),
              ),
              const SizedBox(width: Space.m),
              Expanded(child: ThinBar(value: (_index + 1) / deck.length)),
              if (item != null) ...[
                const SizedBox(width: Space.m),
                Text('step ${item.stage + 1}/${reviewIntervalsDays.length}', style: TextStyle(color: c.muted, fontSize: 12.5)),
              ],
              if (topic != null)
                IconButton(
                  tooltip: 'Open notes: ${topic.title}',
                  visualDensity: VisualDensity.compact,
                  onPressed: () => Navigator.of(context).push(ReaderScreen.route(topic.id)),
                  icon: Icon(Icons.menu_book_outlined, size: 19, color: c.muted),
                ),
            ],
          ),
          const SizedBox(height: Space.s),
          QuestionCard(key: ValueKey('review-${q.id}'), question: q, title: null, onAttempt: (a) => setState(() => _session[q.id] = a.correct)),
          const SizedBox(height: Space.l),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _index > 0 ? () => setState(() => _index--) : null,
                  icon: const Icon(Icons.arrow_back_rounded, size: 18),
                  label: const Text('Previous'),
                ),
              ),
              const SizedBox(width: Space.m),
              Expanded(
                child: FilledButton.icon(
                  onPressed: () => setState(() => _index++),
                  icon: Icon(_index == deck.length - 1 ? Icons.flag_outlined : Icons.arrow_forward_rounded, size: 18),
                  label: Text(_index == deck.length - 1 ? 'Finish' : 'Next'),
                ),
              ),
            ],
          ),
        ],
      );
    }

    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [header, body, if (widget.showProgress && widget.embedded) const _ProgressPeek()],
    );
    if (widget.embedded) return content;
    return ListView(
      padding: pagePadding(context).copyWith(top: Space.xs, bottom: pageEndSpace(context)),
      children: [CenteredColumn(child: content)],
    );
  }
}

class _UpcomingRow extends StatelessWidget {
  final ReviewItem item;
  const _UpcomingRow({required this.item});

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final c = AppColors.of(context);
    final q = app.content.question(item.id);
    final title = q != null ? (q.kind == QKind.pyq ? q.pyqLabel : 'Practice · ${q.typeLabel}') : 'Flashcard';
    final topic = app.content.topic(q?.topicId ?? item.id.split(':').elementAtOrNull(1) ?? '');
    return Padding(
      padding: const EdgeInsets.fromLTRB(Space.l, 12, Space.l, 12),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w500, color: Theme.of(context).colorScheme.onSurface),
                ),
                if (topic != null)
                  Text(
                    topic.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12.5, color: c.muted),
                  ),
              ],
            ),
          ),
          const SizedBox(width: Space.m),
          Text(
            shortDate(item.due),
            style: TextStyle(color: c.muted, fontSize: 13, fontFeatures: const [FontFeature.tabularFigures()]),
          ),
        ],
      ),
    );
  }
}

/// [ReviewDeck] on its own page (from the Home card).
class ReviewScreen extends StatelessWidget {
  const ReviewScreen({super.key});

  static Route<void> route() => MaterialPageRoute(builder: (_) => const ReviewScreen());

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Review')),
    body: const ReviewDeck(showProgress: true),
  );
}

/// Last 30 days of accuracy as a small graph, with the full Progress page
/// one tap away.
class _ProgressPeek extends StatelessWidget {
  const _ProgressPeek();

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final c = AppColors.of(context);
    final from = dayOf(DateTime.now()).subtract(const Duration(days: 29));
    final list = attemptsFrom(app.attempts, from);
    final t = accuracyTrend(list);
    final pp = t.changePp.abs().toStringAsFixed(t.changePp.abs() < 10 ? 1 : 0);
    final sentence = switch (t.kind) {
      TrendKind.rising => 'Rising, up about $pp points',
      TrendKind.falling => 'Falling, down about $pp points',
      TrendKind.steady => 'Steady, within $pp points',
      TrendKind.unknown => 'A trend shows after a few days of answers',
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionLabel(
          'Progress, last 30 days',
          trailing: TextButton(
            onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const ProgressScreen())),
            child: const Text('Details'),
          ),
        ),
        SoftCard(
          child: list.isEmpty
              ? Text('Answer a few questions and your accuracy graph shows here', style: TextStyle(color: c.muted, fontSize: 13.5))
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(sentence, style: TextStyle(color: c.muted, fontSize: 13.5)),
                    const SizedBox(height: Space.m),
                    AccuracyChart(daily: dailyAccuracy(list), rolling: rollingByDay(list), start: from, end: DateTime.now(), height: 170),
                  ],
                ),
        ),
      ],
    );
  }
}
