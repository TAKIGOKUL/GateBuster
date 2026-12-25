import '../models/content.dart';
import '../services/links.dart';
import '../state/app_state.dart';
import '../theme.dart';
import '../ui.dart';
import '../widgets/accuracy_chart.dart' show shortDate;
import '../widgets/common.dart';
import '../widgets/practice_widgets.dart' show TipCard;
import 'reader_screen.dart';
import 'review_screen.dart';
import 'saved_screen.dart';

/// Study tab, laid out top to bottom:
///   header · exam switch · overview card (countdown, progress, week, next
///   topic) · review due · subjects (one accordion row per syllabus section,
///   opening to its topics and official points) · topper tip.
class StudyScreen extends StatefulWidget {
  const StudyScreen({super.key});

  @override
  State<StudyScreen> createState() => _StudyScreenState();
}

class _StudyScreenState extends State<StudyScreen> {
  String? _exam;

  /// Sections the user opened or closed, per exam; null means "default".
  final Map<String, Set<int>> _open = {};

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final ids = app.content.examIds;
    final exam = _exam != null && ids.contains(_exam) ? _exam! : ids.first;
    final width = MediaQuery.sizeOf(context).width;
    final twoCol = width >= 1080;
    final pad = pagePadding(context);

    final overview = [
      const _Header(),
      const SizedBox(height: Space.xl),
      PillToggle<String>(
        items: [for (final id in ids) (id, examShortName(id))],
        value: exam,
        onChanged: (v) => setState(() => _exam = v),
      ),
      const SizedBox(height: Space.l),
      _Overview(examId: exam),
      const _ReviewDue(),
    ];
    final subjects = [
      _SubjectsHeader(examId: exam),
      _Subjects(
        examId: exam,
        open: _open[exam],
        onChanged: (set) => setState(() => _open[exam] = set),
      ),
      if (app.content.warnings.isNotEmpty) ...[
        const SizedBox(height: Space.l),
        Text('Some content could not be loaded. See Settings for details.',
            style: TextStyle(color: AppColors.of(context).muted, fontSize: 13)),
      ],
    ];
    const tip = [SizedBox(height: Space.xl), TipCard()];

    final Widget content;
    if (twoCol) {
      content = CenteredColumn(
        maxWidth: 1120,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 380,
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [...overview, ...tip]),
            ),
            const SizedBox(width: 40),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(top: 58),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: subjects),
              ),
            ),
          ],
        ),
      );
    } else {
      content = CenteredColumn(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [...overview, ...subjects, ...tip],
        ),
      );
    }

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        bottom: false,
        child: ListView(
          padding: pad.copyWith(top: Space.l, bottom: 120),
          children: [content],
        ),
      ),
    );
  }
}

/// Date, page title and the saved button.
class _Header extends StatelessWidget {
  const _Header();

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    const wd = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];
    return PageHeader(
      'Study',
      overline: '${wd[now.weekday - 1]}, ${shortDate(now)}',
      actions: [
        RingIconButton(
          icon: Icons.bookmarks_outlined,
          tooltip: 'Saved highlights and bookmarks',
          onPressed: () => Navigator.of(context).push(SavedScreen.route()),
        ),
      ],
    );
  }
}

/// The one hero card: days to the chosen exam (and the other one, small),
/// then the next topic with its button seated in the card's notched corner.
class _Overview extends StatelessWidget {
  final String examId;
  const _Overview({required this.examId});

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final scheme = Theme.of(context).colorScheme;
    final on = scheme.onPrimary;
    final soft = on.withValues(alpha: 0.72);
    // Aptitude is in both papers: count down to the nearer one.
    final cse = app.daysToExamFor('CSE'), da = app.daysToExamFor('DA');
    final id = examId == 'GA' ? (cse >= 0 && (da < 0 || cse <= da) ? 'CSE' : 'DA') : examId;
    final other = id == 'DA' ? 'CSE' : 'DA';
    final days = app.daysToExamFor(id);
    final otherDays = app.daysToExamFor(other);
    final t = nextTopic(app, examId);
    final started = t != null && app.secondsRead(t.id) > 0;
    final subject = t == null ? null : app.content.subject(t.subjectId);

