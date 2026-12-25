import '../models/attempt.dart';
import '../models/content.dart';
import '../state/app_state.dart';
import '../theme.dart';
import '../ui.dart';
import '../utils/stats.dart';
import '../utils/text_utils.dart';
import '../widgets/accuracy_chart.dart';
import '../widgets/common.dart';
import '../widgets/mistake_tags.dart';
import '../widgets/practice_widgets.dart' show OverTimeInsight;
import '../widgets/question_card.dart';
import 'practice_screen.dart';
import 'reader_screen.dart';
import 'saved_screen.dart' show SavedScreen;

enum _Range { week, month, all, custom }

/// Accuracy over time, mistake patterns and weakest topics.
class ProgressScreen extends StatefulWidget {
  /// Set inside the Practice tab: shows a switch back to Practice.
  final VoidCallback? onBack;
  const ProgressScreen({super.key, this.onBack});

  @override
  State<ProgressScreen> createState() => _ProgressScreenState();
}

class _ProgressScreenState extends State<ProgressScreen> {
  _Range _range = _Range.month;
  DateTime? _customFrom;
  bool _allMistakes = false;

  DateTime? get _from {
    final today = dayOf(DateTime.now());
    return switch (_range) {
      _Range.week => today.subtract(const Duration(days: 6)),
      _Range.month => today.subtract(const Duration(days: 29)),
      _Range.all => null,
      _Range.custom => _customFrom,
    };
  }

