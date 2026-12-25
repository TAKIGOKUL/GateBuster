import 'dart:math' as math;

import 'package:flutter/services.dart' show KeyDownEvent, KeyEvent, LogicalKeyboardKey;

import '../models/content.dart';
import '../state/app_state.dart';
import '../state/practice_store.dart';
import '../theme.dart';
import '../ui.dart';
import '../utils/flashcards.dart';
import '../widgets/common.dart';
import '../widgets/markdown_view.dart';

/// Builds the flashcard decks from the content and the practice store.
class Decks {
  final AppState app;
  Decks(this.app);

  PracticeStore get store => app.practice;

  bool _missed(Question q) => app.lastResult[q.id] == false || store.inQueue(q.id);

  List<Flashcard> forTopics(Iterable<Topic> topics) => [
        for (final t in topics) ...keyPointCards(t),
        for (final t in topics)
          for (final q in [...t.pyqs, ...t.practice])
            if (_missed(q)) questionCard(q, t),
      ];

  List<Flashcard> missedQuestions() => [
        for (final t in app.content.allTopics)
          for (final q in [...t.pyqs, ...t.practice])
            if (_missed(q)) questionCard(q, t),
      ];

  /// Cards due in the spaced-repetition queue (questions and key points).
  List<Flashcard> due() {
    final dueKp = store.dueCardIds().toSet();
    return [
      for (final q in store.dueQuestions()) questionCard(q, app.content.topic(q.topicId)),
      if (dueKp.isNotEmpty)
        for (final t in app.content.allTopics)
          for (final card in keyPointCards(t))
            if (dueKp.contains(card.id)) card,
    ];
  }
}

/// Deck chooser: due cards, missed questions, and one deck per subject/topic.
class FlashcardsScreen extends StatefulWidget {
  const FlashcardsScreen({super.key});

  static Route<void> route() => MaterialPageRoute(builder: (_) => const FlashcardsScreen());

  @override
  State<FlashcardsScreen> createState() => _FlashcardsScreenState();
}

class _FlashcardsScreenState extends State<FlashcardsScreen> {
  String? _open;

  Future<void> _startDeck(String title, List<Flashcard> cards, {bool forceAll = false}) async {
    final store = AppScope.read(context).practice;
    var deck = forceAll ? cards : cards.where((c) => !store.isMastered(c.id) || store.isDue(c.id)).toList();
    if (cards.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('No cards in this deck yet.')));
      return;
    }
    if (deck.isEmpty) {
      final again = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('All mastered'),
          content: Text('You have mastered every card in "$title". Go through them all again?'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Not now')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Go again')),
          ],
        ),
      );
      if (again != true) return;
      deck = cards;
    }
    if (!mounted) return;
    deck = List.of(deck)..shuffle(math.Random());
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => FlashcardSessionScreen(title: title, cards: deck)));
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final store = app.practice;
    final c = AppColors.of(context);
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final decks = Decks(app);
        final due = decks.due();
        final missed = decks.missedQuestions();
        return Scaffold(
          appBar: AppBar(title: const Text('Flashcards')),
          body: ListView(
            padding: pagePadding(context).copyWith(top: 8, bottom: 32),
            children: [
              CenteredColumn(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    GroupCard(dividerIndent: SettingBlock.indent, children: [
                      if (due.isNotEmpty)
                        _DeckTile(
                          icon: Icons.event_repeat_rounded,
                          color: c.cool,
                          title: 'Due for review',
                          subtitle: '${plural(due.length, 'card')} due today',
                          onTap: () => _startDeck('Due for review', due, forceAll: true),
                        ),
                      _DeckTile(
                        icon: Icons.replay_rounded,
                        color: c.warm,
                        title: 'Missed questions',
                        subtitle: missed.isEmpty
                            ? 'Wrong answers become cards here'
                            : '${plural(missed.length, 'card')} · ${store.masteredCount(missed.map((e) => e.id))} mastered',
                        onTap: missed.isEmpty ? null : () => _startDeck('Missed questions', missed),
                      ),
                    ]),
                    const SectionLabel('Subjects'),
                    GroupCard(dividerIndent: 0, children: [for (final s in app.content.subjects) _subjectDeck(context, decks, s)]),
                    const SectionLabel('Swipe'),
                    GroupCard(children: [
                      SettingBlock(
                        icon: Icons.swipe_outlined,
                        title: 'Swap swipe directions',
                        subtitle: store.swapSwipe ? 'Left mastered · right repeat' : 'Right mastered · left repeat',
                        trailing: Switch(value: store.swapSwipe, onChanged: (v) => store.swapSwipe = v),
                        onTap: () => store.swapSwipe = !store.swapSwipe,
                      ),
                    ]),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _subjectDeck(BuildContext context, Decks decks, Subject s) {
    final store = decks.store;
    final c = AppColors.of(context);
    final all = decks.forTopics(s.topics);
    final open = _open == s.id;
    final mastered = store.masteredCount(all.map((e) => e.id));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SettingBlock(
          icon: Icons.style_outlined,
          color: c.warm,
          title: s.title,
          subtitle: '${plural(all.length, 'card')} · $mastered mastered',
          onTap: () => _startDeck(s.title, all),
          trailing: IconButton(
            tooltip: open ? 'Hide topics' : 'Choose a topic',
            visualDensity: VisualDensity.compact,
            icon: Icon(open ? Icons.expand_less_rounded : Icons.expand_more_rounded, color: c.muted),
            onPressed: () => setState(() => _open = open ? null : s.id),
          ),
        ),
        if (open)
          Container(
            color: AppColors.of(context).tint,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Hairline(),
                for (var i = 0; i < s.topics.length; i++)
                  Builder(builder: (context) {
                    final t = s.topics[i];
                    final cards = decks.forTopics([t]);
                    final m = store.masteredCount(cards.map((e) => e.id));
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (i > 0) const Hairline(indent: SettingBlock.indent),
                        InkWell(
                          onTap: () => _startDeck(t.title, cards),
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(SettingBlock.indent, 11, 16, 11),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(t.title, style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w500, color: Theme.of(context).colorScheme.onSurface)),
                                      Text('${plural(cards.length, 'card')} · $m mastered', style: TextStyle(color: c.muted, fontSize: 12.5)),
                                    ],
                                  ),
                                ),
                                if (cards.isNotEmpty && m == cards.length) Icon(Icons.check_circle_rounded, size: 18, color: c.correct),
                              ],
                            ),
                          ),
                        ),
                      ],
                    );
                  }),
              ],
            ),
          ),
      ],
    );
  }
}

