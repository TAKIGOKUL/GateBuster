import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';

import '../theme.dart';
import '../ui.dart';
import 'reading_doc.dart';

/// Colours for the sentence being read and the three highlight colours.
class ReaderColors {
  static const names = ['Butter', 'Sage', 'Lavender'];

  /// Sentence being read aloud: coral at ~22 %.
  static Color active(BuildContext context) => Theme.of(context).brightness == Brightness.dark
      ? const Color(0xFFF78A6F).withValues(alpha: 0.24)
      : const Color(0xFFF76F53).withValues(alpha: 0.22);

  static Color highlight(BuildContext context, int i) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    switch (i.clamp(0, 2)) {
      case 0:
        return dark ? const Color(0xFFE8D48A).withValues(alpha: 0.26) : const Color(0xFFF5E6A8);
      case 1:
        return dark ? const Color(0xFF8CC7A1).withValues(alpha: 0.26) : const Color(0xFFD3E5D6);
      default:
        return dark ? const Color(0xFFB7B3EC).withValues(alpha: 0.28) : const Color(0xFFDFDDF4);
    }
  }

  /// A stronger swatch of highlight colour [i] for buttons and list bars.
  static Color swatch(BuildContext context, int i) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    switch (i.clamp(0, 2)) {
      case 0:
        return dark ? const Color(0xFFE8D48A) : const Color(0xFFE3C55E);
      case 1:
        return dark ? const Color(0xFF8CC7A1) : const Color(0xFF8DB89A);
      default:
        return dark ? const Color(0xFFB7B3EC) : const Color(0xFFA9A5DC);
    }
  }

  static Color link(BuildContext context) => AppColors.of(context).warmText;
}

/// A saved highlight drawn over a sentence.
class HighlightMark {
  final String id;
  final int color;
  final bool hasNote;
  const HighlightMark(this.id, this.color, this.hasNote);
}

/// Everything the block widgets need from the reader.
class DocViewContext {
  final ReadingDoc doc;
  /// Sentence being read (-1 when none).
  final ValueListenable<int> active;
  final Map<int, HighlightMark> marks;
  /// Called with a sentence index when it is tapped (null: taps do nothing).
  final void Function(int sentence)? onTap;
  final void Function(int sentence, Offset globalPosition) onLongPress;
  final void Function(String href) onLink;
  final GlobalKey Function(int blockId) keyFor;
  final double fontSize;

  const DocViewContext({
    required this.doc,
    required this.active,
    required this.marks,
    required this.onTap,
    required this.onLongPress,
    required this.onLink,
    required this.keyFor,
    this.fontSize = 17,
  });
}

/// Rebuilds only when the active sentence enters or leaves [first]..[last].
class ActiveRange extends StatefulWidget {
  final ValueListenable<int> active;
  final int first;
  final int last;
  final Widget Function(BuildContext context, int active) builder;
  /// Rebuild only when the active sentence enters or leaves the range, not
  /// when it moves within it.
  final bool membershipOnly;
  const ActiveRange({
    super.key,
    required this.active,
    required this.first,
    required this.last,
    required this.builder,
    this.membershipOnly = false,
  });

  @override
  State<ActiveRange> createState() => _ActiveRangeState();
}

class _ActiveRangeState extends State<ActiveRange> {
  late int _value;

  bool _in(int v) => v >= widget.first && v <= widget.last;

  @override
  void initState() {
    super.initState();
    _value = widget.active.value;
    widget.active.addListener(_changed);
  }

  @override
  void didUpdateWidget(covariant ActiveRange old) {
    super.didUpdateWidget(old);
    if (old.active != widget.active) {
      old.active.removeListener(_changed);
      widget.active.addListener(_changed);
    }
    _value = widget.active.value;
  }

  @override
  void dispose() {
    widget.active.removeListener(_changed);
    super.dispose();
  }

  void _changed() {
    final v = widget.active.value;
    final rebuild = widget.membershipOnly ? _in(v) != _in(_value) : (_in(v) || _in(_value));
    _value = v;
    if (rebuild && mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _in(_value) ? _value : -1);
}

/// A run of flowing text whose sentences can be highlighted, tapped and
/// long-pressed.
class SentenceText extends StatelessWidget {
  final TextBlock block;
  final DocViewContext ctx;
  final TextStyle style;
  const SentenceText({super.key, required this.block, required this.ctx, required this.style});

