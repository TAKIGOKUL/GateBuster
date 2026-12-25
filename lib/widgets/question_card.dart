import '../models/attempt.dart';
import '../models/content.dart';
import '../services/links.dart';
import '../state/app_state.dart';
import '../theme.dart';
import '../ui.dart';
import '../utils/answer_check.dart';
import 'approach_expander.dart';
import 'common.dart';
import 'markdown_view.dart';
import 'mistake_tags.dart';

/// The full answering UI for one question: options / number field, Check,
/// feedback, explanation, mistake tagging, source and Google AI Mode.
class QuestionBody extends StatefulWidget {
  final Question question;
  final bool showMeta;
  final VoidCallback? onAttempted;
  /// Called with the recorded attempt (once per card).
  final ValueChanged<Attempt>? onAttempt;
  const QuestionBody({super.key, required this.question, this.showMeta = true, this.onAttempted, this.onAttempt});

  @override
  State<QuestionBody> createState() => _QuestionBodyState();
}

class _QuestionBodyState extends State<QuestionBody> {
  final Set<String> _selected = {};
  final TextEditingController _nat = TextEditingController();
  bool _checked = false;
  bool _revealed = false;
  bool _correct = false;
  bool _tagDismissed = false;
  bool _recorded = false; // one recorded attempt per card session
  Attempt? _attempt;

  Question get q => widget.question;

  @override
  void didUpdateWidget(covariant QuestionBody old) {
    super.didUpdateWidget(old);
    if (old.question.id != widget.question.id) _reset(full: true);
  }

  @override
  void dispose() {
    _nat.dispose();
    super.dispose();
  }

  void _reset({bool full = false}) {
    setState(() {
      _selected.clear();
      _nat.clear();
      _checked = false;
      _revealed = false;
      _correct = false;
      _tagDismissed = false;
      if (full) {
        _recorded = false;
        _attempt = null;
      }
    });
  }

  bool get _canCheck => q.type == QType.nat ? parseNumber(_nat.text) != null : _selected.isNotEmpty;

  String get _userAnswer {
    if (q.type == QType.nat) return _nat.text.trim();
    final l = _selected.toList()..sort();
    return l.join(', ');
  }

  /// Picking the option of a single-answer question submits it. Questions with
  /// several right options wait for Check.
  void _pick(String letter) {
    setState(() {
      if (q.type == QType.mcq) {
        _selected
          ..clear()
          ..add(letter);
      } else if (!_selected.remove(letter)) {
        _selected.add(letter);
      }
    });
    if (q.type == QType.mcq) _check();
  }

  void _check() {
    if (!_canCheck) return;
    FocusScope.of(context).unfocus();
    final ok = isCorrect(q, selected: _selected, nat: _nat.text);
    setState(() {
      _checked = true;
      _correct = ok;
    });
    if (!_recorded) {
      _recorded = true;
      _attempt = AppScope.read(context).recordAttempt(q, correct: ok, userAnswer: _userAnswer);
      widget.onAttempt?.call(_attempt!);
      widget.onAttempted?.call();
    }
  }