class _DeckTile extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final VoidCallback? onTap;
  const _DeckTile({required this.icon, required this.color, required this.title, required this.subtitle, this.onTap});

  @override
  Widget build(BuildContext context) => SettingBlock(
        icon: icon,
        color: color,
        title: title,
        subtitle: subtitle,
        onTap: onTap,
        trailing: onTap == null ? null : Icon(Icons.chevron_right_rounded, size: 20, color: AppColors.of(context).muted),
      );
}

/// One pass through a deck: tap to show the answer, swipe or press to sort.
class FlashcardSessionScreen extends StatefulWidget {
  final String title;
  final List<Flashcard> cards;
  const FlashcardSessionScreen({super.key, required this.title, required this.cards});

  @override
  State<FlashcardSessionScreen> createState() => _FlashcardSessionScreenState();
}

class _FlashcardSessionScreenState extends State<FlashcardSessionScreen> with TickerProviderStateMixin {
  late final List<Flashcard> _queue = List.of(widget.cards);
  late final AnimationController _drag = AnimationController.unbounded(vsync: this);
  final FocusNode _focus = FocusNode();
  int _mastered = 0;
  int _repeats = 0;
  bool _busy = false;
  bool _shown = false;

  PracticeStore get _store => AppScope.read(context).practice;

