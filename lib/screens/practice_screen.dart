import 'dart:math' as math;

import '../models/content.dart';
import '../state/app_state.dart';
import '../theme.dart';
import '../ui.dart';
import '../widgets/common.dart';
import '../widgets/glow.dart';
import '../widgets/question_card.dart';
import 'flashcards_screen.dart';
import 'reader_screen.dart';
import 'review_screen.dart';
import 'session_setup_screen.dart';

/// Practice area: past questions and practice questions with filters.
class PracticeScreen extends StatelessWidget {
  final String? initialTopicId;
  final bool standalone;
  final int initialTab;
  /// When set (the Practice tab), a chart icon at the top right opens the
  /// Progress view in place.
  final VoidCallback? onShowProgress;
  const PracticeScreen({super.key, this.initialTopicId, this.standalone = false, this.initialTab = 0, this.onShowProgress});

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final pad = pagePadding(context);
    void timed() => Navigator.of(context).push(SessionSetupScreen.route(topicId: initialTopicId));
    void flash() => Navigator.of(context).push(FlashcardsScreen.route());

    final tabs = SegmentedTabs(tabs: [
      const Tab(text: 'Past questions'),
      const Tab(text: 'Practice'),
      ListenableBuilder(
        listenable: app.practice,
        builder: (context, _) {
          final n = app.practice.dueQuestions().length;
          return Tab(text: n > 0 ? 'Review ($n)' : 'Review');
        },
      ),
    ]);
    final tools = Padding(
      padding: EdgeInsets.fromLTRB(pad.left, 0, pad.right, Space.m),
      child: SizedBox(
        height: 128,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: _ToolGlow(
                glow: Glow.ember,
                icon: Icons.timer_outlined,
                title: 'Timed session',
                number: '25',
                unit: 'questions',
                onTap: timed,
              ),
            ),
            const SizedBox(width: Space.m),
            Expanded(
              child: ListenableBuilder(
                listenable: app.practice,
                builder: (context, _) => _ToolGlow(
                  glow: Glow.violet,
                  icon: Icons.style_outlined,
                  title: 'Flashcards',
                  number: '${app.practice.dueQuestions().length}',
                  unit: 'to review',
                  onTap: flash,
                ),
              ),
            ),
          ],
        ),
      ),
    );
    final body = TabBarView(
      children: [
        _QuestionDeck(kind: QKind.pyq, initialTopicId: initialTopicId),
        _QuestionDeck(kind: QKind.practice, initialTopicId: initialTopicId),
        const ReviewDeck(),
      ],
    );

    if (standalone) {
      return DefaultTabController(
        length: 3,
        initialIndex: initialTab.clamp(0, 2),
        child: Scaffold(
          appBar: AppBar(
            title: const Text('Practice'),
            actions: [
              RingIconButton(tooltip: 'Timed session', onPressed: timed, icon: Icons.timer_outlined),
              const SizedBox(width: 8),
              RingIconButton(tooltip: 'Flashcards', onPressed: flash, icon: Icons.style_outlined),
              SizedBox(width: pad.right - 4),
            ],
            bottom: PreferredSize(preferredSize: const Size.fromHeight(56), child: CenteredColumn(child: tabs)),
          ),
          body: body,
        ),
      );
    }

    return DefaultTabController(
      length: 3,
      initialIndex: initialTab.clamp(0, 2),
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: SafeArea(
          bottom: false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              CenteredColumn(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: EdgeInsets.fromLTRB(pad.left, Space.l, pad.right, Space.l),
                      child: PageHeader('Practice', actions: [
                        if (onShowProgress != null)
                          RingIconButton(tooltip: 'Progress', onPressed: onShowProgress!, icon: Icons.insights_outlined),
                      ]),
                    ),
                    tools,
                    tabs,
                  ],
                ),
              ),
              Expanded(child: body),
            ],
          ),
        ),
      ),
    );
  }
}

class _QuestionDeck extends StatefulWidget {
  final QKind kind;
  final String? initialTopicId;
  const _QuestionDeck({required this.kind, this.initialTopicId});

  @override
  State<_QuestionDeck> createState() => _QuestionDeckState();
}