  void _reveal() {
    setState(() {
      _checked = true;
      _revealed = true;
      _correct = false;
    });
    if (!_recorded) {
      _recorded = true;
      _attempt = AppScope.read(context).recordAttempt(q, correct: false, userAnswer: '(showed answer)', revealed: true);
      widget.onAttempt?.call(_attempt!);
      widget.onAttempted?.call();
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final theme = Theme.of(context);
    final c = AppColors.of(context);
    final prev = app.lastResult[q.id];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.showMeta) ...[
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Pill(q.kind == QKind.pyq ? q.pyqLabel : 'Practice · ${q.typeLabel}',
                  color: q.kind == QKind.pyq ? theme.colorScheme.tertiaryContainer : theme.colorScheme.secondaryContainer),
              if (prev != null && !_checked)
                Pill(prev ? 'Last time: correct' : 'Last time: missed',
                    icon: prev ? Icons.check_rounded : Icons.replay_rounded),
            ],
          ),
          const SizedBox(height: 12),
        ],
        Md(q.q),
        const SizedBox(height: 14),
        if (q.type == QType.msq && !_checked)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text('Select all that apply.', style: TextStyle(color: c.muted, fontSize: 13)),
          ),
        if (q.type == QType.nat) _natField(context) else ..._optionTiles(context),
        const SizedBox(height: 12),
        _buttons(context),
        if (_checked) ...[
          const SizedBox(height: 14),
          _feedback(context),
          if (!_correct && _attempt != null && !_tagDismissed) ...[
            const SizedBox(height: 14),
            MistakeTagChips(
              selected: app.attemptById(_attempt!.id)?.tag,
              onChanged: (t) => app.tagAttempt(_attempt!.id, t),
              onSkip: () => setState(() => _tagDismissed = true),
            ),
          ],
          if (q.explanation.trim().isNotEmpty) ...[
            const SizedBox(height: 16),
            Text('Explanation', style: theme.textTheme.titleSmall),
            const SizedBox(height: 6),
            Md(q.explanation, fontSize: 16),
            const SizedBox(height: 12),
            ApproachExpander(question: q),
          ],
        ],
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            FilledButton.tonalIcon(
              onPressed: () => openExternal(context, googleAiModeUrl(q)),
              icon: const Icon(Icons.auto_awesome_outlined, size: 18),
              label: const Text('Ask Google AI Mode'),
            ),
            if (q.source != null && q.source!.startsWith('http'))
              TextButton.icon(
                onPressed: () => openExternal(context, q.source!),
                icon: const Icon(Icons.open_in_new_rounded, size: 18),
                label: const Text('Source'),
              ),
          ],
        ),
      ],
    );
  }

  Widget _natField(BuildContext context) {
    final c = AppColors.of(context);
    Color? border;
    if (_checked && !_revealed) border = _correct ? c.correct : c.wrong;
    return TextField(
      controller: _nat,
      enabled: !_checked,
      keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
      textInputAction: TextInputAction.done,
      onChanged: (_) => setState(() {}),
      onSubmitted: (_) => _check(),
      style: const TextStyle(fontSize: 17),
      decoration: InputDecoration(
        labelText: 'Your answer (a number)',
        prefixIcon: const Icon(Icons.pin_outlined),
        disabledBorder: border == null
            ? null
            : OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: border, width: 1.5)),
      ),
    );
  }

  List<Widget> _optionTiles(BuildContext context) {
    final theme = Theme.of(context);
    final c = AppColors.of(context);
    final answer = q.answerLetters;
    final tiles = <Widget>[];
    for (var i = 0; i < q.options.length && i < optionLetters.length; i++) {
      final letter = optionLetters[i];
      final sel = _selected.contains(letter);
      final isAns = answer.contains(letter);
      Color bg = theme.colorScheme.surfaceContainerLow;
      Color border = theme.colorScheme.outline;
      IconData? trailing;
      if (_checked) {
        if (isAns) {
          bg = Color.alphaBlend(c.correct.withValues(alpha: 0.18), theme.colorScheme.surface);
          border = c.correct;
          trailing = Icons.check_circle_rounded;
        } else if (sel) {
          bg = Color.alphaBlend(c.wrong.withValues(alpha: 0.16), theme.colorScheme.surface);
          border = c.wrong;
          trailing = Icons.cancel_rounded;
        }
      } else if (sel) {
        bg = theme.colorScheme.primaryContainer;
        border = theme.colorScheme.primary;
      }
      tiles.add(Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Material(
          color: bg,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: BorderSide(color: border)),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: _checked
                ? null
                : () => _pick(letter),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 30,
                    height: 30,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      shape: q.type == QType.msq ? BoxShape.rectangle : BoxShape.circle,
                      borderRadius: q.type == QType.msq ? BorderRadius.circular(8) : null,
                      color: sel ? theme.colorScheme.primary : theme.colorScheme.surface,
                      border: Border.all(color: sel ? theme.colorScheme.primary : theme.colorScheme.outline),
                    ),
                    child: Text(letter,
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          color: sel ? theme.colorScheme.onPrimary : theme.colorScheme.onSurface,
                        )),
                  ),
                  const SizedBox(width: 12),
                  Expanded(child: Padding(padding: const EdgeInsets.only(top: 2), child: Md(q.options[i], fontSize: 16))),
                  if (trailing != null) ...[
                    const SizedBox(width: 8),
                    Icon(trailing, color: isAns ? c.correct : c.wrong),
                  ],
                ],
              ),
            ),
          ),
        ),
      ));
    }
    return tiles;
  }

  Widget _buttons(BuildContext context) {
    if (_checked) {
      return Align(
        alignment: Alignment.centerLeft,
        child: OutlinedButton.icon(
          onPressed: () => _reset(),
          icon: const Icon(Icons.refresh_rounded, size: 18),
          label: const Text('Try again'),
        ),
      );
    }
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        if (q.type != QType.mcq) FilledButton(onPressed: _canCheck ? _check : null, child: const Text('Check')),
        TextButton(onPressed: _reveal, child: const Text('Show answer')),
      ],
    );
  }

  Widget _feedback(BuildContext context) {
    final c = AppColors.of(context);
    final theme = Theme.of(context);
    final color = _revealed ? theme.colorScheme.tertiary : (_correct ? c.correct : c.wrong);
    final title = _revealed ? 'Answer: ${q.answerDisplay}' : (_correct ? 'Correct, well done.' : 'Not quite.');
    final sub = _revealed
        ? 'Shown without answering, so it counts as a miss in your progress.'
        : (_correct
            ? (q.type == QType.nat ? 'Accepted answer: ${q.answerDisplay}' : null)
            : 'You answered ${_userAnswer.isEmpty ? '–' : _userAnswer}. Correct answer: ${q.answerDisplay}.');
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Color.alphaBlend(color.withValues(alpha: 0.16), theme.colorScheme.surface),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(_revealed ? Icons.visibility_outlined : (_correct ? Icons.check_circle_rounded : Icons.error_outline_rounded),
              color: color),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: theme.textTheme.titleSmall),
                if (sub != null) ...[const SizedBox(height: 2), Text(sub, style: TextStyle(color: c.muted))],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// [QuestionBody] inside a soft card.
class QuestionCard extends StatelessWidget {
  final Question question;
  final VoidCallback? onAttempted;
  final ValueChanged<Attempt>? onAttempt;
  final String? title;
  const QuestionCard({super.key, required this.question, this.onAttempted, this.onAttempt, this.title});

  @override
  Widget build(BuildContext context) => Card(
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (title != null) ...[
                Text(title!, style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 10),
              ],
              QuestionBody(question: question, onAttempted: onAttempted, onAttempt: onAttempt),
            ],
          ),
        ),
      );
}