  @override
  void dispose() {
    _drag.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _toggleAnswer() {
    if (_queue.isEmpty) return;
    setState(() => _shown = !_shown);
  }

  /// [right] is the physical direction; what it means depends on the setting.
  Future<void> _sort({required bool right, double width = 400}) async {
    if (_busy || _queue.isEmpty) return;
    _busy = true;
    final mastered = right != _store.swapSwipe;
    await _drag.animateTo(right ? width * 1.3 : -width * 1.3,
        duration: const Duration(milliseconds: 220), curve: Curves.easeIn);
    final card = _queue.removeAt(0);
    if (mastered) {
      _store.setMastered(card.id, true);
      _store.recordCardResult(card.id, correct: true);
      _mastered++;
    } else {
      _store.setMastered(card.id, false);
      _store.recordCardResult(card.id, correct: false);
      _repeats++;
      _queue.insert(math.min(3, _queue.length), card); // comes back later this session
    }
    _shown = false;
    _drag.value = 0;
    _busy = false;
    if (mounted) setState(() {});
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent e) {
    if (e is! KeyDownEvent) return KeyEventResult.ignored;
    final w = MediaQuery.sizeOf(context).width;
    if (e.logicalKey == LogicalKeyboardKey.arrowRight) {
      _sort(right: true, width: w);
    } else if (e.logicalKey == LogicalKeyboardKey.arrowLeft) {
      _sort(right: false, width: w);
    } else if (e.logicalKey == LogicalKeyboardKey.space || e.logicalKey == LogicalKeyboardKey.enter ||
        e.logicalKey == LogicalKeyboardKey.arrowUp || e.logicalKey == LogicalKeyboardKey.arrowDown) {
      _toggleAnswer();
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final swap = app.practice.swapSwipe;
    final total = widget.cards.length;
    return Focus(
      focusNode: _focus,
      autofocus: true,
      onKeyEvent: _onKey,
      child: Scaffold(
        appBar: AppBar(
          title: Text(widget.title, overflow: TextOverflow.ellipsis),
          actions: [
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: Center(child: Pill('$_mastered/$total mastered', icon: Icons.check_rounded)),
            ),
          ],
        ),
        body: SafeArea(
          child: _queue.isEmpty ? _done(context) : _cardArea(context, swap),
        ),
      ),
    );
  }

  Widget _cardArea(BuildContext context, bool swap) {
    final theme = Theme.of(context);
    final c = AppColors.of(context);
    final card = _queue.first;
    final leftLabel = swap ? 'Mastered' : 'Repeat';
    final rightLabel = swap ? 'Repeat' : 'Mastered';
    return LayoutBuilder(builder: (context, cons) {
      final w = cons.maxWidth;
      return Column(
        children: [
          Padding(
            padding: pagePadding(context).copyWith(top: 4, bottom: 8),
            child: CenteredColumn(
              maxWidth: 620,
              child: Row(
                children: [
                  Text('${_queue.length} left', style: TextStyle(color: c.muted)),
                  const Spacer(),
                  if (_repeats > 0) Text('$_repeats to repeat', style: TextStyle(color: c.muted)),
                ],
              ),
            ),
          ),
          Expanded(
            child: Padding(
              padding: pagePadding(context),
              child: CenteredColumn(
                maxWidth: 620,
                child: GestureDetector(
                  onTap: _toggleAnswer,
                  onHorizontalDragUpdate: (d) => _drag.value += d.delta.dx,
                  onHorizontalDragEnd: (d) {
                    final v = d.primaryVelocity ?? 0;
                    if (_drag.value.abs() > w * 0.22 || v.abs() > 900) {
                      _sort(right: (_drag.value + v * 0.05) > 0, width: w);
                    } else {
                      _drag.animateTo(0, duration: const Duration(milliseconds: 200), curve: Curves.easeOut);
                    }
                  },
                  child: AnimatedBuilder(
                    animation: _drag,
                    builder: (context, _) {
                      final dx = _drag.value;
                      final hint = (dx / (w * 0.22)).clamp(-1.0, 1.0);
                      final good = (hint > 0) != swap;
                      final tint = hint == 0 ? null : (good ? c.correct : c.cool).withValues(alpha: 0.22 * hint.abs());
                      return Transform.translate(
                        offset: Offset(dx, 0),
                        child: Transform.rotate(
                          angle: dx / 1400,
                          child: _CardFace(
                            card: card,
                            shown: _shown,
                            tint: tint,
                            label: hint.abs() > 0.35 ? (hint > 0 ? rightLabel : leftLabel) : null,
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),
            ),
          ),
          Padding(
            padding: pagePadding(context).copyWith(top: 12, bottom: 16),
            child: CenteredColumn(
              maxWidth: 620,
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _sort(right: false, width: w),
                      icon: Icon(swap ? Icons.check_rounded : Icons.replay_rounded, size: 18),
                      label: Text(leftLabel),
                    ),
                  ),
                  const SizedBox(width: 10),
                  IconButton.filledTonal(
                    tooltip: _shown ? 'Hide answer (Space)' : 'Show answer (Space)',
                    onPressed: _toggleAnswer,
                    icon: Icon(_shown ? Icons.visibility_off_outlined : Icons.visibility_outlined),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: swap ? theme.colorScheme.secondaryContainer : theme.colorScheme.primary,
                        foregroundColor: swap ? theme.colorScheme.onSecondaryContainer : theme.colorScheme.onPrimary,
                      ),
                      onPressed: () => _sort(right: true, width: w),
                      icon: Icon(swap ? Icons.replay_rounded : Icons.check_rounded, size: 18),
                      label: Text(rightLabel),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      );
    });
  }

  Widget _done(BuildContext context) {
    final c = AppColors.of(context);
    return ListView(
      padding: pagePadding(context).copyWith(top: 24, bottom: 32),
      children: [
        CenteredColumn(
          maxWidth: 620,
          child: SoftCard(
            padding: EdgeInsets.zero,
            child: Padding(
              padding: const EdgeInsets.all(22),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Deck done', style: serif(34, color: c.hero)),
                  const SizedBox(height: 8),
                  Text(
                    '${plural(_mastered, 'card')} mastered'
                    '${_repeats > 0 ? ', ${plural(_repeats, 'repeat')} along the way' : ''}.',
                    style: const TextStyle(fontSize: 16),
                  ),
                  if (_repeats > 0) ...[
                    const SizedBox(height: 4),
                    Text('Cards you repeated are in your review queue for tomorrow.', style: TextStyle(color: c.muted)),
                  ],
                  const SizedBox(height: 16),
                  FilledButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Back to decks')),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _CardFace extends StatefulWidget {
  final Flashcard card;
  final bool shown;
  final Color? tint;
  final String? label;
  const _CardFace({required this.card, required this.shown, this.tint, this.label});

  @override
  State<_CardFace> createState() => _CardFaceState();
}

class _CardFaceState extends State<_CardFace> {
  final _scroll = ScrollController();

  Flashcard get card => widget.card;
  bool get shown => widget.shown;
  Color? get tint => widget.tint;
  String? get label => widget.label;

  @override
  void didUpdateWidget(_CardFace old) {
    super.didUpdateWidget(old);
    if (old.card.id != card.id && _scroll.hasClients) _scroll.jumpTo(0);
    // Bring the marked answer and explanation into view once revealed.
    if (shown && !old.shown) {
      Future<void>.delayed(const Duration(milliseconds: 240), () {
        if (mounted && _scroll.hasClients) {
          _scroll.animateTo(_scroll.position.maxScrollExtent,
              duration: const Duration(milliseconds: 280), curve: Curves.easeOut);
        }
      });
    }
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = AppColors.of(context);
    final base = theme.colorScheme.surface;
    final isQuestion = card.kind == CardKind.question;
    return Material(
      color: tint == null ? base : Color.alphaBlend(tint!, base),
      shape: squircle(Radii.card, side: BorderSide(color: theme.colorScheme.outline)),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.all(22),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Pill(card.topicTitle),
                Text(
                  isQuestion ? 'Missed question${card.questionType == null ? '' : ' · ${card.questionType}'}' : 'Key point',
                  style: TextStyle(color: c.muted, fontSize: 13),
                ),
                if (label != null) Pill(label!, foreground: c.warmText),
              ],
            ),
            const SizedBox(height: 16),
            Expanded(
              child: SingleChildScrollView(
                controller: _scroll,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Md(card.front, fontSize: isQuestion ? 17 : 22),
                    if (card.options.isNotEmpty) ...[
                      const SizedBox(height: 14),
                      for (var i = 0; i < card.options.length; i++)
                        _OptionRow(
                          letter: String.fromCharCode(65 + i),
                          text: card.options[i],
                          right: shown && card.answerLetters.contains(String.fromCharCode(65 + i)),
                          dim: shown && !card.answerLetters.contains(String.fromCharCode(65 + i)),
                        ),
                    ],
                    AnimatedSize(
                      duration: const Duration(milliseconds: 220),
                      curve: Curves.easeOut,
                      alignment: Alignment.topCenter,
                      child: shown
                          ? Padding(
                              padding: const EdgeInsets.only(top: 14),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Divider(height: 1, color: theme.colorScheme.outlineVariant),
                                  const SizedBox(height: 14),
                                  Md(card.back, fontSize: isQuestion ? 16 : 19),
                                ],
                              ),
                            )
                          : const SizedBox(width: double.infinity),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              shown ? 'Swipe to sort' : 'Tap to show the answer',
              textAlign: TextAlign.center,
              style: TextStyle(color: c.muted, fontSize: 13),
            ),
          ],
        ),
      ),
    );
  }
}

class _OptionRow extends StatelessWidget {
  final String letter;
  final String text;
  final bool right;
  final bool dim;
  const _OptionRow({required this.letter, required this.text, required this.right, required this.dim});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = AppColors.of(context);
    final border = right ? c.correct : theme.colorScheme.outlineVariant;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: AnimatedOpacity(
        duration: const Duration(milliseconds: 200),
        opacity: dim ? 0.55 : 1,
        child: Material(
          color: right ? c.correct.withValues(alpha: 0.12) : Colors.transparent,
          shape: squircle(Radii.control, side: BorderSide(color: border, width: right ? 1.5 : 1)),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 22,
                  child: Text(letter, style: TextStyle(fontWeight: FontWeight.w600, color: right ? c.correct : c.muted)),
                ),
                Expanded(child: Md(text, fontSize: 15)),
                if (right) ...[
                  const SizedBox(width: 8),
                  Icon(Icons.check_circle_rounded, size: 18, color: c.correct),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
