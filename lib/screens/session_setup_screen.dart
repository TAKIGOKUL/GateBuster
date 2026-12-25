import '../models/content.dart';
import '../state/app_state.dart';
import '../theme.dart';
import '../ui.dart';
import '../utils/session_plan.dart';
import '../widgets/accuracy_chart.dart' show shortDate;
import '../widgets/common.dart';
import 'session_screen.dart';

/// Choose a timed session: 20 or 25 questions from chosen subjects/topics,
/// PYQs + practice + due reviews, timed at GATE pace.
class SessionSetupScreen extends StatefulWidget {
  final String? subjectId;
  final String? topicId;
  const SessionSetupScreen({super.key, this.subjectId, this.topicId});

  static Route<void> route({String? subjectId, String? topicId}) =>
      MaterialPageRoute(builder: (_) => SessionSetupScreen(subjectId: subjectId, topicId: topicId));

  @override
  State<SessionSetupScreen> createState() => _SessionSetupScreenState();
}

class _SessionSetupScreenState extends State<SessionSetupScreen> {
  final Set<String> _subjects = {}; // empty = all
  final Set<String> _topics = {}; // empty = all topics of the chosen subjects
  bool _pyq = true;
  bool _practice = true;
  bool _reviews = true;
  String? _expanded;

  @override
  void initState() {
    super.initState();
    if (widget.subjectId != null) _subjects.add(widget.subjectId!);
    if (widget.topicId != null) _topics.add(widget.topicId!);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final tid = widget.topicId;
    if (tid != null && _subjects.isEmpty) {
      final t = AppScope.read(context).content.topic(tid);
      if (t != null) _subjects.add(t.subjectId);
    }
  }

  Iterable<Topic> _chosenTopics(AppState app) sync* {
    for (final s in app.content.subjects) {
      if (_subjects.isNotEmpty && !_subjects.contains(s.id)) continue;
      final inSubject = s.topics.where((t) => _topics.contains(t.id)).toList();
      yield* inSubject.isEmpty ? s.topics : inSubject;
    }
  }

  List<Question> _pool(AppState app, Set<String> dueIds) => [
        for (final t in _chosenTopics(app))
          for (final q in [...t.pyqs, ...t.practice])
            if ((q.kind == QKind.pyq && _pyq) || (q.kind == QKind.practice && _practice) || (_reviews && dueIds.contains(q.id))) q,
      ];