class _QuestionDeckState extends State<_QuestionDeck> with AutomaticKeepAliveClientMixin {
  String? _exam;
  String? _subject;
  String? _topic;
  int? _year;
  bool _unattemptedOnly = false;
  List<String> _order = [];
  String _orderKey = '';
  int _index = 0;
  final Map<String, bool> _session = {};
  int _seed = 0;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    final tid = widget.initialTopicId;
    if (tid != null) _topic = tid;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final tid = widget.initialTopicId;
    if (tid != null && _subject == null) {
      final t = AppScope.read(context).content.topic(tid);
      if (t != null) {
        _subject = t.subjectId;
        _exam = t.exam;
      }
    }
  }

  List<Question> _pool(AppState app) {
    final out = <Question>[];
    for (final s in app.content.subjects) {
      if (_subject != null && s.id != _subject) continue;
      if (_exam != null && !app.content.subjectsForExam(_exam!).contains(s)) continue;
      for (final t in s.topics) {
        if (_topic != null && t.id != _topic) continue;
        for (final q in widget.kind == QKind.pyq ? t.pyqs : t.practice) {
          if (_year != null && q.year != _year) continue;
          out.add(q);
        }
      }
    }
    return out;
  }

  void _shuffle() => setState(() {
        _seed = DateTime.now().millisecondsSinceEpoch;
        _orderKey = '';
        _index = 0;
        _session.clear();
      });

  void _filtersChanged() {
    _orderKey = '';
    _index = 0;
    _session.clear();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final app = AppScope.of(context);
    final theme = Theme.of(context);
    final c = AppColors.of(context);
    final content = app.content;

    var pool = _pool(app);
    final total = pool.length;
    final attemptedInPool = pool.where((q) => app.isAttempted(q.id)).length;

    // The deck keeps a stable order while answering; "unattempted only"
    // is applied when the deck is (re)built so cards do not vanish mid-way.
    final key = '$_exam|$_subject|$_topic|$_year|$_unattemptedOnly|$_seed|${pool.length}';
    if (key != _orderKey) {
      _orderKey = key;
      var ids = pool.where((q) => !_unattemptedOnly || !app.isAttempted(q.id)).map((q) => q.id).toList();
      if (_seed != 0) ids.shuffle(math.Random(_seed));
      _order = ids;
      _index = 0;
    }
    final deck = [for (final id in _order) ?content.question(id)];
    pool = deck;

    final subjects = _exam == null ? content.subjects : content.subjectsForExam(_exam!);
    final subj = _subject == null ? null : content.subject(_subject!);
    final years = <int>{
      for (final s in content.subjects)
        if (_subject == null || s.id == _subject)
          for (final t in s.topics)
            if (_topic == null || t.id == _topic)
              for (final q in t.pyqs) ?q.year,
    }.toList()
      ..sort((a, b) => b.compareTo(a));

    final answered = _session.length;
    final correct = _session.values.where((v) => v).length;

    final filters = SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      clipBehavior: Clip.none,
      child: Row(
      children: [
        _Dropdown<String?>(
          label: 'Exam',
          value: _exam,
          items: [const (null, 'All exams'), for (final e in content.examIds) (e, 'GATE $e')],
          onChanged: (v) => setState(() {
            _exam = v;
            if (_subject != null && v != null && !content.subjectsForExam(v).any((s) => s.id == _subject)) {
              _subject = null;
              _topic = null;
            }
            _filtersChanged();
          }),
        ),
        _Dropdown<String?>(
          label: 'Subject',
          value: _subject,
          items: [const (null, 'All subjects'), for (final s in subjects) (s.id, s.title)],
          onChanged: (v) => setState(() {
            _subject = v;
            _topic = null;
            _filtersChanged();
          }),
        ),
        if (subj != null)
          _Dropdown<String?>(
            label: 'Topic',
            value: _topic,
            items: [const (null, 'All topics'), for (final t in subj.topics) (t.id, t.title)],
            onChanged: (v) => setState(() {
              _topic = v;
              _filtersChanged();
            }),
          ),
        if (widget.kind == QKind.pyq && years.isNotEmpty)
          _Dropdown<int?>(
            label: 'Year',
            value: years.contains(_year) ? _year : null,
            items: [const (null, 'All years'), for (final y in years) (y, '$y')],
            onChanged: (v) => setState(() {
              _year = v;
              _filtersChanged();
            }),
          ),
        SelectChip(
          label: 'Not tried yet',
          icon: _unattemptedOnly ? null : Icons.filter_list_rounded,
          selected: _unattemptedOnly,
          onTap: () => setState(() {
            _unattemptedOnly = !_unattemptedOnly;
            _filtersChanged();
          }),
        ),
        SelectChip(label: 'Shuffle', icon: Icons.shuffle_rounded, selected: false, onTap: _shuffle),
      ].expand((w) => [w, const SizedBox(width: Space.s)]).toList()..removeLast(),
      ),
    );

    final summary = Text(
      [
        plural(total, 'question'),
        '$attemptedInPool tried',
        if (answered > 0) 'this round $correct/$answered right',
      ].join(' · '),
      style: TextStyle(color: c.muted, fontSize: 13, fontFeatures: const [FontFeature.tabularFigures()]),
    );

    Widget body;
    if (pool.isEmpty) {
      body = EmptyState(
        icon: widget.kind == QKind.pyq ? Icons.history_edu_outlined : Icons.edit_note_outlined,
        title: total == 0 ? 'No questions match these filters' : 'You have tried every question here',
        message: total == 0 ? 'Try a different subject or year.' : 'Turn off "Not tried yet" to go through them again.',
      );
    } else if (_index >= pool.length) {
      body = _summaryCard(context, answered, correct, pool.length);
    } else {
      final q = pool[_index];
      final topic = content.topic(q.topicId);
      body = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text('${_index + 1}', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: theme.colorScheme.onSurface, fontFeatures: const [FontFeature.tabularFigures()])),
              Text(' / ${pool.length}', style: TextStyle(fontSize: 15, color: c.muted, fontFeatures: const [FontFeature.tabularFigures()])),
              const SizedBox(width: Space.m),
              Expanded(child: ThinBar(value: (_index + 1) / pool.length)),
              if (topic != null) ...[
                const SizedBox(width: Space.s),
                IconButton(
                  tooltip: 'Open notes: ${topic.title}',
                  visualDensity: VisualDensity.compact,
                  onPressed: () => Navigator.of(context).push(ReaderScreen.route(topic.id)),
                  icon: Icon(Icons.menu_book_outlined, size: 19, color: c.muted),
                ),
              ],
            ],
          ),
          const SizedBox(height: Space.s),
          QuestionCard(
            key: ValueKey('deck-${q.id}-$_seed'),
            question: q,
            onAttempted: () => setState(() => _session[q.id] = app.lastResult[q.id] ?? false),
          ),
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
                  icon: Icon(_index == pool.length - 1 ? Icons.flag_outlined : Icons.arrow_forward_rounded, size: 18),
                  label: Text(_index == pool.length - 1 ? 'Finish' : 'Next'),
                ),
              ),
            ],
          ),
        ],
      );
    }

    return ListView(
      padding: pagePadding(context).copyWith(top: Space.xs, bottom: 120),
      children: [
        CenteredColumn(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [filters, const SizedBox(height: Space.s), summary, const SizedBox(height: Space.l), body],
          ),
        ),
      ],
    );
  }

  Widget _summaryCard(BuildContext context, int answered, int correct, int n) {
    final c = AppColors.of(context);
    final pct = answered == 0 ? 0 : (correct * 100 / answered).round();
    return GroupCard(
      dividerIndent: 0,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(Space.l, Space.l, Space.l, Space.xs),
          child: Text('Set complete', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600, color: Theme.of(context).colorScheme.onSurface)),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(Space.l, Space.s, Space.l, Space.l),
          child: Row(
            children: [
              Expanded(child: StatCell(value: '$answered/$n', label: 'answered')),
              Expanded(child: StatCell(value: '$correct', label: 'right', color: c.sage)),
              Expanded(child: StatCell(value: '$pct%', label: 'accuracy')),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(Space.l),
          child: Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () => setState(() {
                    _index = 0;
                    _session.clear();
                  }),
                  child: const Text('Start again'),
                ),
              ),
              const SizedBox(width: Space.m),
              Expanded(child: FilledButton.icon(onPressed: _shuffle, icon: const Icon(Icons.shuffle_rounded, size: 18), label: const Text('Shuffle'))),
            ],
          ),
        ),
      ],
    );
  }
}