  Future<void> _pickCustom() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _customFrom ?? now.subtract(const Duration(days: 14)),
      firstDate: DateTime(now.year - 2),
      lastDate: now,
      helpText: 'Show progress from',
    );
    if (picked != null) {
      setState(() {
        _customFrom = picked;
        _range = _Range.custom;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final c = AppColors.of(context);
    final list = attemptsFrom(app.attempts, _from);
    final daily = dailyAccuracy(list);
    final rolling = rollingByDay(list);
    final trend = accuracyTrend(list);
    final correct = list.where((a) => a.correct).length;
    final start = _from ?? (list.isEmpty ? DateTime.now() : list.first.at);

    final embedded = widget.onBack != null;
    final saved = RingIconButton(
      tooltip: 'Saved highlights and bookmarks',
      onPressed: () => Navigator.of(context).push(SavedScreen.route()),
      icon: Icons.bookmarks_outlined,
    );
    return Scaffold(
      backgroundColor: embedded ? Colors.transparent : null,
      appBar: embedded
          ? null
          : AppBar(title: const Text('Progress'), actions: [saved, SizedBox(width: pagePadding(context).right - 4)]),
      body: SafeArea(
        bottom: false,
        top: embedded,
        child: ListView(
        padding: pagePadding(context).copyWith(top: Space.l, bottom: pageEndSpace(context)),
        children: [
          CenteredColumn(
            maxWidth: 860,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (embedded) ...[
                  PageHeader('Progress', actions: [
                    saved,
                    RingIconButton(tooltip: 'Back to practice', onPressed: widget.onBack!, icon: Icons.insights_rounded, active: true),
                  ]),
                  const SizedBox(height: Space.l),
                ],
                Row(
                  children: [
                    Expanded(
                      child: PillToggle<_Range>(
                        items: [
                          (_Range.week, '7 days'),
                          (_Range.month, '30 days'),
                          (_Range.all, 'All'),
                          if (_range == _Range.custom && _customFrom != null) (_Range.custom, 'From ${shortDate(_customFrom!)}'),
                        ],
                        value: _range,
                        onChanged: (r) => r == _Range.custom ? _pickCustom() : setState(() => _range = r),
                      ),
                    ),
                    const SizedBox(width: 10),
                    RingIconButton(
                      icon: Icons.calendar_today_outlined,
                      tooltip: 'Custom start',
                      active: _range == _Range.custom,
                      size: 42,
                      onPressed: _pickCustom,
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                if (app.attempts.isEmpty)
                  const GroupCard(children: [
                    EmptyState(
                      icon: Icons.insights_outlined,
                      title: 'No answers yet',
                      message: 'Your accuracy and mistake types show up here',
                    ),
                  ])
                else ...[
                  _summaryRow(context, list.length, correct, trend, overTime: list.where((a) => a.overTime).length),
                  const SectionLabel('Accuracy over time'),
                  SoftCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          list.isEmpty ? 'No answers in this range' : _trendSentence(trend),
                          style: TextStyle(color: c.muted, fontSize: 13.5),
                        ),
                        const SizedBox(height: Space.m),
                        AccuracyChart(daily: daily, rolling: rolling, start: start, end: DateTime.now()),
                      ],
                    ),
                  ),
                  const SectionLabel('Mistake types'),
                  _weaknesses(context, app, list),
                  const SectionLabel('Weakest topics'),
                  _weakTopics(context, app, list),
                  const SectionLabel('Recent mistakes'),
                  _mistakes(context, app, list),
                ],
              ],
            ),
          ),
        ],
      ),
      ),
    );
  }

  String _trendSentence(Trend t) {
    final pp = t.changePp.abs().toStringAsFixed(t.changePp.abs() < 10 ? 1 : 0);
    return switch (t.kind) {
      TrendKind.rising => 'Rising, up about $pp points',
      TrendKind.falling => 'Falling, down about $pp points',
      TrendKind.steady => 'Steady, within $pp points',
      TrendKind.unknown => 'A trend shows after a few days of answers',
    };
  }

  Widget _summaryRow(BuildContext context, int total, int correct, Trend trend, {int overTime = 0}) {
    final c = AppColors.of(context);
    final trendColor = switch (trend.kind) {
      TrendKind.rising => c.correct,
      TrendKind.falling => c.wrong,
      _ => c.muted,
    };
    final arrow = switch (trend.kind) {
      TrendKind.rising => Icons.north_east_rounded,
      TrendKind.falling => Icons.south_east_rounded,
      _ => Icons.east_rounded,
    };
    final sign = trend.changePp >= 0 ? '+' : '−';
    final acc = total == 0 ? 0.0 : correct / total;
    final trendText = trend.kind == TrendKind.unknown ? '–' : '$sign${trend.changePp.abs().toStringAsFixed(1)}';
    Widget cell(Widget child) => Expanded(child: Padding(padding: const EdgeInsets.all(Space.l), child: child));
    final divider = VerticalDivider(width: 1, thickness: 1, color: c.hairline);
    return GroupCard(dividerIndent: 0, children: [
      IntrinsicHeight(
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          cell(StatCell(value: total == 0 ? '–' : '${(acc * 100).round()}%', label: 'accuracy', color: c.warmText)),
          divider,
          cell(StatCell(value: '$correct/$total', label: 'right')),
        ]),
      ),
      IntrinsicHeight(
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          cell(Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Flexible(child: StatCell(value: trendText, label: 'trend, points', color: trendColor)),
              if (trend.kind != TrendKind.unknown) Padding(padding: const EdgeInsets.only(left: 4, top: 4), child: Icon(arrow, size: 18, color: trendColor)),
            ],
          )),
          divider,
          cell(StatCell(value: '$overTime', label: 'over time')),
        ]),
      ),
    ]);
  }

  Widget _weaknesses(BuildContext context, AppState app, List<Attempt> list) {
    final c = AppColors.of(context);
    final (stats, untagged) = tagStats(list);
    final tagged = stats.fold<int>(0, (a, s) => a + s.count);
    final callout = mistakeCallout(list);
    final mistakes = list.where((a) => !a.correct).length;
    return SoftCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (mistakes == 0)
            Text('No mistakes in this range', style: TextStyle(color: c.muted))
          else ...[
            Text(
              callout ?? 'Tag mistakes with "What went wrong?" to see your most common slip',
              style: const TextStyle(fontSize: 15, height: 1.45),
            ),
            const SizedBox(height: 14),
            for (final s in stats) _TagBar(stat: s, total: tagged),
            if (untagged > 0)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  '${plural(untagged, 'mistake')} not tagged yet',
                  style: TextStyle(color: c.muted, fontSize: 13),
                ),
              ),
          ],
          OverTimeInsight(attempts: list),
        ],
      ),
    );
  }

  Widget _weakTopics(BuildContext context, AppState app, List<Attempt> list) {
    final c = AppColors.of(context);
    final weak = weakestTopics(list);
    return SoftCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (weak.isEmpty)
            Text('Shows topics with 3 or more answers', style: TextStyle(color: c.muted)),
          for (final w in weak) _weakTopicRow(context, app, w),
        ],
      ),
    );
  }

  Widget _weakTopicRow(BuildContext context, AppState app, TopicStat w) {
    final c = AppColors.of(context);
    final topic = app.content.topic(w.topicId);
    final title = topic?.title ?? w.topicId;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(child: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: Theme.of(context).textTheme.titleSmall)),
                    Text('${w.pct.round()}% · ${w.correct}/${w.total}',
                        style: TextStyle(color: c.muted, fontSize: 13, fontFeatures: const [FontFeature.tabularFigures()])),
                  ],
                ),
                const SizedBox(height: 6),
                ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: LinearProgressIndicator(value: w.pct / 100, minHeight: 4, color: c.wrong.withValues(alpha: 0.8)),
                ),
              ],
            ),
          ),
          if (topic != null) ...[
            const SizedBox(width: Space.s),
            IconButton(
              tooltip: 'Open notes: $title',
              visualDensity: VisualDensity.compact,
              onPressed: () => Navigator.of(context).push(ReaderScreen.route(topic.id)),
              icon: Icon(Icons.menu_book_outlined, size: 20, color: c.muted),
            ),
            IconButton(
              tooltip: 'Practise: $title',
              visualDensity: VisualDensity.compact,
              onPressed: () => Navigator.of(context).push(MaterialPageRoute(
                builder: (_) => PracticeScreen(
                  initialTopicId: topic.id,
                  standalone: true,
                  initialTab: topic.pyqs.isEmpty ? 1 : 0,
                ),
              )),
              icon: Icon(Icons.edit_note_rounded, size: 22, color: c.warmText),
            ),
          ],
        ],
      ),
    );
  }

  Widget _mistakes(BuildContext context, AppState app, List<Attempt> list) {
    final c = AppColors.of(context);
    final wrong = list.where((a) => !a.correct).toList().reversed.toList();
    final shown = _allMistakes ? wrong : wrong.take(12).toList();
    return SoftCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (wrong.isEmpty) Text('None in this range', style: TextStyle(color: c.muted)),
          for (final a in shown) _MistakeRow(attempt: a),
          if (wrong.length > shown.length || _allMistakes && wrong.length > 12)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: () => setState(() => _allMistakes = !_allMistakes),
                child: Text(_allMistakes ? 'Show fewer' : 'Show all ${wrong.length}'),
              ),
            ),
        ],
      ),
    );
  }
}

