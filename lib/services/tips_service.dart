import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;
import 'package:shared_preferences/shared_preferences.dart';

/// One study tip from a GATE topper, loaded from assets/content/tips.json.
class Tip {
  final String text;
  final String? who;
  final String? rank;
  final String? paper;
  final int? year;
  final String? source;

  const Tip({required this.text, this.who, this.rank, this.paper, this.year, this.source});

  factory Tip.fromJson(Map<String, dynamic> j) => Tip(
        text: (j['text'] ?? '').toString().trim(),
        who: _str(j['who']),
        rank: _str(j['rank']),
        paper: _str(j['paper']),
        year: j['year'] is num ? (j['year'] as num).toInt() : int.tryParse('${j['year'] ?? ''}'),
        source: _str(j['source']),
      );

  static String? _str(Object? v) {
    final s = v?.toString().trim();
    return s == null || s.isEmpty ? null : s;
  }

  /// "Name, AIR 18, GATE CS 2026" (parts that are known).
  String get credit {
    final parts = <String>[
      ?who,
      ?rank,
      if (paper != null || year != null) ['GATE', ?paper, if (year != null) '$year'].join(' '),
    ];
    return parts.join(', ');
  }

  /// Plain one-line text for a notification: the tip and its credit.
  String get asLine => credit.isEmpty ? text : '$text ($credit)';

  bool get hasSource => source != null && (source!.startsWith('https://') || source!.startsWith('http://'));
}

/// Topper tips. Load once with [ensureLoaded]; [current] is the tip shown on
/// Home for this app start (it rotates on every start), and [next] hands out
/// the following tip, e.g. for a reminder notification.
///
/// A missing or empty tips.json simply means no tips: every getter returns
/// null and nothing is shown.
class TipsService {
  TipsService._();

  static const asset = 'assets/content/tips.json';
  static const _kIndex = 'gate.tips.index.v1';

  static List<Tip> _tips = const [];
  static int _index = -1;
  static Tip? _current;
  static Future<void>? _loading;
  static SharedPreferences? _prefs;

  /// Loads the tips and advances the rotation once for this app start.
  /// Safe to call many times; only the first call does the work.
  static Future<void> ensureLoaded() => _loading ??= _load();

  static Future<void> _load() async {
    try {
      final raw = jsonDecode(await rootBundle.loadString(asset));
      final list = raw is Map ? raw['tips'] : raw;
      if (list is List) {
        _tips = list
            .whereType<Map>()
            .map((e) => Tip.fromJson(e.cast<String, dynamic>()))
            .where((t) => t.text.isNotEmpty)
            .toList();
      }
    } catch (_) {
      _tips = const [];
    }
    try {
      _prefs = await SharedPreferences.getInstance();
      _index = _prefs!.getInt(_kIndex) ?? -1;
    } catch (_) {}
    if (_tips.isNotEmpty) _current = _advance();
  }

  /// For tests: use these tips instead of the asset.
  static void debugSetTips(List<Tip> tips, {int startIndex = -1}) {
    _tips = List.of(tips);
    _index = startIndex;
    _current = null;
    _loading = Future.value();
  }

  static Tip _advance() {
    _index = (_index + 1) % _tips.length;
    _prefs?.setInt(_kIndex, _index);
    return _tips[_index];
  }

  static bool get isLoaded => _loading != null;
  static List<Tip> get all => List.unmodifiable(_tips);
  static bool get hasTips => _tips.isNotEmpty;

  /// The tip for this app start (null when there are no tips or not loaded).
  static Tip? get current => _current;

  /// The next tip in the rotation (null when there are no tips). Call
  /// [ensureLoaded] first; before loading finishes this returns null.
  static Tip? next() {
    if (_tips.isEmpty) return null;
    final t = _advance();
    _current ??= t;
    return t;
  }

  /// Awaits loading, then returns [next].
  static Future<Tip?> nextAsync() async {
    await ensureLoaded();
    return next();
  }
}
