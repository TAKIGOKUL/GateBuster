/// A topic's notes broken into blocks and sentences, so the reader can speak
/// one sentence at a time, highlight it in place, and save highlights.
library;

import 'package:markdown/markdown.dart' as md;

import '../models/content.dart';
import '../utils/sentences.dart';
import '../utils/text_utils.dart';

/// A piece of inline text with its markdown styling.
class InlineRun {
  final String text;
  final bool bold;
  final bool italic;
  final bool code;
  final bool strike;
  final String? href;
  const InlineRun(this.text, {this.bold = false, this.italic = false, this.code = false, this.strike = false, this.href});

  InlineRun withText(String t) => InlineRun(t, bold: bold, italic: italic, code: code, strike: strike, href: href);
}

enum TextKind { heading, paragraph, listItem, subheading, quote }

sealed class DocBlock {
  /// Index in [ReadingDoc.blocks].
  final int id;
  final int section;
  DocBlock(this.id, this.section);

  /// Global indices of this block's sentences (contiguous).
  List<int> get sentences;
}

/// Flowing text: the section heading, a paragraph or a list item.
class TextBlock extends DocBlock {
  final TextKind kind;
  final int depth;
  final String marker; // "•", "1." … for list items
  final List<InlineRun> runs;
  final String text;
  @override
  final List<int> sentences = [];
  TextBlock(super.id, super.section, {required this.kind, required this.runs, this.depth = 0, this.marker = ''})
      : text = runs.map((r) => r.text).join();
}

class CodeBlock extends DocBlock {
  final String code;
  final String language;
  late final int sentence;
  CodeBlock(super.id, super.section, {required this.code, this.language = ''});
  @override
  List<int> get sentences => [sentence];
}

class TableBlock extends DocBlock {
  /// Rows of plain cell text; the first row is the header.
  final List<List<String>> rows;
  /// One sentence per row.
  @override
  final List<int> sentences = [];
  TableBlock(super.id, super.section, {required this.rows});
}

/// One spoken unit: a sentence of a text block, a table row or a code block.
class DocSentence {
  final int index;
  final int section;
  final int block;
  /// Position of this sentence within its section (stable for saving).
  final int ordinal;
  /// Character range in the block's text (text blocks), or the row (tables).
  final int start;
  final int end;
  final String display;
  final List<String> chunks;
  final int chars;
  const DocSentence({
    required this.index,
    required this.section,
    required this.block,
    required this.ordinal,
    required this.start,
    required this.end,
    required this.display,
    required this.chunks,
    required this.chars,
  });
}

class DocSection {
  final int index;
  final String heading;
  final List<int> blocks = [];
  int firstSentence = 0;
  int sentenceCount = 0;
  DocSection(this.index, this.heading);

  /// The heading block (always the first block of the section).
  int get headingBlock => blocks.first;
}

class ReadingDoc {
  final String topicId;
  final List<DocSection> sections = [];
  final List<DocBlock> blocks = [];
  final List<DocSentence> sentences = [];

  ReadingDoc._(this.topicId);

  /// Global index of sentence [ordinal] of [section], or null.
  int? sentenceAt(int section, int ordinal) {
    if (section < 0 || section >= sections.length) return null;
    final s = sections[section];
    if (ordinal < 0 || ordinal >= s.sentenceCount) return null;
    return s.firstSentence + ordinal;
  }

  /// Finds a saved sentence again: first at its saved place, then by its
  /// text in the same section, then anywhere in the topic.
  int? locate(int section, int ordinal, String text) {
    final norm = _norm(text);
    final at = sentenceAt(section, ordinal);
    if (at != null && (norm.isEmpty || _norm(sentences[at].display) == norm)) return at;
    if (norm.isEmpty) return at;
    if (section >= 0 && section < sections.length) {
      final s = sections[section];
      for (var i = s.firstSentence; i < s.firstSentence + s.sentenceCount; i++) {
        if (_norm(sentences[i].display) == norm) return i;
      }
    }
    for (final s in sentences) {
      if (_norm(s.display) == norm) return s.index;
    }
    return null;
  }

  static String _norm(String s) => s.replaceAll(RegExp(r'\s+'), ' ').trim().toLowerCase();