  @override
  Widget build(BuildContext context) {
    if (block.sentences.isEmpty) return Text(block.text, style: style);
    final textKey = ctx.keyFor(block.id);
    return ActiveRange(
      active: ctx.active,
      first: block.sentences.first,
      last: block.sentences.last,
      builder: (context, act) {
        final spans = _spans(context, act);
        final hasLinks = block.runs.any((r) => r.href != null);
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapUp: ctx.onTap == null && !hasLinks ? null : (d) => _tap(textKey, d.globalPosition),
          onLongPressStart: (d) => _withSentence(textKey, d.globalPosition, (i) => ctx.onLongPress(i, d.globalPosition)),
          onSecondaryTapUp: (d) => _withSentence(textKey, d.globalPosition, (i) => ctx.onLongPress(i, d.globalPosition)),
          child: Text.rich(TextSpan(children: spans), key: textKey, style: style),
        );
      },
    );
  }

  int? _offsetAt(GlobalKey key, Offset global) {
    final ro = key.currentContext?.findRenderObject();
    if (ro is! RenderParagraph || !ro.attached) return null;
    final local = ro.globalToLocal(global);
    return ro.getPositionForOffset(local).offset;
  }

  int _sentenceAt(int offset) {
    var best = block.sentences.first;
    var bestDist = 1 << 30;
    for (final i in block.sentences) {
      final s = ctx.doc.sentences[i];
      if (offset >= s.start && offset < s.end) return i;
      final d = offset < s.start ? s.start - offset : offset - s.end + 1;
      if (d < bestDist) {
        bestDist = d;
        best = i;
      }
    }
    return best;
  }

  void _withSentence(GlobalKey key, Offset global, void Function(int) f) {
    final off = _offsetAt(key, global);
    f(off == null ? block.sentences.first : _sentenceAt(off));
  }

  void _tap(GlobalKey key, Offset global) {
    final off = _offsetAt(key, global);
    if (off != null) {
      var pos = 0;
      for (final r in block.runs) {
        if (off >= pos && off < pos + r.text.length) {
          if (r.href != null) {
            ctx.onLink(r.href!);
            return;
          }
          break;
        }
        pos += r.text.length;
      }
    }
    final onTap = ctx.onTap;
    if (onTap != null) onTap(off == null ? block.sentences.first : _sentenceAt(off));
  }

  List<InlineSpan> _spans(BuildContext context, int act) {
    final c = AppColors.of(context);
    final activeBg = ReaderColors.active(context);
    // Sentence ranges in text order.
    final ranges = [for (final i in block.sentences) (ctx.doc.sentences[i].start, ctx.doc.sentences[i].end, i)];
    int? sentenceFor(int pos) {
      for (final (s, e, i) in ranges) {
        if (pos >= s && pos < e) return i;
      }
      return null;
    }

    // Cut points: run edges and sentence edges.
    final cuts = <int>{0, block.text.length};
    var p = 0;
    for (final r in block.runs) {
      cuts.add(p);
      p += r.text.length;
      cuts.add(p);
    }
    for (final (s, e, _) in ranges) {
      cuts.add(s);
      cuts.add(e);
    }
    final sorted = cuts.toList()..sort();

    final spans = <InlineSpan>[];
    var runIndex = 0;
    var runStart = 0;
    for (var k = 0; k + 1 < sorted.length; k++) {
      final a = sorted[k], b = sorted[k + 1];
      if (b <= a) continue;
      while (runIndex < block.runs.length && runStart + block.runs[runIndex].text.length <= a) {
        runStart += block.runs[runIndex].text.length;
        runIndex++;
      }
      if (runIndex >= block.runs.length) break;
      final run = block.runs[runIndex];
      final text = block.text.substring(a, b);
      final si = sentenceFor(a);
      Color? bg;
      TextDecoration? deco;
      Color? decoColor;
      if (si != null) {
        final mark = ctx.marks[si];
        if (si == act) {
          bg = activeBg;
        } else if (mark != null) {
          bg = ReaderColors.highlight(context, mark.color);
        }
        if (mark != null && mark.hasNote) {
          deco = TextDecoration.underline;
          decoColor = c.muted;
        }
      }
      var st = TextStyle(
        fontWeight: run.bold ? FontWeight.w700 : null,
        fontStyle: run.italic ? FontStyle.italic : null,
        fontFamily: run.code ? monoFont : null,
        fontSize: run.code ? (style.fontSize ?? 17) * 0.86 : null,
        backgroundColor: bg ?? (run.code ? c.codeBg : null),
      );
      if (run.href != null) {
        st = st.copyWith(color: ReaderColors.link(context), decoration: TextDecoration.underline);
      } else if (run.strike) {
        st = st.copyWith(decoration: TextDecoration.lineThrough);
      } else if (deco != null) {
        st = st.copyWith(decoration: deco, decorationColor: decoColor, decorationStyle: TextDecorationStyle.dotted, decorationThickness: 2);
      }
      spans.add(TextSpan(text: text, style: st));
    }
    return spans;
  }
}