    final top = Padding(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Semantics(
            label: days >= 0 ? '$days days to GATE $id' : 'GATE $id date passed',
            excludeSemantics: true,
            child: Text('${days < 0 ? 0 : days}',
                style: TextStyle(fontSize: 44, height: 1, fontWeight: FontWeight.w600, color: on, letterSpacing: -1.2, fontFeatures: const [FontFeature.tabularFigures()])),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(bottom: 3),
              child: Text('days to GATE $id\n${shortDate(app.examDateFor(id))}',
                  style: TextStyle(fontSize: 13, height: 1.3, color: soft, fontWeight: FontWeight.w500)),
            ),
          ),
          if (otherDays >= 0)
            Padding(
              padding: const EdgeInsets.only(bottom: 3),
              child: Text('$other in $otherDays days', style: TextStyle(fontSize: 12.5, color: soft, fontWeight: FontWeight.w500)),
            ),
        ],
      ),
    );

    if (t == null) {
      return Material(
        color: scheme.primary,
        shape: squircle(Radii.card),
        child: Padding(padding: const EdgeInsets.only(bottom: 18), child: top),
      );
    }

    return NotchedCard(
      color: scheme.primary,
      notch: 132,
      notchHeight: 58,
      action: FilledButton(
        onPressed: () => Navigator.of(context).push(ReaderScreen.route(t.id)),
        style: FilledButton.styleFrom(
          backgroundColor: scheme.surface,
          foregroundColor: scheme.onSurface,
          padding: EdgeInsets.zero,
          shape: squircle(Radii.control + 2),
          textStyle: const TextStyle(fontFamily: sansFont, fontSize: 15, fontWeight: FontWeight.w600),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Text(started ? 'Continue' : 'Start'),
          const SizedBox(width: 4),
          const Icon(Icons.arrow_forward_rounded, size: 18),
        ]),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          top,
          const SizedBox(height: 18),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 148, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(t.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 16.5, height: 1.3, fontWeight: FontWeight.w600, color: on)),
                const SizedBox(height: 2),
                Text(
                  [if (subject != null) sectionShortName(subject.title), '${readMinutes(t)} min'].join(' · '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12.5, color: soft),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Review-due row, only when something is due.
class _ReviewDue extends StatelessWidget {
  const _ReviewDue();

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    return ListenableBuilder(
      listenable: app.practice,
      builder: (context, _) {
        final due = app.practice.dueCount;
        if (due == 0) return const SizedBox.shrink();
        final c = AppColors.of(context);
        return Padding(
          padding: const EdgeInsets.only(top: Space.m),
          child: GroupCard(children: [
            RowTile(
              leading: IconBadge(icon: Icons.event_repeat_rounded, color: c.cool),
              title: 'Review due',
              subtitle: '${plural(due, 'question')} coming back today',
              trailing: Icon(Icons.chevron_right_rounded, size: 20, color: c.muted),
              onTap: () => Navigator.of(context).push(ReviewScreen.route()),
            ),
          ]),
        );
      },
    );
  }
}

/// "Subjects" heading with the official syllabus PDF on the right.
class _SubjectsHeader extends StatelessWidget {
  final String examId;
  const _SubjectsHeader({required this.examId});

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final c = AppColors.of(context);
    final syl = app.content.exam(examId);
    var read = 0, total = 0;
    for (final s in app.content.subjectsForExam(examId)) {
      final (r, n) = app.subjectProgress(s);
      read += r;
      total += n;
    }
    return SectionLabel(
      'Subjects',
      trailing: Row(mainAxisSize: MainAxisSize.min, children: [
        if (total > 0)
          Text('$read/$total read', style: TextStyle(fontSize: 12.5, color: c.muted, fontFeatures: const [FontFeature.tabularFigures()])),
        if (syl != null && syl.source.isNotEmpty) IconButton(
              tooltip: 'Official syllabus PDF',
              visualDensity: VisualDensity.compact,
              onPressed: () => openExternal(context, syl.source),
              icon: Icon(Icons.picture_as_pdf_outlined, size: 20, color: c.muted),
            ),
      ]),
    );
  }
}

/// One entry of the subjects list: a syllabus section (or a subject with no
/// syllabus section) with its notes and official points.
class _Entry {
  final String title;
  final List<Subject> subjects;
  final List<String> points;
  const _Entry(this.title, this.subjects, this.points);
}

/// Every syllabus section of the exam as one card of accordion rows.
class _Subjects extends StatelessWidget {
  final String examId;
  final Set<int>? open;
  final ValueChanged<Set<int>> onChanged;
  const _Subjects({required this.examId, required this.open, required this.onChanged});

