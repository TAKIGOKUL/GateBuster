import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:markdown/markdown.dart' as md;

import '../services/links.dart';
import '../theme.dart';
import '../ui.dart';

/// Markdown renderer tuned for comfortable reading.
class Md extends StatelessWidget {
  final String data;
  final double fontSize;
  final bool selectable;
  const Md(this.data, {super.key, this.fontSize = 17, this.selectable = false});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = AppColors.of(context);
    final scheme = theme.colorScheme;
    final p = TextStyle(fontSize: fontSize, height: 1.6, color: scheme.onSurface);
    final code = TextStyle(
      fontFamily: monoFont,
      fontSize: fontSize * 0.82,
      height: 1.5,
      color: scheme.onSurface,
      backgroundColor: c.codeBg,
    );
    final sheet = MarkdownStyleSheet.fromTheme(theme).copyWith(
      p: p,
      a: p.copyWith(color: theme.brightness == Brightness.dark ? scheme.primary : const Color(0xFFB8643F), decoration: TextDecoration.underline),
      strong: const TextStyle(fontWeight: FontWeight.w700),
      em: const TextStyle(fontStyle: FontStyle.italic),
      listBullet: p,
      listIndent: 22,
      blockSpacing: fontSize * 0.75,
      code: code,
      codeblockPadding: const EdgeInsets.all(14),
      codeblockDecoration: BoxDecoration(
        color: c.codeBg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: scheme.outline.withValues(alpha: 0.6)),
      ),
      tableHead: p.copyWith(fontWeight: FontWeight.w600, fontSize: fontSize * 0.92),
      tableBody: p.copyWith(fontSize: fontSize * 0.92),
      tableBorder: TableBorder.all(color: scheme.outline, width: 1, borderRadius: BorderRadius.circular(10)),
      tableColumnWidth: const IntrinsicColumnWidth(),
      tableCellsPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      tableCellsDecoration: BoxDecoration(color: scheme.surfaceContainerLow),
      blockquote: p.copyWith(color: c.muted),
      blockquoteDecoration: BoxDecoration(
        color: scheme.surfaceContainer,
        borderRadius: BorderRadius.circular(12),
      ),
      blockquotePadding: const EdgeInsets.all(12),
      h1: p.copyWith(fontSize: fontSize * 1.3, fontWeight: FontWeight.w600),
      h2: p.copyWith(fontSize: fontSize * 1.2, fontWeight: FontWeight.w600),
      h3: p.copyWith(fontSize: fontSize * 1.1, fontWeight: FontWeight.w600),
      horizontalRuleDecoration: BoxDecoration(border: Border(top: BorderSide(color: scheme.outline))),
    );
    return MarkdownBody(
      data: data,
      styleSheet: sheet,
      selectable: selectable,
      softLineBreak: true,
      builders: {'pre': _CodeBlockBuilder(code.copyWith(backgroundColor: Colors.transparent))},
      onTapLink: (text, href, title) {
        if (href != null) openExternal(context, href);
      },
    );
  }
}

/// Full-width, horizontally scrollable code block with a monospace font.
class _CodeBlockBuilder extends MarkdownElementBuilder {
  final TextStyle style;
  _CodeBlockBuilder(this.style);

  @override
  bool isBlockElement() => true;

  @override
  Widget? visitElementAfterWithContext(
    BuildContext context,
    md.Element element,
    TextStyle? preferredStyle,
    TextStyle? parentStyle,
  ) {
    var text = element.textContent;
    if (text.endsWith('\n')) text = text.substring(0, text.length - 1);
    return SizedBox(width: double.infinity, child: _CodeScroller(text: text, style: style));
  }
}

class _CodeScroller extends StatefulWidget {
  final String text;
  final TextStyle style;
  const _CodeScroller({required this.text, required this.style});

  @override
  State<_CodeScroller> createState() => _CodeScrollerState();
}

class _CodeScrollerState extends State<_CodeScroller> {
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
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
          child: Text(widget.text, style: widget.style, softWrap: false),
        ),
      );
}