/// A notes table with one spoken sentence per row.
class DocTableView extends StatelessWidget {
  final TableBlock block;
  final DocViewContext ctx;
  const DocTableView({super.key, required this.block, required this.ctx});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final rowSentence = <int, int>{for (final i in block.sentences) ctx.doc.sentences[i].start: i};
    final cols = block.rows.fold<int>(0, (m, r) => r.length > m ? r.length : m);
    final fs = ctx.fontSize * 0.92;
    return ActiveRange(
      key: ctx.keyFor(block.id),
      active: ctx.active,
      first: block.sentences.isEmpty ? -1 : block.sentences.first,
      last: block.sentences.isEmpty ? -1 : block.sentences.last,
      builder: (context, act) {
        return _HScroll(
          child: Table(
            defaultColumnWidth: const IntrinsicColumnWidth(),
            border: TableBorder.all(color: scheme.outline, width: 1, borderRadius: BorderRadius.circular(10)),
            children: [
              for (var r = 0; r < block.rows.length; r++)
                TableRow(
                  decoration: BoxDecoration(
                    color: () {
                      final si = rowSentence[r];
                      if (si != null && si == act) return ReaderColors.active(context);
                      final m = si == null ? null : ctx.marks[si];
                      if (m != null) return ReaderColors.highlight(context, m.color);
                      return r == 0 ? scheme.surfaceContainer : scheme.surfaceContainerLow;
                    }(),
                  ),
                  children: [
                    for (var col = 0; col < cols; col++)
                      GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: ctx.onTap == null || rowSentence[r] == null ? null : () => ctx.onTap!(rowSentence[r]!),
                        onLongPressStart: rowSentence[r] == null ? null : (d) => ctx.onLongPress(rowSentence[r]!, d.globalPosition),
                        onSecondaryTapUp: rowSentence[r] == null ? null : (d) => ctx.onLongPress(rowSentence[r]!, d.globalPosition),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                          child: Text(
                            col < block.rows[r].length ? block.rows[r][col] : '',
                            style: TextStyle(
                              fontSize: fs,
                              height: 1.5,
                              color: scheme.onSurface,
                              fontWeight: r == 0 ? FontWeight.w600 : null,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
            ],
          ),
        );
      },
    );
  }
}

/// A code example: monospace, horizontally scrollable, soft background.
class DocCodeView extends StatelessWidget {
  final CodeBlock block;
  final DocViewContext ctx;
  const DocCodeView({super.key, required this.block, required this.ctx});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final c = AppColors.of(context);
    return ActiveRange(
      key: ctx.keyFor(block.id),
      active: ctx.active,
      first: block.sentence,
      last: block.sentence,
      builder: (context, act) {
        final mark = ctx.marks[block.sentence];
        final on = act == block.sentence;
        return GestureDetector(
          onTap: ctx.onTap == null ? null : () => ctx.onTap!(block.sentence),
          onLongPressStart: (d) => ctx.onLongPress(block.sentence, d.globalPosition),
          onSecondaryTapUp: (d) => ctx.onLongPress(block.sentence, d.globalPosition),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 250),
            width: double.infinity,
            decoration: BoxDecoration(
              color: mark != null && !on ? ReaderColors.highlight(context, mark.color) : c.codeBg,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: on ? scheme.primary : scheme.outline.withValues(alpha: 0.6),
                width: on ? 2 : 1,
              ),
            ),
            child: _HScroll(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
              child: Text(
                block.code,
                softWrap: false,
                style: TextStyle(fontFamily: monoFont, fontSize: ctx.fontSize * 0.82, height: 1.5, color: scheme.onSurface),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _HScroll extends StatefulWidget {
  final Widget child;
  final EdgeInsets padding;
  const _HScroll({required this.child, this.padding = EdgeInsets.zero});

  @override
  State<_HScroll> createState() => _HScrollState();
}

class _HScrollState extends State<_HScroll> {
  final _ctrl = ScrollController();

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scrollbar(
        controller: _ctrl,
        child: SingleChildScrollView(
          controller: _ctrl,
          scrollDirection: Axis.horizontal,
          padding: widget.padding,
          child: widget.child,
        ),
      );
}

/// Renders the body blocks of one section (everything after its heading).
class SectionBody extends StatelessWidget {
  final DocSection section;
  final DocViewContext ctx;
  /// Transcript mode: only flowing text, no code or tables as such.
  final bool transcript;
  const SectionBody({super.key, required this.section, required this.ctx, this.transcript = false});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final c = AppColors.of(context);
    final fs = ctx.fontSize;
    final p = TextStyle(fontSize: fs, height: transcript ? 1.55 : 1.6, color: scheme.onSurface);
    final children = <Widget>[];
    for (final id in section.blocks.skip(1)) {
      final b = ctx.doc.blocks[id];
      final gap = children.isEmpty ? 0.0 : (b is TextBlock && b.kind == TextKind.listItem ? fs * 0.3 : fs * 0.75);
      if (gap > 0) children.add(SizedBox(height: gap));
      switch (b) {
        case TextBlock():
          switch (b.kind) {
            case TextKind.listItem:
              children.add(Padding(
                padding: EdgeInsets.only(left: 4 + b.depth * fs * 1.3),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: fs * 1.5,
                      child: Text(b.marker, style: p.copyWith(color: c.muted)),
                    ),
                    Expanded(child: SentenceText(block: b, ctx: ctx, style: p)),
                  ],
                ),
              ));
            case TextKind.subheading:
              children.add(SentenceText(block: b, ctx: ctx, style: p.copyWith(fontSize: fs * 1.1, fontWeight: FontWeight.w600)));
            case TextKind.quote:
              children.add(Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(color: scheme.surfaceContainer, borderRadius: BorderRadius.circular(12)),
                child: SentenceText(block: b, ctx: ctx, style: p.copyWith(color: c.muted)),
              ));
            case TextKind.heading || TextKind.paragraph:
              children.add(SentenceText(block: b, ctx: ctx, style: p));
          }
        case CodeBlock():
          if (transcript) {
            children.add(_TranscriptNote(
              keyed: ctx.keyFor(b.id),
              sentence: b.sentence,
              ctx: ctx,
              text: 'Code example · turn the phone upright to see it.',
            ));
          } else {
            children.add(DocCodeView(block: b, ctx: ctx));
          }
        case TableBlock():
          if (transcript) {
            children.add(Column(
              key: ctx.keyFor(b.id),
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final si in b.sentences)
                  _TranscriptNote(sentence: si, ctx: ctx, text: ctx.doc.sentences[si].display, plain: true),
              ],
            ));
          } else {
            children.add(DocTableView(block: b, ctx: ctx));
          }
      }
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children);
  }
}