  /// Builds the document for [topic].
  factory ReadingDoc.fromTopic(Topic topic) {
    final doc = ReadingDoc._(topic.id);
    for (var i = 0; i < topic.sections.length; i++) {
      final sec = topic.sections[i];
      final ds = DocSection(i, sec.heading);
      doc.sections.add(ds);
      ds.firstSentence = doc.sentences.length;
      doc._addBlock(ds, TextBlock(doc.blocks.length, i, kind: TextKind.heading, runs: [InlineRun(sec.heading.trim())]));
      List<md.Node> nodes;
      try {
        // "3. * / %" is a numbered item about operators, not a nested
        // bullet list: escape a bullet marker right after a number.
        final body = sec.body.replaceAllMapped(
          RegExp(r'^(\s*\d+[.)][ \t]+)([*+\-])(?=[ \t])', multiLine: true),
          (m) => '${m[1]}\\${m[2]}',
        );
        nodes = md.Document(extensionSet: md.ExtensionSet.gitHubFlavored, encodeHtml: false).parse(body);
      } catch (_) {
        nodes = [md.Element('p', [md.Text(sec.body)])];
      }
      for (final n in nodes) {
        doc._addNode(ds, n, depth: 0, quote: false);
      }
      ds.sentenceCount = doc.sentences.length - ds.firstSentence;
    }
    return doc;
  }

  // ------------------------------------------------------------ building
  void _addNode(DocSection ds, md.Node node, {required int depth, required bool quote}) {
    if (node is md.Text) {
      final runs = _runs([node]);
      if (runs.isNotEmpty) {
        _addBlock(ds, TextBlock(blocks.length, ds.index, kind: quote ? TextKind.quote : TextKind.paragraph, runs: runs));
      }
      return;
    }
    if (node is! md.Element) return;
    switch (node.tag) {
      case 'p':
        final runs = _runs(node.children ?? const []);
        if (runs.isNotEmpty) {
          _addBlock(ds, TextBlock(blocks.length, ds.index, kind: quote ? TextKind.quote : TextKind.paragraph, runs: runs));
        }
      case 'h1' || 'h2' || 'h3' || 'h4' || 'h5' || 'h6':
        final runs = _runs(node.children ?? const []);
        if (runs.isNotEmpty) _addBlock(ds, TextBlock(blocks.length, ds.index, kind: TextKind.subheading, runs: runs));
      case 'ul' || 'ol':
        final ordered = node.tag == 'ol';
        var n = int.tryParse(node.attributes['start'] ?? '') ?? 1;
        for (final li in node.children ?? const <md.Node>[]) {
          if (li is! md.Element || li.tag != 'li') continue;
          final marker = ordered ? '${n++}.' : (depth == 0 ? '•' : '◦');
          final inline = <md.Node>[];
          final nested = <md.Node>[];
          for (final c in li.children ?? const <md.Node>[]) {
            if (c is md.Element && (c.tag == 'ul' || c.tag == 'ol' || c.tag == 'pre' || c.tag == 'table' || c.tag == 'blockquote')) {
              nested.add(c);
            } else if (c is md.Element && c.tag == 'p') {
              if (inline.isNotEmpty) inline.add(md.Text(' '));
              inline.addAll(c.children ?? const []);
            } else {
              inline.add(c);
            }
          }
          final runs = _runs(inline);
          if (runs.isNotEmpty) {
            _addBlock(ds, TextBlock(blocks.length, ds.index, kind: TextKind.listItem, runs: runs, depth: depth, marker: marker));
          }
          for (final c in nested) {
            _addNode(ds, c, depth: depth + 1, quote: quote);
          }
        }
      case 'pre':
        var code = node.textContent;
        if (code.endsWith('\n')) code = code.substring(0, code.length - 1);
        var lang = '';
        final first = node.children?.isNotEmpty == true ? node.children!.first : null;
        if (first is md.Element) {
          final cls = first.attributes['class'] ?? '';
          if (cls.startsWith('language-')) lang = cls.substring(9);
        }
        _addBlock(ds, CodeBlock(blocks.length, ds.index, code: code, language: lang));
      case 'table':
        final rows = <List<String>>[];
        void collect(md.Element e) {
          for (final c in e.children ?? const <md.Node>[]) {
            if (c is! md.Element) continue;
            if (c.tag == 'tr') {
              rows.add([
                for (final cell in c.children ?? const <md.Node>[])
                  if (cell is md.Element) cell.textContent.replaceAll(RegExp(r'\s+'), ' ').trim(),
              ]);
            } else {
              collect(c);
            }
          }
        }
        collect(node);
        if (rows.isNotEmpty) _addBlock(ds, TableBlock(blocks.length, ds.index, rows: rows));
      case 'blockquote':
        for (final c in node.children ?? const <md.Node>[]) {
          _addNode(ds, c, depth: depth, quote: true);
        }
      case 'hr':
        break;
      default:
        final runs = _runs([node]);
        if (runs.isNotEmpty) {
          _addBlock(ds, TextBlock(blocks.length, ds.index, kind: quote ? TextKind.quote : TextKind.paragraph, runs: runs));
        }
    }
  }

