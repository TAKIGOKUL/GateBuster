import '../theme.dart';
import '../ui.dart';
import 'doc_view.dart';

enum HighlightAction { save, remove, readFromHere }

class HighlightResult {
  final HighlightAction action;
  final int color;
  final String note;
  final bool paragraph;
  const HighlightResult(this.action, {this.color = 0, this.note = '', this.paragraph = false});
}

/// Bottom sheet to highlight a sentence or its paragraph, pick one of three
/// soft colours and add an optional note.
Future<HighlightResult?> showHighlightSheet(
  BuildContext context, {
  required String sentenceText,
  required String paragraphText,
  required bool canParagraph,
  int? existingColor,
  String existingNote = '',
  bool existingParagraph = false,
}) {
  return showModalBottomSheet<HighlightResult>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) => _HighlightSheet(
      sentenceText: sentenceText,
      paragraphText: paragraphText,
      canParagraph: canParagraph,
      existingColor: existingColor,
      existingNote: existingNote,
      existingParagraph: existingParagraph,
    ),
  );
}

class _HighlightSheet extends StatefulWidget {
  final String sentenceText;
  final String paragraphText;
  final bool canParagraph;
  final int? existingColor;
  final String existingNote;
  final bool existingParagraph;
  const _HighlightSheet({
    required this.sentenceText,
    required this.paragraphText,
    required this.canParagraph,
    required this.existingColor,
    required this.existingNote,
    required this.existingParagraph,
  });

  @override
  State<_HighlightSheet> createState() => _HighlightSheetState();
}

class _HighlightSheetState extends State<_HighlightSheet> {
  late int _color = widget.existingColor ?? 0;
  late bool _paragraph = widget.existingParagraph;
  late final _note = TextEditingController(text: widget.existingNote);

  bool get _editing => widget.existingColor != null;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = AppColors.of(context);
    final text = _paragraph ? widget.paragraphText : widget.sentenceText;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(child: Text(_editing ? 'Edit highlight' : 'Highlight', style: theme.textTheme.titleMedium)),
                  if (_editing)
                    TextButton.icon(
                      onPressed: () => Navigator.pop(context, const HighlightResult(HighlightAction.remove)),
                      icon: const Icon(Icons.delete_outline_rounded, size: 18),
                      label: const Text('Remove'),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: ReaderColors.highlight(context, _color),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Text(text, maxLines: 6, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15.5, height: 1.5)),
              ),
              if (widget.canParagraph && !_editing) ...[
                const SizedBox(height: 12),
                SegmentedButton<bool>(
                  segments: const [
                    ButtonSegment(value: false, label: Text('Sentence'), icon: Icon(Icons.short_text_rounded)),
                    ButtonSegment(value: true, label: Text('Paragraph'), icon: Icon(Icons.notes_rounded)),
                  ],
                  selected: {_paragraph},
                  onSelectionChanged: (s) => setState(() => _paragraph = s.first),
                ),
              ],
              const SizedBox(height: 14),
              Row(
                children: [
                  for (var i = 0; i < 3; i++)
                    Padding(
                      padding: const EdgeInsets.only(right: 10),
                      child: Semantics(
                        button: true,
                        selected: _color == i,
                        label: '${ReaderColors.names[i]} highlight',
                        child: InkResponse(
                          onTap: () => setState(() => _color = i),
                          radius: 26,
                          child: Column(
                            children: [
                              AnimatedContainer(
                                duration: const Duration(milliseconds: 180),
                                width: 40,
                                height: 40,
                                decoration: BoxDecoration(
                                  color: ReaderColors.swatch(context, i),
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: _color == i ? theme.colorScheme.onSurface : Colors.transparent,
                                    width: 2,
                                  ),
                                ),
                                child: _color == i ? const Icon(Icons.check_rounded, size: 20, color: Color(0xFF2B2A33)) : null,
                              ),
                              const SizedBox(height: 4),
                              Text(ReaderColors.names[i], style: TextStyle(fontSize: 12, color: c.muted)),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _note,
                minLines: 1,
                maxLines: 4,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'Note (optional)',
                  hintText: 'Why this matters, a trick to remember it…',
                  border: OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(14))),
                ),
              ),
              const SizedBox(height: 14),
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                runSpacing: 8,
                children: [
                  TextButton.icon(
                    onPressed: () => Navigator.pop(context, const HighlightResult(HighlightAction.readFromHere)),
                    icon: const Icon(Icons.play_circle_outline_rounded, size: 20),
                    label: const Text('Read aloud from here'),
                  ),
                  FilledButton.icon(
                    onPressed: () => Navigator.pop(
                      context,
                      HighlightResult(HighlightAction.save, color: _color, note: _note.text, paragraph: _paragraph),
                    ),
                    icon: const Icon(Icons.border_color_outlined, size: 18),
                    label: Text(_editing ? 'Save changes' : 'Save highlight'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