/// A compact labelled dropdown that fits in a Wrap.
class _Dropdown<T> extends StatelessWidget {
  final String label;
  final T value;
  final List<(T, String)> items;
  final ValueChanged<T> onChanged;
  const _Dropdown({required this.label, required this.value, required this.items, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final current = items.firstWhere((e) => e.$1 == value, orElse: () => items.first);
    return PopupMenuButton<int>(
      tooltip: label,
      position: PopupMenuPosition.under,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      onSelected: (i) => onChanged(items[i].$1),
      itemBuilder: (_) => [
        for (var i = 0; i < items.length; i++)
          PopupMenuItem<int>(
            value: i,
            child: Row(
              children: [
                SizedBox(width: 24, child: items[i].$1 == value ? const Icon(Icons.check_rounded, size: 18) : null),
                Flexible(child: Text(items[i].$2, overflow: TextOverflow.ellipsis)),
              ],
            ),
          ),
      ],
      child: Container(
        constraints: const BoxConstraints(maxWidth: 240),
        height: 36,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: chipDecoration(context, value != null),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: Text(
                value == null ? label : current.$2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 13.5,
                  color: value == null ? theme.colorScheme.onSurface : AppColors.of(context).warmText,
                  fontWeight: value == null ? FontWeight.w500 : FontWeight.w600,
                ),
              ),
            ),
            const SizedBox(width: 4),
            Icon(Icons.expand_more_rounded, size: 18, color: AppColors.of(context).muted),
          ],
        ),
      ),
    );
  }
}