  void _addBlock(DocSection ds, DocBlock b) {
    blocks.add(b);
    ds.blocks.add(b.id);
    switch (b) {
      case TextBlock():
        final ranges = b.kind == TextKind.heading ? [(0, b.text.length)] : splitSentences(b.text);
        for (final (s, e) in ranges) {
          final display = b.text.substring(s, e);
          b.sentences.add(_addSentence(ds, b.id, s, e, display, plainToSpeech(display)));
        }
      case CodeBlock():
        b.sentence = _addSentence(ds, b.id, 0, 0, 'Code example', 'Here is a code example.');
      case TableBlock():
        for (var r = 0; r < b.rows.length; r++) {
          final cells = b.rows[r].where((c) => c.isNotEmpty).toList();
          if (cells.isEmpty) continue;
          final display = cells.join(', ');
          b.sentences.add(_addSentence(ds, b.id, r, r + 1, display, plainToSpeech(display)));
        }
    }
  }

  int _addSentence(DocSection ds, int block, int start, int end, String display, String speech) {
    final index = sentences.length;
    sentences.add(DocSentence(
      index: index,
      section: ds.index,
      block: block,
      ordinal: index - ds.firstSentence,
      start: start,
      end: end,
      display: display,
      chunks: chunkForSpeech(speech, max: 240),
      chars: speech.length,
    ));
    return index;
  }

  /// Flattens inline markdown into styled runs with tidy white space.
  static List<InlineRun> _runs(List<md.Node> nodes) {
    final out = <InlineRun>[];
    void walk(md.Node n, InlineRun style) {
      if (n is md.Text) {
        out.add(style.withText(n.text));
      } else if (n is md.Element) {
        switch (n.tag) {
          case 'strong' || 'b':
            for (final c in n.children ?? const <md.Node>[]) {
              walk(c, InlineRun('', bold: true, italic: style.italic, code: style.code, strike: style.strike, href: style.href));
            }
          case 'em' || 'i':
            for (final c in n.children ?? const <md.Node>[]) {
              walk(c, InlineRun('', bold: style.bold, italic: true, code: style.code, strike: style.strike, href: style.href));
            }
          case 'del':
            for (final c in n.children ?? const <md.Node>[]) {
              walk(c, InlineRun('', bold: style.bold, italic: style.italic, code: style.code, strike: true, href: style.href));
            }
          case 'code':
            out.add(InlineRun(n.textContent, bold: style.bold, italic: style.italic, code: true, href: style.href));
          case 'a':
            final href = n.attributes['href'];
            for (final c in n.children ?? const <md.Node>[]) {
              walk(c, InlineRun('', bold: style.bold, italic: style.italic, code: style.code, strike: style.strike, href: href));
            }
          case 'br':
            out.add(style.withText(' '));
          case 'img':
            final alt = n.attributes['alt'];
            if (alt != null && alt.isNotEmpty) out.add(style.withText(alt));
          default:
            for (final c in n.children ?? const <md.Node>[]) {
              walk(c, style);
            }
        }
      }
    }

    for (final n in nodes) {
      walk(n, const InlineRun(''));
    }
    // Collapse white space (soft line breaks become spaces), including
    // across run boundaries, and trim the ends.
    final tidy = <InlineRun>[];
    var lastSpace = true;
    for (final r in out) {
      final b = StringBuffer();
      for (final ch in r.text.split('')) {
        final space = ch == ' ' || ch == '\n' || ch == '\t' || ch == '\r';
        if (space) {
          if (!lastSpace) b.write(' ');
          lastSpace = true;
        } else {
          b.write(ch);
          lastSpace = false;
        }
      }
      if (b.isNotEmpty) tidy.add(r.withText(b.toString()));
    }
    while (tidy.isNotEmpty && tidy.last.text.endsWith(' ')) {
      final r = tidy.removeLast();
      final t = r.text.substring(0, r.text.length - 1);
      if (t.isNotEmpty) tidy.add(r.withText(t));
    }
    return tidy;
  }
}