  List<_Entry> _entries(AppState app) {
    final syl = app.content.exam(examId);
    final shown = <String>{};
    final out = <_Entry>[];
    if (syl != null) {
      for (final sec in syl.sections) {
        final subs = sec.allSubjectIds.map(app.content.subject).whereType<Subject>().where((s) => shown.add(s.id)).toList();
        out.add(_Entry(sectionLongName(sec.title), subs, sec.points));
      }
    }
    for (final s in app.content.subjectsForExam(examId)) {
      if (shown.add(s.id)) out.add(_Entry(s.title, [s], const []));
    }
    return out;
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final entries = _entries(app);
    if (entries.isEmpty) return const EmptyState(icon: Icons.hourglass_empty_rounded, title: 'Notes coming soon');

    // Every section starts closed so the page stays short.
    final openSet = open ?? <int>{};

    return GroupCard(
      dividerIndent: 0,
      children: [
        for (var i = 0; i < entries.length; i++)
          _SectionRow(
            index: i + 1,
            entry: entries[i],
            open: openSet.contains(i),
            onToggle: () => onChanged(openSet.contains(i) ? ({...openSet}..remove(i)) : {...openSet, i}),
          ),
      ],
    );
  }
}

class _SectionRow extends StatefulWidget {
  final int index;
  final _Entry entry;
  final bool open;
  final VoidCallback onToggle;
  const _SectionRow({required this.index, required this.entry, required this.open, required this.onToggle});

  @override
  State<_SectionRow> createState() => _SectionRowState();
}

class _SectionRowState extends State<_SectionRow> {
  bool _points = false;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final theme = Theme.of(context);
    final c = AppColors.of(context);
    final e = widget.entry;
    final hasNotes = e.subjects.isNotEmpty;
    var read = 0, total = 0;
    for (final s in e.subjects) {
      final (r, n) = app.subjectProgress(s);
      read += r;
      total += n;
    }
    final done = hasNotes && read == total;
    final subtitle = hasNotes ? '$read of ${plural(total, 'topic')} read' : 'Notes coming soon';
    final reduce = MediaQuery.disableAnimationsOf(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          button: true,
          expanded: widget.open,
          child: RowTile(
            leading: IconBadge(text: '${widget.index}'.padLeft(2, '0'), color: hasNotes ? c.warm : null),
            title: e.title,
            subtitle: subtitle,
            dim: !hasNotes,
            onTap: widget.onToggle,
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (done) ...[Icon(Icons.check_circle_rounded, size: 18, color: c.sage), const SizedBox(width: 6)],
                AnimatedRotation(
                  turns: widget.open ? 0.5 : 0,
                  duration: reduce ? Duration.zero : const Duration(milliseconds: 200),
                  child: Icon(Icons.expand_more_rounded, size: 22, color: c.muted),
                ),
              ],
            ),
          ),
        ),
        AnimatedSize(
          duration: reduce ? Duration.zero : const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: !widget.open
              ? const SizedBox(width: double.infinity)
              : Container(
                  color: AppColors.of(context).tint,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Hairline(),
                      for (final s in e.subjects) ...[
                        if (e.subjects.length > 1 || s.title != e.title)
                          Padding(
                            padding: const EdgeInsets.fromLTRB(66, Space.m, Space.l, Space.xs),
                            child: Text(s.title, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: c.muted)),
                          ),
                        for (var i = 0; i < s.topics.length; i++) ...[
                          if (i > 0) const Hairline(indent: 66),
                          _TopicRow(index: i + 1, topic: s.topics[i]),
                        ],
                      ],
                      if (e.points.isNotEmpty) ...[
                        if (hasNotes) const Hairline(indent: 66),
                        InkWell(
                          onTap: () => setState(() => _points = !_points),
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(66, Space.m, Space.l, Space.m),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Text('Official syllabus · ${e.points.length}',
                                      style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w500, color: c.muted)),
                                ),
                                Icon(_points ? Icons.expand_less_rounded : Icons.expand_more_rounded, size: 20, color: c.muted),
                              ],
                            ),
                          ),
                        ),
                        if (_points)
                          Padding(
                            padding: const EdgeInsets.fromLTRB(66, 0, Space.l, Space.m),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                for (final p in e.points)
                                  Padding(
                                    padding: const EdgeInsets.only(bottom: Space.s),
                                    child: Row(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Padding(
                                          padding: const EdgeInsets.only(top: 8, right: Space.m),
                                          child: Container(width: 4, height: 4, decoration: BoxDecoration(color: c.warm, shape: BoxShape.circle)),
                                        ),
                                        Expanded(child: Text(p, style: theme.textTheme.bodyMedium?.copyWith(height: 1.5))),
                                      ],
                                    ),
                                  ),
                              ],
                            ),
                          ),
                      ],
                    ],
                  ),
                ),
        ),
      ],
    );
  }
}

