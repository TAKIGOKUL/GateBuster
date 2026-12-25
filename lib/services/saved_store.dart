import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// A highlighted sentence or paragraph in a topic's notes.
class Highlight {
  final String id;
  final String topicId;
  final int section;
  /// Sentence position within the section, and how many sentences it covers.
  final int ordinal;
  final int count;
  int color; // 0..2
  String note;
  /// The highlighted text when it was saved (used to find it again).
  final String text;
  /// Text of the first sentence, used to find the place again.
  final String anchor;
  final DateTime at;

  Highlight({
    required this.id,
    required this.topicId,
    required this.section,
    required this.ordinal,
    required this.count,
    required this.color,
    required this.text,
    required this.anchor,
    required this.at,
    this.note = '',
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        't': topicId,
        's': section,
        'o': ordinal,
        'n': count,
        'c': color,
        'x': text,
        'a': anchor,
        'note': note,
        'at': at.toIso8601String(),
      };

  static Highlight? fromJson(Map<String, dynamic> j) {
    try {
      return Highlight(
        id: j['id'].toString(),
        topicId: j['t'].toString(),
        section: (j['s'] as num).toInt(),
        ordinal: (j['o'] as num).toInt(),
        count: ((j['n'] as num?)?.toInt() ?? 1).clamp(1, 1000),
        color: ((j['c'] as num?)?.toInt() ?? 0).clamp(0, 2),
        text: (j['x'] ?? '').toString(),
        anchor: (j['a'] ?? '').toString(),
        note: (j['note'] ?? '').toString(),
        at: DateTime.tryParse((j['at'] ?? '').toString()) ?? DateTime.now(),
      );
    } catch (_) {
      return null;
    }
  }
}

/// A bookmarked section of a topic.
class Bookmark {
  final String topicId;
  final int section;
  final String heading;
  final DateTime at;
  const Bookmark({required this.topicId, required this.section, required this.heading, required this.at});

  Map<String, dynamic> toJson() => {'t': topicId, 's': section, 'h': heading, 'at': at.toIso8601String()};

  static Bookmark? fromJson(Map<String, dynamic> j) {
    try {
      return Bookmark(
        topicId: j['t'].toString(),
        section: (j['s'] as num).toInt(),
        heading: (j['h'] ?? '').toString(),
        at: DateTime.tryParse((j['at'] ?? '').toString()) ?? DateTime.now(),
      );
    } catch (_) {
      return null;
    }
  }
}

/// Highlights and bookmarks, stored on this device.
class SavedStore extends ChangeNotifier {
  SavedStore._() {
    _load();
  }

  static final SavedStore instance = SavedStore._();

  static const _key = 'gate.saved.v1';

  final List<Highlight> highlights = [];
  final List<Bookmark> bookmarks = [];
  bool loaded = false;
  SharedPreferences? _prefs;
  int _seq = 0;

  Future<void> _load() async {
    try {
      _prefs = await SharedPreferences.getInstance();
      final raw = _prefs!.getString(_key);
      if (raw != null) {
        final j = jsonDecode(raw) as Map<String, dynamic>;
        highlights.addAll(((j['h'] as List?) ?? const [])
            .whereType<Map>()
            .map((e) => Highlight.fromJson(e.cast<String, dynamic>()))
            .whereType<Highlight>());
        bookmarks.addAll(((j['b'] as List?) ?? const [])
            .whereType<Map>()
            .map((e) => Bookmark.fromJson(e.cast<String, dynamic>()))
            .whereType<Bookmark>());
      }
    } catch (_) {}
    loaded = true;
    notifyListeners();
  }

  Future<void> _save() async {
    try {
      final p = _prefs ??= await SharedPreferences.getInstance();
      await p.setString(
        _key,
        jsonEncode({
          'h': highlights.map((h) => h.toJson()).toList(),
          'b': bookmarks.map((b) => b.toJson()).toList(),
        }),
      );
    } catch (_) {}
  }

  void _changed() {
    notifyListeners();
    _save();
  }

  bool get isEmpty => highlights.isEmpty && bookmarks.isEmpty;

  List<Highlight> highlightsFor(String topicId) => highlights.where((h) => h.topicId == topicId).toList();

  // ----------------------------------------------------------- highlights
  Highlight addHighlight({
    required String topicId,
    required int section,
    required int ordinal,
    required int count,
    required int color,
    required String text,
    required String anchor,
    String note = '',
  }) {
    // A new highlight replaces any it overlaps in the same section.
    highlights.removeWhere((h) =>
        h.topicId == topicId && h.section == section && h.ordinal < ordinal + count && ordinal < h.ordinal + h.count);
    final h = Highlight(
      id: '${DateTime.now().microsecondsSinceEpoch}-${_seq++}',
      topicId: topicId,
      section: section,
      ordinal: ordinal,
      count: count,
      color: color.clamp(0, 2),
      text: text,
      anchor: anchor,
      at: DateTime.now(),
      note: note.trim(),
    );
    highlights.add(h);
    _changed();
    return h;
  }

  void updateHighlight(String id, {int? color, String? note}) {
    for (final h in highlights) {
      if (h.id == id) {
        if (color != null) h.color = color.clamp(0, 2);
        if (note != null) h.note = note.trim();
        _changed();
        return;
      }
    }
  }

  void removeHighlight(String id) {
    final before = highlights.length;
    highlights.removeWhere((h) => h.id == id);
    if (highlights.length != before) _changed();
  }

  // ------------------------------------------------------------ bookmarks
  bool isBookmarked(String topicId, int section) => bookmarks.any((b) => b.topicId == topicId && b.section == section);

  /// Adds or removes a bookmark; returns true when it is now bookmarked.
  bool toggleBookmark(String topicId, int section, String heading) {
    if (isBookmarked(topicId, section)) {
      bookmarks.removeWhere((b) => b.topicId == topicId && b.section == section);
      _changed();
      return false;
    }
    bookmarks.add(Bookmark(topicId: topicId, section: section, heading: heading, at: DateTime.now()));
    _changed();
    return true;
  }

  void removeBookmark(Bookmark b) {
    bookmarks.removeWhere((x) => x.topicId == b.topicId && x.section == b.section);
    _changed();
  }

  /// Clears everything (used by "reset progress" if wired up).
  Future<void> clear() async {
    highlights.clear();
    bookmarks.clear();
    _changed();
  }
}