/// Gradient tool card on the Practice tab: icon chip, a dot-matrix number
/// and a title, with the white arrow button.
class _ToolGlow extends StatelessWidget {
  final Glow glow;
  final IconData icon;
  final String title;
  final String number;
  final String unit;
  final VoidCallback onTap;
  const _ToolGlow({required this.glow, required this.icon, required this.title, required this.number, required this.unit, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GlowCard(
      glow: glow,
      onTap: onTap,
      padding: const EdgeInsets.all(14),
      radius: 24,
      semanticLabel: '$title, $number $unit',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Icon(icon, size: 18, color: Colors.white),
            const SizedBox(width: 6),
            Expanded(
              child: Text(title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w600)),
            ),
          ]),
          const Spacer(),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(number, style: const TextStyle(color: Colors.white, fontSize: 28, height: 1.05, fontWeight: FontWeight.w600, letterSpacing: -1, fontFeatures: [FontFeature.tabularFigures()])),
                    Text(unit,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: Colors.white.withValues(alpha: 0.85), fontSize: 12.5)),
                  ],
                ),
              ),
              const ArrowCircle(size: 32),
            ],
          ),
        ],
      ),
    );
  }
}

/// The Practice tab: a review card on top with Start review in its cut-out
/// corner, then four start cards (past questions, practice, timed session,
/// flashcards). Each opens its own page.
class PracticeHub extends StatelessWidget {
  const PracticeHub({super.key});

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final pad = pagePadding(context);
    final pyqs = app.content.allQuestions.where((q) => q.kind == QKind.pyq).length;
    final practice = app.content.allQuestions.where((q) => q.kind == QKind.practice).length;
    void open(Widget page) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        bottom: false,
        child: ListView(
          padding: pad.copyWith(top: Space.l, bottom: 120),
          children: [
            CenteredColumn(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const PageHeader('Practice'),
                  const SizedBox(height: Space.l),
                  const _ReviewHero(),
                  const SizedBox(height: Space.l),
                  ListenableBuilder(
                    listenable: app.practice,
                    builder: (context, _) {
                      final tiles = [
                        _ToolGlow(
                          glow: Glow.amber,
                          icon: Icons.history_edu_outlined,
                          title: 'Past questions',
                          number: '$pyqs',
                          unit: 'GATE questions',
                          onTap: () => open(const PracticeScreen(standalone: true, initialTab: 0)),
                        ),
                        _ToolGlow(
                          glow: Glow.teal,
                          icon: Icons.edit_note_rounded,
                          title: 'Practice',
                          number: '$practice',
                          unit: 'questions',
                          onTap: () => open(const PracticeScreen(standalone: true, initialTab: 1)),
                        ),
                        _ToolGlow(
                          glow: Glow.ember,
                          icon: Icons.timer_outlined,
                          title: 'Timed session',
                          number: '25',
                          unit: 'at GATE pace',
                          onTap: () => Navigator.of(context).push(SessionSetupScreen.route()),
                        ),
                        _ToolGlow(
                          glow: Glow.violet,
                          icon: Icons.style_outlined,
                          title: 'Flashcards',
                          number: '${app.practice.dueCardIds().length}',
                          unit: 'cards due',
                          onTap: () => Navigator.of(context).push(FlashcardsScreen.route()),
                        ),
                      ];
                      return LayoutBuilder(builder: (context, box) {
                        final cols = box.maxWidth >= 700 ? 4 : 2;
                        const gap = 12.0;
                        final w = (box.maxWidth - gap * (cols - 1)) / cols;
                        return Wrap(
                          spacing: gap,
                          runSpacing: gap,
                          children: [for (final t in tiles) SizedBox(width: w, height: 118, child: t)],
                        );
                      });
                    },
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Review card: questions due today in large type, overall accuracy, and
/// Start review in the cut-out corner. Opens the review page, which also
/// shows the progress graph.
class _ReviewHero extends StatelessWidget {
  const _ReviewHero();

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final scheme = Theme.of(context).colorScheme;
    final c = AppColors.of(context);
    final on = scheme.onPrimary;
    final soft = on.withValues(alpha: 0.75);
    return ListenableBuilder(
      listenable: app.practice,
      builder: (context, _) {
        final due = app.practice.dueQuestions().length;
        final answered = app.attempts.where((a) => !a.revealed).toList();
        final right = answered.where((a) => a.correct).length;
        final acc = answered.isEmpty ? null : (right * 100 / answered.length).round();
        void go() => Navigator.of(context).push(ReviewScreen.route());
        return NotchedCard(
          color: scheme.primary,
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color.lerp(scheme.primary, c.cool, 0.32)!, scheme.primary],
          ),
          notch: 150,
          notchHeight: 56,
          action: FilledButton(
            onPressed: go,
            style: FilledButton.styleFrom(
              backgroundColor: scheme.primary,
              foregroundColor: on,
              padding: EdgeInsets.zero,
              shape: squircle(Radii.control + 2),
              textStyle: const TextStyle(fontFamily: sansFont, fontSize: 15, fontWeight: FontWeight.w600),
            ),
            child: const Padding(
              padding: EdgeInsets.symmetric(horizontal: 8),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Text('Start review'),
                  SizedBox(width: 4),
                  Icon(Icons.arrow_forward_rounded, size: 18),
                ]),
              ),
            ),
          ),
          child: Stack(
            children: [
              Positioned(
                right: -10,
                top: -8,
                width: 150,
                height: 130,
                child: SubjectArt(Motif.graph, color: on, centre: const Offset(0.6, 0.45)),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
                child: Semantics(
                  label: '$due questions due for review${acc == null ? '' : ', $acc percent right overall'}',
                  excludeSemantics: true,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Review', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: soft, letterSpacing: 0.2)),
                      const SizedBox(height: 6),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text('$due',
                              style: TextStyle(fontSize: 56, height: 0.95, fontWeight: FontWeight.w600, color: on, letterSpacing: -2, fontFeatures: const [FontFeature.tabularFigures()])),
                          const SizedBox(width: 8),
                          Flexible(
                            child: Padding(
                              padding: const EdgeInsets.only(bottom: 6),
                              child: Text('due today', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w500, color: soft)),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      Padding(
                        padding: const EdgeInsets.only(right: 150),
                        child: Text(
                          acc == null ? 'Missed questions come back here' : '$acc% right · ${plural(answered.length, 'answer')}',
                          maxLines: 2,
                          style: TextStyle(fontSize: 13.5, color: on, fontWeight: FontWeight.w500),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