class _TagBar extends StatelessWidget {
  final TagStat stat;
  final int total;
  const _TagBar({required this.stat, required this.total});

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final share = total == 0 ? 0.0 : stat.count / total;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text(stat.tag.label)),
              Text('${stat.count} · ${(share * 100).round()}%', style: TextStyle(color: c.muted, fontSize: 13)),
            ],
          ),
          const SizedBox(height: 4),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(value: share, minHeight: 4, color: c.cool),
          ),
        ],
      ),
    );
  }
}

class _MistakeRow extends StatelessWidget {
  final Attempt attempt;
  const _MistakeRow({required this.attempt});

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final theme = Theme.of(context);
    final c = AppColors.of(context);
    final q = app.content.question(attempt.questionId);
    final preview = q == null ? 'Question no longer in the notes' : markdownToPlain(q.q).replaceAll('\n', ' ');
    final when = '${shortDate(attempt.at)} ${attempt.at.hour.toString().padLeft(2, '0')}:${attempt.at.minute.toString().padLeft(2, '0')}';
    return Container(
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: theme.colorScheme.surfaceContainerLow, borderRadius: BorderRadius.circular(16)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            [
              if (q != null) q.kind == QKind.pyq ? q.pyqLabel : 'Practice · ${q.typeLabel}',
              when,
            ].join(' · '),
            style: TextStyle(color: c.muted, fontSize: 12.5),
          ),
          const SizedBox(height: 4),
          Text(preview, maxLines: 3, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15, height: 1.45)),
          const SizedBox(height: 6),
          Text(
            'Your answer: ${attempt.userAnswer.isEmpty ? '–' : attempt.userAnswer}'
            '${q != null ? '  ·  Correct: ${q.answerDisplay}' : ''}',
            style: const TextStyle(fontSize: 14),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              ActionChip(
                avatar: Icon(attempt.tag == null ? Icons.sell_outlined : Icons.sell_rounded, size: 16),
                label: Text(attempt.tag?.label ?? 'Add tag'),
                backgroundColor: attempt.tag == null ? null : c.cool.withValues(alpha: 0.3),
                onPressed: () async {
                  final (changed, tag) = await pickMistakeTag(context, attempt.tag);
                  if (changed) app.tagAttempt(attempt.id, tag);
                },
              ),
              if (q != null)
                TextButton.icon(
                  onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => QuestionScreen(questionId: q.id))),
                  icon: const Icon(Icons.replay_rounded, size: 16),
                  label: const Text('Open question'),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// A single question on its own page.
class QuestionScreen extends StatelessWidget {
  final String questionId;
  const QuestionScreen({super.key, required this.questionId});

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final q = app.content.question(questionId);
    final topic = q == null ? null : app.content.topic(q.topicId);
    return Scaffold(
      appBar: AppBar(title: Text(topic?.title ?? 'Question', overflow: TextOverflow.ellipsis)),
      body: q == null
          ? const EmptyState(icon: Icons.search_off_rounded, title: 'Question not found')
          : ListView(
              padding: pagePadding(context).copyWith(top: 8, bottom: 32),
              children: [
                CenteredColumn(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      QuestionCard(question: q),
                      if (topic != null) ...[
                        const SizedBox(height: 12),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: TextButton.icon(
                            onPressed: () => Navigator.of(context).push(ReaderScreen.route(topic.id)),
                            icon: const Icon(Icons.menu_book_outlined, size: 18),
                            label: Text('Read: ${topic.title}'),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
    );
  }
}