/// A single line in transcript mode that stands in for a code block or a
/// table row, highlighted when it is read.
class _TranscriptNote extends StatelessWidget {
  final Key? keyed;
  final int sentence;
  final DocViewContext ctx;
  final String text;
  final bool plain;
  const _TranscriptNote({this.keyed, required this.sentence, required this.ctx, required this.text, this.plain = false});

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final scheme = Theme.of(context).colorScheme;
    return ActiveRange(
      key: keyed,
      active: ctx.active,
      first: sentence,
      last: sentence,
      builder: (context, act) {
        final mark = ctx.marks[sentence];
        final bg = act == sentence
            ? ReaderColors.active(context)
            : (mark != null ? ReaderColors.highlight(context, mark.color) : Colors.transparent);
        return GestureDetector(
          onTap: ctx.onTap == null ? null : () => ctx.onTap!(sentence),
          onLongPressStart: (d) => ctx.onLongPress(sentence, d.globalPosition),
          child: Container(
            margin: const EdgeInsets.only(bottom: 4),
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(8)),
            child: Text(
              text,
              style: TextStyle(
                fontSize: plain ? ctx.fontSize * 0.92 : ctx.fontSize * 0.8,
                height: 1.5,
                fontStyle: plain ? null : FontStyle.italic,
                color: plain ? scheme.onSurface : c.muted,
              ),
            ),
          ),
        );
      },
    );
  }
}
