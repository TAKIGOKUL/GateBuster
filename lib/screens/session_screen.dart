import 'dart:async';

import 'package:flutter/services.dart' show HapticFeedback;

import '../models/attempt.dart';
import '../models/content.dart';
import '../services/focus_lock.dart';
import '../state/app_state.dart';
import '../state/practice_store.dart';
import '../theme.dart';
import '../ui.dart';
import '../utils/session_plan.dart';
import '../utils/text_utils.dart';
import '../widgets/common.dart';
import '../widgets/countdown_ring.dart';
import '../widgets/focus_overlay.dart';
import '../widgets/mistake_tags.dart';
import '../widgets/question_card.dart';
import 'progress_screen.dart' show QuestionScreen;

/// A timed session at GATE pace: whole-session timer, a per-question
/// countdown ring, over-time flags, lock-in, and an end screen.
class SessionScreen extends StatefulWidget {
  final List<String> questionIds;
  const SessionScreen({super.key, required this.questionIds});

  @override
  State<SessionScreen> createState() => _SessionScreenState();
}

class _SessionScreenState extends State<SessionScreen> with WidgetsBindingObserver {
  late final AppState app = AppScope.read(context);
  late final List<Question> _qs = [for (final id in widget.questionIds) ?app.content.question(id)];
  late final List<QuestionClock> _clocks = [for (final _ in _qs) QuestionClock()];
  late final Duration _planned = GatePace.sessionLength(_qs.length);
  final Map<int, Attempt> _results = {};
  final PageController _pages = PageController();
  final ValueNotifier<int> _tick = ValueNotifier(0);

  Timer? _timer;
  DateTime _last = DateTime.now();
  int _elapsed = 0; // whole-session seconds
  int _current = 0;
  bool _finished = false;
  bool _timeUp = false;