/// A topic inside an open section: status mark, title, minutes and PYQs.
class _TopicRow extends StatelessWidget {
  final int index;
  final Topic topic;
  const _TopicRow({required this.index, required this.topic});

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final c = AppColors.of(context);
    final theme = Theme.of(context);
    final read = app.isRead(topic.id);
    final started = !read && app.secondsRead(topic.id) > 0;
    final pyqDone = app.pyqsAttemptedCount(topic);
    final pyqTotal = topic.pyqs.length;
    final meta = [
      '${readMinutes(topic)} min',
      if (pyqTotal > 0) 'PYQ $pyqDone/$pyqTotal',
      if (started) 'reading',
    ].join(' · ');

    final Widget mark;
    if (read) {
      mark = Container(
        width: 24,
        height: 24,
        decoration: BoxDecoration(color: c.warm, borderRadius: BorderRadius.circular(8)),
        child: Icon(Icons.check_rounded, size: 15, color: Theme.of(context).colorScheme.surface),
      );
    } else {
      mark = Container(
        width: 24,
        height: 24,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: started ? c.warm : c.hairline, width: 1.5),
        ),
        child: Text('$index', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: started ? c.warmText : c.muted)),
      );
    }

    return InkWell(
      onTap: () => Navigator.of(context).push(ReaderScreen.route(topic.id)),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(22, 11, Space.l, 11),
        child: Row(
          children: [
            SizedBox(width: 30, child: Align(alignment: Alignment.centerLeft, child: mark)),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(topic.title, style: TextStyle(fontSize: 14.5, height: 1.3, fontWeight: FontWeight.w500, color: theme.colorScheme.onSurface)),
                  const SizedBox(height: 2),
                  Text(meta,
                      style: TextStyle(
                        fontSize: 12.5,
                        color: pyqTotal > 0 && pyqDone == pyqTotal ? c.sage : c.muted,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      )),
                ],
              ),
            ),
            Icon(Icons.chevron_right_rounded, size: 18, color: c.muted),
          ],
        ),
      ),
    );
  }
}

/// "CSE", "DA", "Aptitude".
String examShortName(String id) => switch (id) {
      'GA' => 'Aptitude',
      _ => id,
    };

String sectionShortName(String title) {
  final t = title.replaceFirst(RegExp(r'^\s*Section\s+\d+\s*:\s*', caseSensitive: false), '').trim();
  const short = {
    'Engineering Mathematics': 'Engg. Maths',
    'Computer Organization and Architecture': 'COA',
    'Programming and Data Structures': 'PDS',
    'Theory of Computation': 'TOC',
    'Compiler Design': 'Compilers',
    'Operating System': 'OS',
    'Computer Networks': 'Networks',
    'Probability and Statistics': 'Prob & Stats',
    'Calculus and Optimization': 'Calculus',
    'Programming, Data Structures and Algorithms': 'PDSA',
    'Database Management and Warehousing': 'DBMS',
    'Machine Learning': 'ML',
    'Verbal Aptitude': 'Verbal',
    'Quantitative Aptitude': 'Quant',
    'Analytical Aptitude': 'Analytical',
    'Spatial Aptitude': 'Spatial',
  };
  return short[t] ?? t;
}

String sectionLongName(String title) =>
    title.replaceFirst(RegExp(r'^\s*Section\s+\d+\s*:\s*', caseSensitive: false), '').trim();

/// Words in a topic's notes turned into minutes at an easy reading pace.
int readMinutes(Topic t) {
  var words = t.summary.split(RegExp(r'\s+')).length;
  for (final s in t.sections) {
    words += s.body.split(RegExp(r'\s+')).length + s.heading.split(' ').length;
  }
  return (words / 180).ceil().clamp(1, 999);
}

/// The next topic: the last one opened if it isn't finished, otherwise the
/// first unread topic of the exam in syllabus order.
Topic? nextTopic(AppState app, String examId) {
  final last = app.lastTopicId == null ? null : app.content.topic(app.lastTopicId!);
  if (last != null && !app.isRead(last.id)) return last;
  for (final s in app.content.subjectsForExam(examId)) {
    for (final t in s.topics) {
      if (!app.isRead(t.id)) return t;
    }
  }
  return last;
}