  void _start(AppState app, int size) {
    final dueIds = _reviews ? app.practice.dueQuestions().map((q) => q.id).toSet() : <String>{};
    final plan = planSession(pool: _pool(app, dueIds), count: size, dueIds: dueIds, lastResult: app.lastResult);
    if (plan.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('No questions match. Pick more topics or question types.')));
      return;
    }
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => SessionScreen(questionIds: [for (final q in plan) q.id])));
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final store = app.practice;
    final c = AppColors.of(context);
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final size = store.sessionSize;
        final dueIds = app.practice.dueQuestions().map((q) => q.id).toSet();
        final pool = _pool(app, _reviews ? dueIds : const {});
        final dueInPool = pool.where((q) => dueIds.contains(q.id)).length;
        final n = pool.length < size ? pool.length : size;
        final planned = GatePace.sessionLength(n);
        final last = store.sessions.isEmpty ? null : store.sessions.last;

        return Scaffold(
          appBar: AppBar(title: const Text('Timed session')),
          body: ListView(
            padding: pagePadding(context).copyWith(top: 8, bottom: 32),
            children: [
              CenteredColumn(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const SizedBox(height: Space.s),
                    GroupCard(children: [
                      SettingBlock(
                        icon: Icons.timer_outlined,
                        color: c.warm,
                        title: 'Questions',
                        subtitle: '${formatClock(Duration(seconds: GatePace.perQuestionSeconds))} each, GATE pace',
                        child: PillToggle<int>(
                          items: [(20, '20 · ${approxMinutes(GatePace.sessionLength(20))}'), (25, '25 · ${approxMinutes(GatePace.sessionLength(25))}')],
                          value: size,
                          onChanged: (v) => store.sessionSize = v,
                        ),
                      ),
                    ]),
                    const SectionLabel('Subjects'),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        SelectChip(
                          label: 'All',
                          selected: _subjects.isEmpty,
                          onTap: () => setState(() {
                            _subjects.clear();
                            _topics.clear();
                          }),
                        ),
                        for (final s in app.content.subjects)
                          SelectChip(
                            label: s.title,
                            selected: _subjects.contains(s.id),
                            onTap: () => setState(() {
                              if (!_subjects.contains(s.id)) {
                                _subjects.add(s.id);
                              } else {
                                _subjects.remove(s.id);
                                _topics.removeAll(s.topics.map((t) => t.id));
                              }
                            }),
                          ),
                      ],
                    ),
                    if (_subjects.isNotEmpty) ...[
                      const SizedBox(height: Space.m),
                      GroupCard(dividerIndent: 0, children: [
                        for (final s in app.content.subjects)
                          if (_subjects.contains(s.id)) _topicPicker(context, s),
                      ]),
                    ],
                    const SectionLabel('Include'),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        SelectChip(label: 'Past questions', selected: _pyq, onTap: () => setState(() => _pyq = !_pyq)),
                        SelectChip(label: 'Practice', selected: _practice, onTap: () => setState(() => _practice = !_practice)),
                        SelectChip(label: 'Due reviews (${dueIds.length})', selected: _reviews, onTap: () => setState(() => _reviews = !_reviews)),
                      ],
                    ),
                    const SizedBox(height: Space.xl),
                    GroupCard(dividerIndent: 0, children: [
                      Padding(
                        padding: const EdgeInsets.all(Space.l),
                        child: Row(
                          children: [
                            Expanded(child: StatCell(value: '${pool.length}', label: dueInPool > 0 ? 'in pool · $dueInPool due first' : 'in pool')),
                            Expanded(child: StatCell(value: '$n', label: 'this session')),
                            Expanded(child: StatCell(value: approxMinutes(planned).replaceAll(' min', ''), label: 'minutes')),
                          ],
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(Space.l, Space.m, Space.l, Space.m),
                        child: Row(
                          children: [
                            Icon(Icons.lock_clock_outlined, size: 17, color: c.muted),
                            const SizedBox(width: Space.s),
                            Expanded(child: Text('Locked in until the time ends', style: TextStyle(color: c.muted, fontSize: 13))),
                          ],
                        ),
                      ),
                    ]),
                    const SizedBox(height: Space.l),
                    FilledButton.icon(
                      style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50)),
                      onPressed: pool.isEmpty ? null : () => _start(app, size),
                      icon: const Icon(Icons.play_arrow_rounded),
                      label: Text(pool.isEmpty ? 'No questions match' : 'Start'),
                    ),
                    if (last != null) ...[
                      const SectionLabel('Last session'),
                      GroupCard(children: [
                        SettingBlock(
                          icon: Icons.history_rounded,
                          title: '${last.correct}/${last.count} correct · ${shortDate(last.at)}',
                          subtitle: '${formatClock(Duration(seconds: last.secondsUsed))} used · ${last.overTime} over time',
                        ),
                      ]),
                    ],
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _topicPicker(BuildContext context, Subject s) {
    final c = AppColors.of(context);
    final open = _expanded == s.id;
    final chosen = s.topics.where((t) => _topics.contains(t.id)).length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SettingBlock(
          icon: Icons.tune_rounded,
          title: s.title,
          subtitle: chosen == 0 ? 'All ${s.topics.length} topics' : '$chosen of ${s.topics.length} topics',
          trailing: Icon(open ? Icons.expand_less_rounded : Icons.expand_more_rounded, color: c.muted),
          onTap: () => setState(() => _expanded = open ? null : s.id),
          child: !open
              ? null
              : Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final t in s.topics)
                      SelectChip(
                        label: t.title,
                        selected: _topics.contains(t.id),
                        onTap: () => setState(() => _topics.contains(t.id) ? _topics.remove(t.id) : _topics.add(t.id)),
                      ),
                  ],
                ),
        ),
      ],
    );
  }
}