  bool _hidingPill = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _last = DateTime.now();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => _onTick());
    // After the first frame: starting the lock notifies the focus overlay,
    // which must not rebuild while this route is being built.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      FocusOverlay.pillHiders.value++; // the header shows the same countdown
      _hidingPill = true;
      _lock(true);
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    // Stopping notifies the focus overlay; do it once the tree is unlocked.
    final hiding = _hidingPill;
    final locked = FocusLock.instance.isActive;
    if (hiding || locked) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (hiding) FocusOverlay.pillHiders.value--;
        if (locked) _lock(false);
      });
    }
    _pages.dispose();
    _tick.dispose();
    super.dispose();
  }

  /// Starts or stops the focus lock; never lets a platform error end the session.
  void _lock(bool on) {
    try {
      unawaited((on ? FocusLock.instance.start(_planned) : FocusLock.instance.stop()).catchError((Object _) {}));
    } catch (_) {}
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Time keeps running in the background, like the real exam; catch up now.
    if (state == AppLifecycleState.resumed) _onTick(fromTimer: false);
  }

  /// One timer tick adds one second. When ticks were missed (the app was in
  /// the background), the wall-clock gap is added instead.
  void _onTick({bool fromTimer = true}) {
    if (_finished || !mounted) return;
    final now = DateTime.now();
    final gapMs = now.difference(_last).inMilliseconds;
    final caughtUp = gapMs > 2500;
    final secs = caughtUp ? (gapMs / 1000).round() : (fromTimer ? 1 : 0);
    if (secs <= 0) return;
    _last = now;
    _elapsed += secs;
    if (_qs.isNotEmpty) {
      final clock = _clocks[_current];
      final wasOver = clock.overTime;
      clock.tick(secs);
      if (!wasOver && clock.overTime) HapticFeedback.lightImpact();
    }
    if (_elapsed >= _planned.inSeconds) {
      _elapsed = _planned.inSeconds;
      _finish(timeUp: true);
      return;
    }
    _tick.value++;
  }

  void _onAttempt(int i, Attempt a) {
    final clock = _clocks[i];
    clock.frozen = true;
    if (clock.overTime) {
      a.overTime = true;
      app.persistSoon();
    }
    setState(() => _results[i] = a);
  }

  void _goTo(int i) {
    if (i < 0 || i >= _qs.length) return;
    _pages.animateToPage(i, duration: const Duration(milliseconds: 280), curve: Curves.easeOutCubic);
  }

  int get _answered => _results.length;
  int get _correct => _results.values.where((a) => a.correct).length;
  int get _overCount => _clocks.where((c) => c.overTime).length;

  void _finish({bool timeUp = false}) {
    if (_finished) return;
    _timer?.cancel();
    _lock(false);
    app.practice.addSession(SessionRecord(
      at: DateTime.now(),
      count: _qs.length,
      answered: _answered,
      correct: _correct,
      overTime: _overCount,
      secondsUsed: _elapsed,
      plannedSeconds: _planned.inSeconds,
    ));
    setState(() {
      _finished = true;
      _timeUp = timeUp;
    });
  }

  Future<void> _askFinish() async {
    final left = _qs.length - _answered;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Finish the session?'),
        content: Text(left == 0
            ? 'You have answered every question.'
            : '${plural(left, 'question')} not answered yet. They will count as skipped.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Keep going')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Finish')),
        ],
      ),
    );
    if (ok == true) _finish();
  }

  Future<void> _askLeave() async {
    final left = Duration(seconds: _planned.inSeconds - _elapsed);
    final leave = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: const Icon(Icons.lock_clock_outlined),
        title: const Text('Stay locked in?'),
        content: Text(
          'You set aside this time to focus. ${approxMinutes(left)} left in the session.\n\n'
          'Leaving ends the session now; what you answered is saved.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('End session')),
          FilledButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Stay')),
        ],
      ),
    );
    if (leave == true) _finish();
  }

  @override
  Widget build(BuildContext context) {
    if (_qs.isEmpty) {
      return Scaffold(
        appBar: AppBar(title: const Text('Timed session')),
        body: const EmptyState(icon: Icons.search_off_rounded, title: 'No questions in this session'),
      );
    }
    return PopScope(
      canPop: _finished,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _askLeave();
      },
      child: _finished ? _endView(context) : _sessionView(context),
    );
  }

  // ------------------------------------------------------------ in session
  Widget _sessionView(BuildContext context) {
    final theme = Theme.of(context);
    final c = AppColors.of(context);
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: 'Leave session',
          icon: const Icon(Icons.close_rounded),
          onPressed: _askLeave,
        ),
        title: ValueListenableBuilder<int>(
          valueListenable: _tick,
          builder: (context, _, _) {
            final left = Duration(seconds: _planned.inSeconds - _elapsed);
            return Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(formatClock(left), style: serif(32, color: c.hero, height: 1)),
                const SizedBox(width: 8),
                Text('left', style: theme.textTheme.labelLarge?.copyWith(color: c.muted)),
              ],
            );
          },
        ),
        actions: [
          Padding(
            padding: EdgeInsets.only(right: pagePadding(context).right - 4),
            child: OutlinedButton(
              style: OutlinedButton.styleFrom(minimumSize: const Size(48, 40)),
              onPressed: _askFinish,
              child: const Text('Finish'),
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          CenteredColumn(
            child: Padding(
              padding: pagePadding(context).copyWith(top: 4, bottom: 8),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Question ${_current + 1} of ${_qs.length}', style: theme.textTheme.titleMedium),
                        const SizedBox(height: 4),
                        Text(
                          '$_answered answered · ${GatePace.perQuestionSeconds ~/ 60}:${(GatePace.perQuestionSeconds % 60).toString().padLeft(2, '0')} per question',
                          style: TextStyle(color: c.muted, fontSize: 13),
                        ),
                        const SizedBox(height: 8),
                        _dots(context),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  ValueListenableBuilder<int>(
                    valueListenable: _tick,
                    builder: (context, _, _) {
                      final clock = _clocks[_current];
                      return Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          CountdownRing(clock: clock, size: 68),
                          const SizedBox(height: 4),
                          AnimatedOpacity(
                            opacity: clock.overTime ? 1 : 0,
                            duration: const Duration(milliseconds: 250),
                            child: Text('Over time',
                                style: theme.textTheme.labelMedium?.copyWith(color: theme.colorScheme.onSurface, fontWeight: FontWeight.w600)),
                          ),
                        ],
                      );
                    },
                  ),
                ],
              ),
            ),
          ),
          Expanded(
            child: PageView.builder(
              controller: _pages,
              itemCount: _qs.length,
              onPageChanged: (i) {
                setState(() => _current = i);
              },
              itemBuilder: (context, i) => _KeepAlive(
                child: ListView(
                  padding: pagePadding(context).copyWith(top: 4, bottom: 24),
                  children: [
                    CenteredColumn(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          QuestionCard(
                            key: ValueKey('session-${_qs[i].id}'),
                            question: _qs[i],
                            onAttempt: (a) => _onAttempt(i, a),
                          ),
                          const SizedBox(height: 14),
                          Row(
                            children: [
                              OutlinedButton.icon(
                                onPressed: i > 0 ? () => _goTo(i - 1) : null,
                                icon: const Icon(Icons.arrow_back_rounded, size: 18),
                                label: const Text('Previous'),
                              ),
                              const Spacer(),
                              if (i < _qs.length - 1)
                                FilledButton.icon(
                                  onPressed: () => _goTo(i + 1),
                                  icon: const Icon(Icons.arrow_forward_rounded, size: 18),
                                  label: Text(_results.containsKey(i) ? 'Next' : 'Skip for now'),
                                )
                              else
                                FilledButton.icon(
                                  onPressed: _askFinish,
                                  icon: const Icon(Icons.flag_outlined, size: 18),
                                  label: const Text('Finish'),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _dots(BuildContext context) {
    final c = AppColors.of(context);
    return Wrap(
      spacing: 4,
      runSpacing: 4,
      children: [
        for (var i = 0; i < _qs.length; i++)
          GestureDetector(
            onTap: () => _goTo(i),
            child: Tooltip(
              message: 'Question ${i + 1}',
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                width: i == _current ? 18 : 8,
                height: 8,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(4),
                  color: _results[i] != null
                      ? (_results[i]!.correct ? c.correct : c.wrong)
                      : (i == _current ? c.warm : c.sunken),
                  border: _clocks[i].overTime ? Border.all(color: overTimeColor(context), width: 1.5) : null,
                ),
              ),
            ),
          ),
      ],
    );
  }

  // ------------------------------------------------------------ end screen
  Widget _endView(BuildContext context) {
    final theme = Theme.of(context);
    final c = AppColors.of(context);
    final mistakes = [
      for (final e in _results.entries.toList()..sort((a, b) => a.key.compareTo(b.key)))
        if (!e.value.correct) e,
    ];
    final skipped = _qs.length - _answered;
    final pct = _answered == 0 ? 0 : (_correct * 100 / _answered).round();
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: Text(_timeUp ? "Time's up" : 'Session complete'),
      ),
      body: ListView(
        padding: pagePadding(context).copyWith(top: 8, bottom: 32),
        children: [
          CenteredColumn(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SoftCard(
                  padding: EdgeInsets.zero,
                  child: Padding(
                    padding: const EdgeInsets.all(22),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('SCORE',
                            style: theme.textTheme.labelSmall?.copyWith(color: c.muted, letterSpacing: 1.6, fontWeight: FontWeight.w600)),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text('$_correct', style: serif(76, color: c.hero, height: 0.95)),
                            Padding(
                              padding: const EdgeInsets.only(left: 6, bottom: 4),
                              child: Text('/ ${_qs.length}', style: serif(30, color: c.muted)),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(
                          _answered == 0
                              ? 'No questions answered this time.'
                              : '$pct% of the $_answered you answered'
                                  '${skipped > 0 ? ' · ${plural(skipped, 'question')} skipped' : ''}.',
                          style: const TextStyle(fontSize: 16),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: _EndStat(
                        icon: Icons.timer_outlined,
                        label: 'Time used',
                        value: '${formatClock(Duration(seconds: _elapsed))} of ${formatClock(_planned)}',
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _EndStat(
                        icon: Icons.hourglass_bottom_rounded,
                        label: 'Over time',
                        value: '$_overCount of ${_qs.length}',
                        color: _overCount > 0 ? overTimeColor(context).withValues(alpha: 0.28) : null,
                      ),
                    ),
                  ],
                ),
                if (_overCount > 0)
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: Text(
                      '${plural(_overCount, 'question')} took longer than the GATE pace of 2:46. '
                      'Over-time answers show up on the Progress page.',
                      style: TextStyle(color: c.muted),
                    ),
                  ),
                SectionLabel('Mistakes', trailing: Text('${mistakes.length}', style: TextStyle(color: c.muted))),
                if (mistakes.isEmpty)
                  SoftCard(
                    child: Text(
                      _answered == 0 ? 'Nothing answered, so nothing to review.' : 'No mistakes. Lovely work.',
                      style: TextStyle(color: c.muted),
                    ),
                  ),
                for (final e in mistakes) _MistakeTile(question: _qs[e.key], attempt: e.value, number: e.key + 1),
                const SizedBox(height: 20),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    FilledButton.icon(
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(Icons.replay_rounded),
                      label: const Text('New session'),
                    ),
                    OutlinedButton(
                      onPressed: () => Navigator.of(context).popUntil((r) => r.isFirst),
                      child: const Text('Done'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _EndStat extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final Color? color;
  const _EndStat({required this.icon, required this.label, required this.value, this.color});

  @override
  Widget build(BuildContext context) => Card(
        color: color ?? Theme.of(context).colorScheme.secondaryContainer,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Icon(icon),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(label, style: TextStyle(color: AppColors.of(context).muted, fontSize: 12.5)),
                    Text(value, style: Theme.of(context).textTheme.titleSmall),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
}

class _MistakeTile extends StatelessWidget {
  final Question question;
  final Attempt attempt;
  final int number;
  const _MistakeTile({required this.question, required this.attempt, required this.number});

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final theme = Theme.of(context);
    final c = AppColors.of(context);
    final a = app.attemptById(attempt.id) ?? attempt;
    final topic = app.content.topic(question.topicId);
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: theme.colorScheme.surfaceContainerLow, borderRadius: BorderRadius.circular(16)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 6,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text('Q$number · ${question.kind == QKind.pyq ? question.pyqLabel : 'Practice · ${question.typeLabel}'}',
                  style: TextStyle(color: c.muted, fontSize: 12.5)),
              if (a.overTime) Pill('Over time', icon: Icons.hourglass_bottom_rounded, color: overTimeColor(context).withValues(alpha: 0.3)),
            ],
          ),
          const SizedBox(height: 4),
          Text(markdownToPlain(question.q).replaceAll('\n', ' '),
              maxLines: 3, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15, height: 1.45)),
          const SizedBox(height: 6),
          Text('Your answer: ${a.userAnswer.isEmpty ? '–' : a.userAnswer}  ·  Correct: ${question.answerDisplay}'),
          if (topic != null) Text(topic.title, style: TextStyle(color: c.muted, fontSize: 13)),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              ActionChip(
                avatar: Icon(a.tag == null ? Icons.sell_outlined : Icons.sell_rounded, size: 16),
                label: Text(a.tag?.label ?? 'Add tag'),
                backgroundColor: a.tag == null ? null : c.cool.withValues(alpha: 0.3),
                onPressed: () async {
                  final (changed, tag) = await pickMistakeTag(context, a.tag);
                  if (changed) app.tagAttempt(a.id, tag);
                },
              ),
              TextButton.icon(
                onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => QuestionScreen(questionId: question.id))),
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

class _KeepAlive extends StatefulWidget {
  final Widget child;
  const _KeepAlive({required this.child});

  @override
  State<_KeepAlive> createState() => _KeepAliveState();
}

class _KeepAliveState extends State<_KeepAlive> with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return widget.child;
  }
}
