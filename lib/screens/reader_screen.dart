import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';

import '../models/content.dart';
import '../reader/doc_view.dart';
import '../reader/highlight_sheet.dart';
import '../reader/reading_doc.dart';
import '../reader/reflow_zoom.dart';
import '../services/links.dart';
import '../services/saved_store.dart';
import '../services/tts_service.dart';
import '../state/app_state.dart';
import '../theme.dart';
import '../ui.dart';
import '../utils/sentences.dart' show estimateSpeech;
import '../utils/text_utils.dart';
import '../widgets/common.dart';
import '../widgets/practice_widgets.dart';
import '../widgets/question_card.dart';
import '../widgets/timer_ring.dart';
import '../widgets/voice_picker.dart';
import '../widgets/zoom_controls.dart';
import 'practice_screen.dart';
import 'saved_screen.dart';
import 'study_screen.dart' show sectionShortName;

/// The topic reader: notes, sentence-by-sentence read-aloud, whole-page zoom,
/// highlights and bookmarks, inline practice and timed PYQs. On a phone held
/// sideways it turns into a clean transcript view for listening.
class ReaderScreen extends StatefulWidget {
  final String topicId;

  /// Optional place to open at: a section and a sentence within it, with
  /// the saved sentence text to find it again if the notes changed.
  final int? section;
  final int? ordinal;
  final String? anchor;

  const ReaderScreen({super.key, required this.topicId, this.section, this.ordinal, this.anchor});

  static Route<void> route(String topicId, {int? section, int? ordinal, String? anchor}) => MaterialPageRoute(
        settings: RouteSettings(name: 'reader', arguments: topicId),
        builder: (_) => ReaderScreen(topicId: topicId, section: section, ordinal: ordinal, anchor: anchor),
      );

  @override
  State<ReaderScreen> createState() => _ReaderScreenState();
}

class _ReaderScreenState extends State<ReaderScreen> with WidgetsBindingObserver {
  AppState? _app;
  Topic? _topic;
  ReadingDoc? _doc;
  List<SpeechItem> _items = const [];

  final _scroll = ScrollController();
  final _tScroll = ScrollController();
  final _viewportKey = GlobalKey();
  final _tViewportKey = GlobalKey();
  final _pyqKey = GlobalKey();
  final Map<String, GlobalKey> _pyqTileKeys = {};
  GlobalKey _pyqTileKey(String id) => _pyqTileKeys.putIfAbsent(id, () => GlobalKey());
  final Map<int, GlobalKey> _keys = {};
  final Map<int, GlobalKey> _tKeys = {};

  final _secs = ValueNotifier<int>(0);
  final _active = ValueNotifier<int>(-1);
  final _zoom = ValueNotifier<double>(1.0);
  Timer? _timer;
  Timer? _flashTimer;
  bool _foreground = true;
  int _unsaved = 0;
  bool _ttsOpen = false;
  bool _showSpeed = false;
  bool _ttsMine = false;
  bool _restored = false;
  bool _transcript = false;
  /// The full-screen read-aloud player, opened from the headphones button.
  bool _player = false;

  /// Show was tapped in the listening view: keep the notes up, even sideways,
  /// until the phone is upright again or reading goes on.
  bool _showingPyqs = false;
  DateTime _sentenceAt = DateTime.now();
  DateTime _userScrolledAt = DateTime.fromMillisecondsSinceEpoch(0);
  Map<int, HighlightMark> _marks = const {};

  // Pinch-to-zoom bookkeeping (Listener based so scrolling keeps working).
  final Map<int, Offset> _pointers = {};
  double? _pinchStartDist;
  double _pinchStartScale = 1;
  bool _pinching = false;

  AppState get app => _app!;
  TtsService get tts => app.tts;
  SavedStore get saved => SavedStore.instance;

  ScrollController get _ctrl => _transcript ? _tScroll : _scroll;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_app == null) {
      _init();
    } else {
      _checkMode();
    }
  }

  void _init() {
    _app = AppScope.read(context);
    _topic = app.content.topic(widget.topicId);
    final t = _topic;
    _transcript = _wantsTranscript();
    if (t == null) return;
    final doc = ReadingDoc.fromTopic(t);
    _doc = doc;
    _items = [for (final s in doc.sentences) SpeechItem(s.chunks, section: s.section, chars: s.chars)];
    _zoom.value = app.settings.textScale;
    _secs.value = app.secondsRead(t.id);
    _rebuildMarks();
    WidgetsBinding.instance.addObserver(this);
    _foreground = WidgetsBinding.instance.lifecycleState == null ||
        WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed ||
        WidgetsBinding.instance.lifecycleState == AppLifecycleState.inactive;
    _timer = Timer.periodic(const Duration(seconds: 1), _tick);
    tts.addListener(_onTts);
    app.addListener(_onApp);
    saved.addListener(_onSaved);
    _scroll.addListener(_onScroll);
    _onTts();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      app.openTopic(t.id);
      tts.warmUp(); // load the voice now so play starts quickly
      if (widget.section != null) {
        _restored = true;
        _openAtTarget();
      } else {
        _restoreScroll();
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _flashTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    final a = _app;
    if (a != null && _topic != null) {
      a.tts.removeListener(_onTts);
      a.removeListener(_onApp);
      saved.removeListener(_onSaved);
      if (a.tts.ownerId == _topic!.id) a.tts.stop();
      a.persistSoon();
    }
    _scroll.dispose();
    _tScroll.dispose();
    _secs.dispose();
    _active.dispose();
    _zoom.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed || state == AppLifecycleState.inactive;
    if (!_foreground) app.persistSoon();
  }

  // ------------------------------------------------------------- mode
  /// Phone held sideways: a clean transcript view for listening.
  bool _wantsTranscript() {
    final mq = MediaQuery.maybeOf(context);
    if (mq == null || _showingPyqs) return false;
    final mobile = defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS;
    return _player || (mobile && mq.orientation == Orientation.landscape && mq.size.shortestSide < 600);
  }

  void _checkMode() {
    if (MediaQuery.maybeOrientationOf(context) == Orientation.portrait) _showingPyqs = false;
    final want = _wantsTranscript();
    if (want == _transcript || _doc == null) return;
    // Remember where we are in the old layout before switching.
    final anchor = _active.value >= 0 ? _active.value : _firstVisibleSentence();
    _transcript = want;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && anchor >= 0) _reveal(anchor, force: true, animate: false, align: 0.2);
    });
  }

  // ------------------------------------------------------------- listeners
  void _tick(Timer _) {
    final t = _topic;
    if (!mounted || t == null || !_foreground) return;
    final wasOpen = app.gateOpen(t.id);
    app.addReadSeconds(t.id, 1);
    _secs.value = app.secondsRead(t.id);
    if (++_unsaved >= 10) {
      _unsaved = 0;
      app.persistSoon();
    }
    if (!wasOpen && app.gateOpen(t.id) && t.pyqs.isNotEmpty && !_transcript) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: const Text('Previous year questions are ready at the end of the notes.'),
        action: SnackBarAction(label: 'Show', onPressed: _scrollToPyqs),
        duration: const Duration(seconds: 6),
        persist: false, // it must not outlive this page
      ));
    }
  }

  void _onApp() {
    if (!mounted || _pinching) return;
    final s = app.settings.textScale;
    if ((s - _zoom.value).abs() > 0.001) _setZoom(s, save: false);
  }

  void _onSaved() {
    if (!mounted) return;
    setState(_rebuildMarks);
  }

  void _rebuildMarks() {
    final doc = _doc;
    if (doc == null) return;
    final m = <int, HighlightMark>{};
    for (final h in saved.highlightsFor(doc.topicId)) {
      final at = doc.locate(h.section, h.ordinal, h.anchor);
      if (at == null) continue;
      final sec = doc.sentences[at].section;
      for (var k = 0; k < h.count; k++) {
        final i = at + k;
        if (i >= doc.sentences.length || doc.sentences[i].section != sec) break;
        m[i] = HighlightMark(h.id, h.color, h.note.isNotEmpty);
      }
    }
    _marks = m;
  }

  void _restoreScroll() {
    if (_restored || !mounted) return;
    _restored = true;
    final off = app.scrollOffsets[_topic!.id];
    if (off != null && off > 0 && _scroll.hasClients) {
      _scroll.jumpTo(math.min(off, _scroll.position.maxScrollExtent));
    }
  }

  void _openAtTarget() {
    final doc = _doc;
    if (doc == null || doc.sections.isEmpty) return;
    final sec = widget.section!.clamp(0, doc.sections.length - 1);
    final idx = widget.anchor != null
        ? doc.locate(sec, widget.ordinal ?? 0, widget.anchor!)
        : doc.sentenceAt(sec, widget.ordinal ?? 0);
    final target = idx ?? doc.sections[sec].firstSentence;
    if (target >= doc.sentences.length) return;
    _reveal(target, force: true, animate: false, align: 0.2);
    // A short, soft flash so the eye finds the saved place.
    if (!_ttsMine) {
      _active.value = target;
      _flashTimer?.cancel();
      _flashTimer = Timer(const Duration(milliseconds: 2200), () {
        if (mounted && !_ttsMine && _active.value == target) _active.value = -1;
      });
    }
  }

  void _onScroll() {
    final t = _topic;
    if (t == null || !_scroll.hasClients) return;
    app.saveScroll(t.id, _scroll.offset);
    final pos = _scroll.position;
    if (!app.isRead(t.id) && pos.maxScrollExtent > 0 && pos.pixels >= pos.maxScrollExtent * 0.92 && app.secondsRead(t.id) >= 120) {
      app.setRead(t.id, true);
    }
  }

  void _onTts() {
    if (!mounted) return;
    final t = _topic;
    if (t == null) return;
    final mine = tts.ownerId == t.id && tts.isActive;
    if (_showingPyqs && mine && tts.state == SpeakState.playing) {
      setState(() {
        _showingPyqs = false;
        _checkMode();
      });
    }
    if (mine != _ttsMine) setState(() => _ttsMine = mine);
    final s = mine ? tts.sentence : -1;
    if (mine || _flashTimer == null || !_flashTimer!.isActive) {
      if (s != _active.value) {
        _flashTimer?.cancel();
        _active.value = s;
        _sentenceAt = DateTime.now();
        if (s >= 0) {
          // In the player the text keeps rolling upwards with the voice.
          if (_transcript && DateTime.now().difference(_userScrolledAt) > const Duration(seconds: 4)) {
            _reveal(s, force: true, align: 0.3);
          } else {
            _reveal(s);
          }
        }
      }
    }
  }

  bool _onScrollNote(UserScrollNotification n) {
    if (n.direction != ScrollDirection.idle) _userScrolledAt = DateTime.now();
    return false;
  }

  // ------------------------------------------------------------- geometry
  GlobalKey _keyFor(int blockId) => (_transcript ? _tKeys : _keys).putIfAbsent(blockId, () => GlobalKey());

  /// Scrolls so sentence [i] sits comfortably in view. Without [force] it
  /// only moves when the sentence is near an edge, and not while the reader
  /// is scrolling by hand.
  void _reveal(int i, {bool force = false, bool animate = true, double align = 0.28}) {
    final doc = _doc;
    if (doc == null || i < 0 || i >= doc.sentences.length) return;
    if (!force && DateTime.now().difference(_userScrolledAt) < const Duration(seconds: 4)) return;
    final s = doc.sentences[i];
    final key = (_transcript ? _tKeys : _keys)[s.block];
    final ro = key?.currentContext?.findRenderObject();
    if (ro is! RenderBox || !ro.attached || !ro.hasSize) return;
    var rect = Offset.zero & ro.size;
    if (ro is RenderParagraph && s.end > s.start) {
      final boxes = ro.getBoxesForSelection(TextSelection(baseOffset: s.start, extentOffset: s.end));
      if (boxes.isNotEmpty) {
        rect = boxes.map((b) => b.toRect()).reduce((a, b) => a.expandToInclude(b));
      }
    }
    final viewport = RenderAbstractViewport.maybeOf(ro);
    final ctrl = _ctrl;
    if (viewport == null || !ctrl.hasClients) return;
    final pos = ctrl.position;
    final top = viewport.getOffsetToReveal(ro, 0.0, rect: rect).offset;
    final bottom = viewport.getOffsetToReveal(ro, 1.0, rect: rect).offset;
    final vh = pos.viewportDimension;
    final h = bottom - top + vh; // rect height on screen
    final y = top - pos.pixels; // rect top from the viewport top
    if (!force && y >= vh * 0.1 && y + h <= vh * 0.82) return;
    final target = (h > vh * 0.7 ? top - vh * 0.06 : top - vh * align).clamp(pos.minScrollExtent, pos.maxScrollExtent);
    if ((target - pos.pixels).abs() < 2) return;
    if (animate) {
      pos.animateTo(target, duration: const Duration(milliseconds: 450), curve: Curves.easeInOutCubic);
    } else {
      pos.jumpTo(target);
    }
  }

  /// First sentence whose block is on screen (falls back to 0).
  int _firstVisibleSentence() {
    final doc = _doc;
    if (doc == null) return 0;
    final vk = _transcript ? _tViewportKey : _viewportKey;
    final vb = vk.currentContext?.findRenderObject();
    if (vb is! RenderBox || !vb.attached) return 0;
    final top = vb.localToGlobal(Offset.zero).dy + 8;
    final keys = _transcript ? _tKeys : _keys;
    for (final b in doc.blocks) {
      if (b.sentences.isEmpty) continue;
      final ro = keys[b.id]?.currentContext?.findRenderObject();
      if (ro is! RenderBox || !ro.attached || !ro.hasSize) continue;
      final r = MatrixUtils.transformRect(ro.getTransformTo(null), Offset.zero & ro.size);
      if (r.bottom <= top) continue;
      if (ro is RenderParagraph) {
        for (final si in b.sentences) {
          final s = doc.sentences[si];
          final boxes = ro.getBoxesForSelection(TextSelection(baseOffset: s.start, extentOffset: s.end));
          if (boxes.isEmpty) continue;
          final last = boxes.last.toRect();
          final gb = MatrixUtils.transformRect(ro.getTransformTo(null), last);
          if (gb.bottom > top) return si;
        }
      }
      return b.sentences.first;
    }
    return 0;
  }

  /// Goes to the first past question not tried yet. Reading stops first:
  /// the page follows the voice and would scroll straight back to it.
  Future<void> _scrollToPyqs() async {
    if (_ttsMine && tts.state == SpeakState.playing) await tts.pause();
    if (!mounted) return;
    if (_transcript) {
      // The listening view has no questions in it.
      setState(() {
        _player = false;
        _showingPyqs = true;
        _checkMode();
      });
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => _revealPyqs());
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  void _revealPyqs() {
    final t = _topic;
    if (!mounted || t == null) return;
    BuildContext? ctx;
    if (app.gateOpen(t.id)) {
      // The section header if all have been tried.
      for (final q in t.pyqs) {
        if (!app.isAttempted(q.id)) {
          ctx = _pyqTileKeys[q.id]?.currentContext;
          break;
        }
      }
    }
    ctx ??= _pyqKey.currentContext;
    if (ctx != null) {
      Scrollable.ensureVisible(ctx, alignment: 0.08, duration: const Duration(milliseconds: 600), curve: Curves.easeInOut);
    }
  }

  // ------------------------------------------------------------- read aloud
  bool get _listenMode => _ttsOpen || _ttsMine || _transcript;

  Future<void> _playFrom(int sentence) async {
    setState(() => _ttsOpen = true);
    _flashTimer?.cancel();
    if (tts.ownerId == _topic!.id && tts.isActive && tts.sentenceCount == _items.length) {
      await tts.jumpTo(sentence);
    } else {
      await tts.play(_topic!.id, _items, from: sentence);
    }
    _reveal(sentence, force: true);
  }

  void _openPlayer() {
    setState(() {
      _player = true;
      _checkMode();
    });
  }

  void _closePlayer() {
    if (!_player) {
      Navigator.of(context).maybePop();
      return;
    }
    setState(() {
      _player = false;
      _checkMode();
    });
  }

  /// Duration of sentence [i], measured if it was already read, else estimated.
  Duration _durOf(int i) {
    final t = _topic;
    if (t != null && tts.ownerId == t.id && tts.sentenceCount == _items.length) return tts.timeline.durationOf(i);
    return estimateSpeech(_items[i].chars, app.settings.speed);
  }

  Duration _span(int from, int to) {
    var d = Duration.zero;
    for (var i = from; i < to && i < _items.length; i++) {
      d += _durOf(i);
    }
    return d;
  }

  /// Skip ahead by about ten seconds of speech.
  void _forward() {
    final cur = tts.sentence;
    if (cur < 0) return;
    var acc = Duration.zero;
    var i = cur;
    while (i < _items.length - 1 && acc < const Duration(seconds: 10)) {
      acc += _durOf(i);
      i++;
    }
    if (i != cur) tts.jumpTo(i);
  }

  void _togglePlay() {
    final t = _topic!;
    if (tts.ownerId == t.id && tts.state == SpeakState.playing) {
      tts.pause();
    } else if (tts.ownerId == t.id && tts.state == SpeakState.paused) {
      tts.resume();
    } else {
      _playFrom(_firstVisibleSentence());
    }
  }

  // ------------------------------------------------------------- highlights
  Future<void> _onLongPress(int sentence, Offset _) async {
    final doc = _doc!;
    final s = doc.sentences[sentence];
    final block = doc.blocks[s.block];
    final mark = _marks[sentence];
    Highlight? existing;
    if (mark != null) {
      for (final h in saved.highlights) {
        if (h.id == mark.id) existing = h;
      }
    }
    final blockSentences = block.sentences;
    final paragraphText = blockSentences.map((i) => doc.sentences[i].display).join(' ');
    HapticFeedback.selectionClick();
    final r = await showHighlightSheet(
      context,
      sentenceText: existing?.text ?? s.display,
      paragraphText: paragraphText,
      canParagraph: blockSentences.length > 1,
      existingColor: existing?.color,
      existingNote: existing?.note ?? '',
      existingParagraph: (existing?.count ?? 1) > 1,
    );
    if (r == null || !mounted) return;
    switch (r.action) {
      case HighlightAction.readFromHere:
        _playFrom(sentence);
      case HighlightAction.remove:
        if (existing != null) saved.removeHighlight(existing.id);
      case HighlightAction.save:
        if (existing != null) {
          saved.updateHighlight(existing.id, color: r.color, note: r.note);
        } else {
          final first = r.paragraph ? blockSentences.first : sentence;
          final count = r.paragraph ? blockSentences.length : 1;
          final fs = doc.sentences[first];
          saved.addHighlight(
            topicId: doc.topicId,
            section: fs.section,
            ordinal: fs.ordinal,
            count: count,
            color: r.color,
            text: r.paragraph ? paragraphText : s.display,
            anchor: fs.display,
            note: r.note,
          );
        }
    }
  }

  void _toggleBookmark(int section) {
    final t = _topic!;
    final on = saved.toggleBookmark(t.id, section, t.sections[section].heading);
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(on ? 'Section bookmarked' : 'Bookmark removed'),
      action: on ? SnackBarAction(label: 'Saved', onPressed: _openSaved) : null,
      duration: const Duration(seconds: 3),
    ));
  }

  void _openSaved() => Navigator.of(context).push(SavedScreen.route());

  // ------------------------------------------------------------- zoom
  void _setZoom(double v, {double? focalY, bool save = true}) {
    final nv = (v.clamp(0.8, 2.0) * 100).roundToDouble() / 100;
    final old = _zoom.value;
    if (nv == old) {
      if (save) app.setTextScale(nv);
      return;
    }
    final ctrl = _ctrl;
    double? want;
    if (ctrl.hasClients) {
      final fy = focalY ?? 0;
      want = (ctrl.position.pixels + fy) * nv / old - fy;
    }
    _zoom.value = nv;
    if (save) app.setTextScale(nv);
    if (want != null) {
      final w = want;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !ctrl.hasClients) return;
        final p = ctrl.position;
        p.jumpTo(w.clamp(p.minScrollExtent, p.maxScrollExtent));
      });
    }
  }

  double _dist() {
    final p = _pointers.values.toList();
    return (p[0] - p[1]).distance;
  }

  void _pDown(PointerDownEvent e) {
    _pointers[e.pointer] = e.position;
    if (_pointers.length == 2) {
      _pinchStartDist = _dist();
      _pinchStartScale = _zoom.value;
      setState(() => _pinching = true);
    }
  }

  void _pMove(PointerMoveEvent e) {
    if (!_pointers.containsKey(e.pointer)) return;
    _pointers[e.pointer] = e.position;
    final start = _pinchStartDist;
    if (_pointers.length == 2 && start != null && start > 20) {
      final vk = _transcript ? _tViewportKey : _viewportKey;
      final vb = vk.currentContext?.findRenderObject();
      double? focal;
      if (vb is RenderBox && vb.attached) {
        final mid = (_pointers.values.first + _pointers.values.last) / 2;
        focal = vb.globalToLocal(mid).dy;
      }
      _setZoom(_pinchStartScale * _dist() / start, focalY: focal, save: false);
    }
  }

  void _pUp(PointerEvent e) {
    _pointers.remove(e.pointer);
    if (_pinchStartDist != null && _pointers.length < 2) {
      _pinchStartDist = null;
      app.setTextScale(_zoom.value);
      setState(() => _pinching = false);
    }
  }

  Map<ShortcutActivator, VoidCallback> get _shortcuts {
    void zin() => _setZoom(_zoom.value + 0.1);
    void zout() => _setZoom(_zoom.value - 0.1);
    void reset() => _setZoom(1.0);
    return {
      for (final meta in [false, true]) ...{
        SingleActivator(LogicalKeyboardKey.equal, control: !meta, meta: meta): zin,
        SingleActivator(LogicalKeyboardKey.equal, control: !meta, meta: meta, shift: true): zin,
        SingleActivator(LogicalKeyboardKey.add, control: !meta, meta: meta): zin,
        SingleActivator(LogicalKeyboardKey.numpadAdd, control: !meta, meta: meta): zin,
        SingleActivator(LogicalKeyboardKey.minus, control: !meta, meta: meta): zout,
        SingleActivator(LogicalKeyboardKey.numpadSubtract, control: !meta, meta: meta): zout,
        SingleActivator(LogicalKeyboardKey.digit0, control: !meta, meta: meta): reset,
        SingleActivator(LogicalKeyboardKey.numpad0, control: !meta, meta: meta): reset,
      },
    };
  }

  /// Wraps a scrolling page with pinch, keyboard zoom and the page zoom.
  Widget _zoomable({
    required ScrollController controller,
    required GlobalKey viewportKey,
    required EdgeInsets padding,
    required Widget child,
  }) {
    return CallbackShortcuts(
      bindings: _shortcuts,
      child: Focus(
        autofocus: true,
        child: Listener(
          onPointerDown: _pDown,
          onPointerMove: _pMove,
          onPointerUp: _pUp,
          onPointerCancel: _pUp,
          child: NotificationListener<UserScrollNotification>(
            onNotification: _onScrollNote,
            child: Scrollbar(
              controller: controller,
              child: SingleChildScrollView(
                key: viewportKey,
                controller: controller,
                physics: _pinching ? const NeverScrollableScrollPhysics() : null,
                child: ValueListenableBuilder<double>(
                  valueListenable: _zoom,
                  builder: (context, z, child) => ReflowZoom(scale: z, child: child),
                  child: Padding(padding: padding, child: child),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  DocViewContext _docCtx({double fontSize = 17}) => DocViewContext(
        doc: _doc!,
        active: _active,
        marks: _marks,
        onTap: _listenMode ? _playFrom : null,
        onLongPress: _onLongPress,
        onLink: (href) => openExternal(context, href),
        keyFor: _keyFor,
        fontSize: fontSize,
      );

  // ------------------------------------------------------------- build
  @override
  Widget build(BuildContext context) {
    AppScope.of(context); // rebuild on progress changes (PYQs, read state)
    final t = _topic;
    if (t == null || _doc == null) {
      return Scaffold(
        appBar: AppBar(),
        body: const EmptyState(icon: Icons.search_off_rounded, title: 'This topic is not available', message: 'The content may have changed.'),
      );
    }
    if (_transcript) return _transcriptView(context, t);

    final ttsActive = _ttsMine;
    return Scaffold(
      appBar: AppBar(
        title: Text(t.title, overflow: TextOverflow.ellipsis, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600)),
        actions: [
          _gateAction(context),
          IconButton(
            tooltip: 'Saved highlights and bookmarks',
            onPressed: _openSaved,
            icon: const Icon(Icons.bookmarks_outlined),
          ),
          IconButton(
            tooltip: 'Page zoom',
            onPressed: () => showZoomSheet(context, onChanged: (v) => _setZoom(v)),
            icon: const Icon(Icons.zoom_in_rounded),
          ),
          IconButton(
            tooltip: 'Read aloud',
            isSelected: ttsActive,
            onPressed: _openPlayer,
            icon: const Icon(Icons.headphones_outlined),
            selectedIcon: const Icon(Icons.headphones_rounded),
          ),
          const SizedBox(width: 4),
        ],
      ),
      bottomNavigationBar: ttsActive ? _ttsBar(context) : null,
      body: _zoomable(
        controller: _scroll,
        viewportKey: _viewportKey,
        padding: pagePadding(context).copyWith(top: 14, bottom: pageEndSpace(context)),
        child: CenteredColumn(child: _content(context, t)),
      ),
    );
  }

  Widget _content(BuildContext context, Topic t) {
    final theme = Theme.of(context);
    final c = AppColors.of(context);
    final subject = app.content.subject(t.subjectId);
    final children = <Widget>[];
    final dctx = _docCtx();

    // Header (indented to line up with the section text below).
    final header = <Widget>[];
    header.addAll([
      Text(
        (subject != null ? sectionShortName(subject.title) : 'GATE ${t.exam}').toUpperCase(),
        maxLines: 2,
        style: theme.textTheme.labelSmall?.copyWith(color: c.muted, letterSpacing: 1.3, fontWeight: FontWeight.w600),
      ),
      const SizedBox(height: 10),
      Text(t.title, style: serif(40, color: c.hero, height: 1.05)),
      if (t.summary.isNotEmpty) ...[
        const SizedBox(height: 12),
        Text(t.summary, style: TextStyle(fontSize: 17, height: 1.6, color: c.muted)),
      ],
      if (t.syllabusPoints.isNotEmpty) ...[
        const SizedBox(height: 14),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final p in t.syllabusPoints) Pill(p, icon: Icons.bookmark_border_rounded),
          ],
        ),
      ],
    ]);
    children.add(Padding(
      padding: const EdgeInsets.symmetric(horizontal: 13),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: header),
    ));
    children.add(const SizedBox(height: 20));

    // Sections with inline practice after roughly every 2 sections.
    var practiceUsed = 0;
    for (var i = 0; i < t.sections.length; i++) {
      children.add(const Padding(padding: EdgeInsets.fromLTRB(13, 0, 13, 14), child: Hairline()));
      children.add(_section(context, i, dctx));
      final isLast = i == t.sections.length - 1;
      if ((i + 1) % 2 == 0 && !isLast && practiceUsed < t.practice.length) {
        children.add(Padding(
          padding: const EdgeInsets.only(bottom: 20, top: 4),
          child: QuestionCard(
            key: ValueKey('inline-${t.practice[practiceUsed].id}'),
            question: t.practice[practiceUsed],
            title: 'Quick check',
          ),
        ));
        practiceUsed++;
      }
    }

    // Key points
    if (t.keyPoints.isNotEmpty) {
      children.add(Padding(
        padding: const EdgeInsets.only(top: 4, bottom: 12),
        child: Card(
          color: Color.alphaBlend(c.warm.withValues(alpha: 0.08), theme.colorScheme.surface),
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [
                  const Icon(Icons.lightbulb_outline_rounded, size: 20),
                  const SizedBox(width: 8),
                  Text('Remember', style: theme.textTheme.titleMedium),
                ]),
                const SizedBox(height: 10),
                for (final k in t.keyPoints)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Padding(padding: EdgeInsets.only(top: 3, right: 8), child: Icon(Icons.check_rounded, size: 18)),
                        Expanded(child: Text(k, style: const TextStyle(fontSize: 16, height: 1.5))),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
      ));
    }

    // References
    if (t.references.isNotEmpty) {
      children.addAll([
        const SectionLabel('Go deeper'),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final r in t.references)
              ActionChip(
                avatar: const Icon(Icons.open_in_new_rounded, size: 16),
                label: Text(r.title),
                backgroundColor: theme.colorScheme.secondaryContainer,
                side: BorderSide.none,
                onPressed: () => openExternal(context, r.url),
              ),
          ],
        ),
      ]);
    }

    // Remaining practice questions
    if (practiceUsed < t.practice.length) {
      children.add(const SectionLabel('Practice'));
      for (var k = practiceUsed; k < t.practice.length; k++) {
        children.add(Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: QuestionCard(key: ValueKey('end-${t.practice[k].id}'), question: t.practice[k]),
        ));
      }
    }

    // Read status
    final read = app.isRead(t.id);
    children.add(Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          read
              ? FilledButton.tonalIcon(
                  onPressed: () => app.setRead(t.id, false),
                  icon: const Icon(Icons.check_circle_rounded, size: 18),
                  label: const Text('Marked as read'),
                )
              : OutlinedButton.icon(
                  onPressed: () => app.setRead(t.id, true),
                  icon: const Icon(Icons.check_circle_outline_rounded, size: 18),
                  label: const Text('Mark as read'),
                ),
          if (t.practice.isNotEmpty || t.pyqs.isNotEmpty)
            OutlinedButton.icon(
              onPressed: () => Navigator.of(context).push(MaterialPageRoute(
                builder: (_) => PracticeScreen(initialTopicId: t.id, standalone: true),
              )),
              icon: const Icon(Icons.edit_note_rounded, size: 18),
              label: const Text('Practise this topic'),
            ),
        ],
      ),
    ));

    // PYQ panel
    children.add(KeyedSubtree(key: _pyqKey, child: _pyqPanel(context, t)));

    // Next topic
    children.add(_nextTopic(context, t));

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children);
  }

  Widget _section(BuildContext context, int i, DocViewContext dctx) {
    final theme = Theme.of(context);
    final c = AppColors.of(context);
    final doc = _doc!;
    final ds = doc.sections[i];
    final heading = doc.blocks[ds.headingBlock] as TextBlock;
    final bookmarked = saved.isBookmarked(doc.topicId, i);
    final first = ds.firstSentence;
    final last = ds.firstSentence + ds.sentenceCount - 1;
    return ActiveRange(
      active: _active,
      first: first,
      last: last,
      membershipOnly: true,
      builder: (context, act) {
        final reading = act >= 0 && _ttsMine;
        return AnimatedContainer(
          duration: const Duration(milliseconds: 350),
          margin: const EdgeInsets.only(bottom: 18),
          padding: const EdgeInsets.fromLTRB(10, 8, 6, 12),
          decoration: BoxDecoration(
            color: reading ? theme.colorScheme.primaryContainer.withValues(alpha: 0.14) : Colors.transparent,
            borderRadius: BorderRadius.circular(18),
            border: Border(
              left: BorderSide(color: reading ? c.warm : Colors.transparent, width: 2),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: SentenceText(
                        block: heading,
                        ctx: dctx,
                        style: (theme.textTheme.titleLarge ?? const TextStyle()).copyWith(fontSize: 27, height: 1.15, color: theme.colorScheme.onSurface),
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: bookmarked ? 'Remove bookmark' : 'Bookmark this section',
                    visualDensity: VisualDensity.compact,
                    isSelected: bookmarked,
                    onPressed: () => _toggleBookmark(i),
                    icon: Icon(Icons.bookmark_add_outlined, color: c.muted),
                    selectedIcon: Icon(Icons.bookmark_rounded, color: theme.colorScheme.primary),
                  ),
                  IconButton(
                    tooltip: 'Read aloud from here',
                    visualDensity: VisualDensity.compact,
                    onPressed: () => _playFrom(first),
                    icon: Icon(reading ? Icons.graphic_eq_rounded : Icons.play_circle_outline_rounded, color: c.muted),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              SectionBody(section: ds, ctx: dctx),
            ],
          ),
        );
      },
    );
  }

  String _mmss(int secs) {
    final m = secs ~/ 60, s = secs % 60;
    return '$m:${s.toString().padLeft(2, '0')}';
  }

  Widget _gateAction(BuildContext context) {
    final t = _topic!;
    return ValueListenableBuilder<int>(
      valueListenable: _secs,
      builder: (context, secs, _) {
        final total = app.gateSeconds;
        final open = secs >= total;
        final left = math.max(0, total - secs);
        return IconButton(
          tooltip: open
              ? (t.pyqs.isEmpty ? 'Reading time done' : 'Previous year questions are open')
              : 'Past questions open in ${_mmss(left)}',
          onPressed: _scrollToPyqs,
          icon: TimerRing(
            progress: secs / total,
            size: 28,
            child: open
                ? Icon(Icons.check_rounded, size: 15, color: AppColors.of(context).sage)
                : Text('${(left / 60).ceil()}', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600)),
          ),
        );
      },
    );
  }

  Widget _pyqPanel(BuildContext context, Topic t) {
    final theme = Theme.of(context);
    final c = AppColors.of(context);
    if (!app.gateOpen(t.id)) {
      return Padding(
        padding: const EdgeInsets.only(top: 24),
        child: Card(
          color: theme.colorScheme.surfaceContainerLow,
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: ValueListenableBuilder<int>(
              valueListenable: _secs,
              builder: (context, secs, _) {
                final left = math.max(0, app.gateSeconds - secs);
                return Row(
                  children: [
                    TimerRing(
                      progress: secs / app.gateSeconds,
                      size: 52,
                      child: Text(_mmss(left), style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600)),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Previous year questions', style: theme.textTheme.titleMedium),
                          const SizedBox(height: 4),
                          Text(
                            t.pyqs.isEmpty
                                ? 'Read for ${app.settings.pyqMinutes} minutes to unlock the next topic.'
                                : 'They open after ${app.settings.pyqMinutes} minutes of reading. '
                                    'The timer runs only while this page is open.',
                            style: TextStyle(color: c.muted),
                          ),
                        ],
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      );
    }
    final done = app.pyqsAttemptedCount(t);
    return Padding(
      padding: const EdgeInsets.only(top: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionLabel(
            'Previous year questions',
            trailing: t.pyqs.isEmpty ? null : Text('$done of ${t.pyqs.length} tried', style: TextStyle(color: c.muted, fontSize: 13)),
          ),
          ReviewDueTiles(topicId: t.id),
          if (t.pyqs.isEmpty)
            Text('No past questions for this topic yet.', style: TextStyle(color: c.muted)),
          for (final q in t.pyqs)
            Padding(
              key: _pyqTileKey(q.id),
              padding: const EdgeInsets.only(bottom: 10),
              child: _PyqTile(question: q),
            ),
        ],
      ),
    );
  }

  Widget _nextTopic(BuildContext context, Topic t) {
    final theme = Theme.of(context);
    final c = AppColors.of(context);
    final next = app.content.nextTopic(t.id);
    final gate = app.gateOpen(t.id);
    final left = t.pyqs.where((q) => !app.isAttempted(q.id)).length;
    final unlocked = gate && left == 0;

    String? why;
    if (!gate) {
      why = t.pyqs.isEmpty
          ? 'Next topic unlocks after ${app.settings.pyqMinutes} minutes of reading. Take your time with the notes.'
          : 'Next topic unlocks once the past questions open (after ${app.settings.pyqMinutes} minutes of reading) '
              'and you have tried each one.';
    } else if (left > 0) {
      why = 'Try the ${plural(left, 'remaining past question')} above first. Any answer counts, and so does "Show answer". '
          'Seeing real GATE questions now is what makes this topic stick.';
    }

    return Padding(
      padding: const EdgeInsets.only(top: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (next != null)
            FilledButton.icon(
              onPressed: unlocked
                  ? () {
                      app.setRead(t.id, true);
                      Navigator.of(context).pushReplacement(ReaderScreen.route(next.id));
                    }
                  : null,
              icon: Icon(unlocked ? Icons.arrow_forward_rounded : Icons.lock_outline_rounded),
              label: Text('Next topic: ${next.title}', overflow: TextOverflow.ellipsis),
            )
          else
            OutlinedButton.icon(
              onPressed: unlocked
                  ? () {
                      app.setRead(t.id, true);
                      Navigator.of(context).maybePop();
                    }
                  : null,
              icon: Icon(unlocked ? Icons.celebration_outlined : Icons.lock_outline_rounded),
              label: const Text('Last topic of this subject · back to topics'),
            ),
          if (why != null) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(color: theme.colorScheme.surfaceContainer, borderRadius: BorderRadius.circular(16)),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.info_outline_rounded, size: 18, color: c.muted),
                  const SizedBox(width: 10),
                  Expanded(child: Text(why, style: TextStyle(color: c.muted, height: 1.45))),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  // ------------------------------------------------------------- controls
  String _status(Topic t) {
    final mine = tts.ownerId == t.id;
    final playing = mine && tts.state == SpeakState.playing;
    final paused = mine && tts.state == SpeakState.paused;
    if (playing || paused) {
      final n = t.sections.length;
      return '${paused ? 'Paused' : 'Reading'} · section ${tts.section + 1} of $n · sentence ${tts.sentence + 1} of ${tts.sentenceCount}';
    }
    if (tts.noVoice != null && !tts.usingNatural) return tts.noVoice!;
    if (!tts.usingNatural && tts.voicesLoaded && tts.voice == null && tts.voices.isEmpty) return 'Using the system voice';
    return 'Read aloud · ${tts.voiceLabel}';
  }

  List<Widget> _transport(Topic t, {required bool compact}) {
    final mine = tts.ownerId == t.id;
    final playing = mine && tts.state == SpeakState.playing;
    final paused = mine && tts.state == SpeakState.paused;
    final active = playing || paused;
    final density = compact ? VisualDensity.compact : null;
    return [
      IconButton(
        tooltip: 'Back 10 seconds',
        visualDensity: density,
        onPressed: active ? () => tts.rewind() : null,
        icon: const Icon(Icons.replay_10_rounded),
      ),
      IconButton.filled(
        tooltip: playing ? 'Pause' : 'Play',
        visualDensity: density,
        onPressed: _togglePlay,
        icon: Icon(playing ? Icons.pause_rounded : Icons.play_arrow_rounded),
      ),
      IconButton(
        tooltip: 'Next sentence',
        visualDensity: density,
        onPressed: active && tts.sentence < tts.sentenceCount - 1 ? () => tts.next() : null,
        icon: const Icon(Icons.skip_next_rounded),
      ),
    ];
  }

  Widget _ttsBar(BuildContext context) {
    final t = _topic!;
    return ListenableBuilder(
      listenable: tts,
      builder: (context, _) {
        final theme = Theme.of(context);
        final c = AppColors.of(context);
        final mine = tts.ownerId == t.id;
        final active = mine && tts.isActive;
        return Material(
          color: theme.colorScheme.surface,
          child: SafeArea(
            top: false,
            child: Container(
              decoration: BoxDecoration(border: Border(top: BorderSide(color: theme.colorScheme.outline))),
              padding: const EdgeInsets.fromLTRB(8, 6, 8, 6),
              child: CenteredColumn(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(_status(t),
                                maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: c.muted, fontSize: 12.5)),
                          ),
                        ],
                      ),
                    ),
                    Row(
                      children: [
                        ..._transport(t, compact: false),
                        IconButton(
                          tooltip: 'Stop',
                          onPressed: active ? tts.stop : null,
                          icon: const Icon(Icons.stop_rounded),
                        ),
                        const Spacer(),
                        TextButton(
                          onPressed: () => setState(() => _showSpeed = !_showSpeed),
                          child: Text('${app.settings.speed.toStringAsFixed(2)}×'),
                        ),
                        IconButton(
                          tooltip: 'Voice',
                          onPressed: () => showVoicePicker(context),
                          icon: const Icon(Icons.record_voice_over_outlined),
                        ),
                        if (!active)
                          IconButton(
                            tooltip: 'Hide',
                            onPressed: () => setState(() => _ttsOpen = false),
                            icon: const Icon(Icons.close_rounded),
                          ),
                      ],
                    ),
                    if (_showSpeed) const Padding(padding: EdgeInsets.symmetric(horizontal: 8), child: SpeedSlider()),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  // ------------------------------------------------------------- player
  /// The read-aloud player: one tall rounded card with the transcript rolling
  /// upwards under a big title, and a dark curved control deck at the bottom.
  /// Portrait opens it from the headphones button; a phone held sideways gets
  /// the same player with the deck on the right.
  Widget _transcriptView(BuildContext context, Topic t) {
    final mq = MediaQuery.of(context);
    final wide = mq.size.width > mq.size.height && mq.size.height < 600;
    final card = Theme.of(context).colorScheme.surface;
    final border = AppColors.of(context).hairline;

    final text = _playerText(context, t, wide: wide);
    final deck = _deck(context, t, wide: wide);

    return PopScope(
      canPop: !_player,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _player) _closePlayer();
      },
      child: Scaffold(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        body: SafeArea(
          child: Padding(
            padding: EdgeInsets.all(wide ? 8 : 12),
            child: Center(
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: wide ? 1100 : 560),
                child: Container(
                  clipBehavior: Clip.antiAlias,
                  decoration: BoxDecoration(
                    color: card,
                    borderRadius: BorderRadius.circular(wide ? 28 : 36),
                    border: Border.all(color: border),
                  ),
                  child: wide
                      ? Row(children: [Expanded(child: text), SizedBox(width: 168, child: deck)])
                      : Column(children: [Expanded(child: text), deck]),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _playerText(BuildContext context, Topic t, {required bool wide}) {
    final theme = Theme.of(context);
    final c = AppColors.of(context);
    final doc = _doc!;
    final dctx = _docCtx(fontSize: wide ? 22 : 20);
    final subject = app.content.subject(t.subjectId);
    final ink = theme.colorScheme.onSurface;

    final children = <Widget>[
      SizedBox(height: wide ? 4 : 18),
      Text(
        [if (subject != null) subject.title, 'GATE ${t.exam}'].join(' · ').toUpperCase(),
        style: TextStyle(color: c.muted, fontSize: 11.5, letterSpacing: 1.4, fontWeight: FontWeight.w600),
      ),
      const SizedBox(height: 10),
      Text(t.title, style: TextStyle(fontSize: wide ? 30 : 34, height: 1.08, fontWeight: FontWeight.w600, letterSpacing: -0.6, color: ink)),
      const SizedBox(height: 22),
    ];
    for (final ds in doc.sections) {
      final heading = doc.blocks[ds.headingBlock] as TextBlock;
      children.addAll([
        if (ds.index > 0) const SizedBox(height: 26),
        SentenceText(
          block: heading,
          ctx: dctx,
          style: TextStyle(fontSize: wide ? 24 : 22, height: 1.3, fontWeight: FontWeight.w600, letterSpacing: -0.3, color: ink),
        ),
        const SizedBox(height: 10),
        SectionBody(section: ds, ctx: dctx, transcript: true),
      ]);
    }
    // Clears the fade at the bottom edge.
    children.add(const SizedBox(height: 80));

    final scroller = _zoomable(
      controller: _tScroll,
      viewportKey: _tViewportKey,
      padding: EdgeInsets.fromLTRB(wide ? 28 : 24, 0, wide ? 28 : 24, 0),
      child: CenteredColumn(
        maxWidth: 900,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
      ),
    );

    // Soft fade at the top and bottom edges so the text slides in and out.
    final faded = ShaderMask(
      blendMode: BlendMode.dstIn,
      shaderCallback: (r) => const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color(0x00000000), Color(0xFF000000), Color(0xFF000000), Color(0x00000000)],
        stops: [0.0, 0.06, 0.9, 1.0],
      ).createShader(r),
      child: scroller,
    );

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 4),
          child: Row(
            children: [
              _roundButton(
                context,
                tooltip: _player ? 'Back to notes' : 'Back',
                icon: Icons.arrow_back_ios_new_rounded,
                onTap: _closePlayer,
              ),
              const Spacer(),
              _timePill(context),
            ],
          ),
        ),
        Expanded(child: faded),
      ],
    );
  }

  Widget _roundButton(BuildContext context, {required String tooltip, required IconData icon, required VoidCallback onTap}) {
    final c = AppColors.of(context);
    return Tooltip(
      message: tooltip,
      child: Material(
        color: c.sunken,
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: SizedBox(width: 44, height: 44, child: Icon(icon, size: 18, color: Theme.of(context).colorScheme.onSurface)),
        ),
      ),
    );
  }

  String _clock(Duration d) {
    final m = d.inMinutes;
    final s = d.inSeconds % 60;
    return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
  }

  Widget _timePill(BuildContext context) {
    final c = AppColors.of(context);
    final t = _topic!;
    return ListenableBuilder(
      listenable: Listenable.merge([tts, _secs, app]),
      builder: (context, _) {
        final mine = tts.ownerId == t.id && tts.isActive;
        final total = _span(0, _items.length);
        var elapsed = Duration.zero;
        if (mine && tts.sentence >= 0) {
          elapsed = _span(0, tts.sentence);
          if (tts.state == SpeakState.playing) {
            final inside = DateTime.now().difference(_sentenceAt);
            final cap = _durOf(tts.sentence);
            elapsed += inside > cap ? cap : inside;
          }
        }
        final style = TextStyle(
          fontSize: 13.5,
          fontWeight: FontWeight.w600,
          color: Theme.of(context).colorScheme.onSurface,
          fontFeatures: const [FontFeature.tabularFigures()],
        );
        return Semantics(
          label: '${_clock(elapsed)} of about ${_clock(total)}',
          child: Container(
            height: 44,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            decoration: BoxDecoration(color: c.sunken, borderRadius: BorderRadius.circular(22)),
            alignment: Alignment.center,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(_clock(elapsed), style: style),
                Container(width: 1.5, height: 16, margin: const EdgeInsets.symmetric(horizontal: 10), color: c.muted),
                Text(_clock(total), style: style),
              ],
            ),
          ),
        );
      },
    );
  }

  /// The dark control deck: rewind 10 s, a big white play button, forward
  /// 10 s, section dots, speed and voice.
  Widget _deck(BuildContext context, Topic t, {required bool wide}) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final deckColor = dark ? const Color(0xFF151210) : const Color(0xFF2B231D);
    final card = Theme.of(context).colorScheme.surface;
    const onDeck = Color(0xFFF2F0E3);
    const onDeckSoft = Color(0xFFB9B3A3);

    return ListenableBuilder(
      listenable: Listenable.merge([tts, app]),
      builder: (context, _) {
        final mine = tts.ownerId == t.id;
        final playing = mine && tts.state == SpeakState.playing;
        final paused = mine && tts.state == SpeakState.paused;
        final active = playing || paused;
        final sections = t.sections.length;
        final current = active ? tts.section : _sectionInView();

        final play = Tooltip(
          message: playing ? 'Pause' : 'Play',
          child: Material(
            color: Colors.white,
            shape: const CircleBorder(),
            elevation: 0,
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: _togglePlay,
              child: SizedBox(
                width: wide ? 76 : 88,
                height: wide ? 76 : 88,
                child: Icon(playing ? Icons.pause_rounded : Icons.play_arrow_rounded, size: wide ? 40 : 46, color: const Color(0xFF2B231D)),
              ),
            ),
          ),
        );
        Widget side(IconData icon, String tip, VoidCallback? onTap) => IconButton(
              tooltip: tip,
              onPressed: onTap,
              iconSize: 28,
              color: onDeck,
              disabledColor: onDeckSoft.withValues(alpha: 0.45),
              icon: Icon(icon),
            );
        final rewind = side(Icons.replay_10_rounded, 'Back 10 seconds', active ? () => tts.rewind() : null);
        final forward = side(Icons.forward_10_rounded, 'Forward 10 seconds', active ? _forward : null);
        final dots = _dots(sections, current, onDeck, onDeckSoft, vertical: false);
        final speed = Tooltip(
          message: 'Reading speed',
          child: TextButton(
            style: TextButton.styleFrom(foregroundColor: onDeckSoft, visualDensity: VisualDensity.compact),
            onPressed: () => _pickSpeed(context),
            child: Text('${app.settings.speed.toStringAsFixed(2)}×', style: const TextStyle(fontWeight: FontWeight.w600)),
          ),
        );
        final noVoice = tts.noVoice != null && !tts.usingNatural
            ? Padding(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.08), borderRadius: BorderRadius.circular(Radii.control)),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(Icons.volume_off_rounded, size: 18, color: onDeck),
                      const SizedBox(width: 10),
                      Expanded(child: Text(tts.noVoice!, style: const TextStyle(color: onDeck, fontSize: 13, height: 1.4))),
                    ],
                  ),
                ),
              )
            : null;
        final voice = IconButton(
          tooltip: 'Voice',
          visualDensity: VisualDensity.compact,
          color: onDeckSoft,
          onPressed: () => showVoicePicker(context),
          icon: const Icon(Icons.record_voice_over_outlined, size: 20),
        );

        if (wide) {
          return CustomPaint(
            painter: _DeckPainter(deck: deckColor, card: card, vertical: true),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                ?noVoice,
                rewind,
                const SizedBox(height: 10),
                play,
                const SizedBox(height: 10),
                forward,
                const SizedBox(height: 12),
                Row(mainAxisAlignment: MainAxisAlignment.center, children: [speed, voice]),
              ],
            ),
          );
        }
        return CustomPaint(
          painter: _DeckPainter(deck: deckColor, card: card, vertical: false),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(8, 40, 8, 10),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ?noVoice,
                Row(
                  children: [
                    const SizedBox(width: 6),
                    rewind,
                    const Spacer(),
                    play,
                    const Spacer(),
                    forward,
                    const SizedBox(width: 6),
                  ],
                ),
                const SizedBox(height: 14),
                Row(children: [speed, const Spacer(), dots, const Spacer(), voice]),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _dots(int n, int current, Color on, Color off, {required bool vertical}) {
    if (n <= 1) return const SizedBox.shrink();
    // Long topics: show a window of up to 7 dots around the current section.
    const maxDots = 7;
    var first = 0;
    if (n > maxDots) first = (current - maxDots ~/ 2).clamp(0, n - maxDots);
    final last = math.min(n, first + maxDots);
    return Semantics(
      label: 'Section ${current + 1} of $n',
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = first; i < last; i++)
            AnimatedContainer(
              duration: const Duration(milliseconds: 250),
              margin: const EdgeInsets.symmetric(horizontal: 4),
              width: 8,
              height: 8,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: i == current ? on : Colors.transparent,
                border: Border.all(color: i == current ? on : off, width: 1.4),
              ),
            ),
        ],
      ),
    );
  }

  int _sectionInView() {
    final doc = _doc;
    if (doc == null || doc.sentences.isEmpty) return 0;
    final i = _active.value >= 0 ? _active.value : 0;
    return doc.sentences[i.clamp(0, doc.sentences.length - 1)].section;
  }

  Future<void> _pickSpeed(BuildContext context) async {
    const speeds = [0.6, 0.75, 0.9, 1.0, 1.1, 1.25, 1.5, 1.75];
    final v = await showModalBottomSheet<double>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Wrap(
          alignment: WrapAlignment.center,
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final s in speeds)
              ChoiceChip(
                label: Text('${s.toStringAsFixed(2)}×'),
                selected: (app.settings.speed - s).abs() < 0.001,
                onSelected: (_) => Navigator.of(context).pop(s),
              ),
            const SizedBox(width: double.infinity, height: 16),
          ],
        ),
      ),
    );
    if (v != null) await tts.setSpeed(v);
  }
}

/// Paints the dark control deck with its soft hourglass top edge and the two
/// light pockets that hold the rewind and forward buttons.
class _DeckPainter extends CustomPainter {
  final Color deck;
  final Color card;
  final bool vertical;
  const _DeckPainter({required this.deck, required this.card, required this.vertical});

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final fill = Paint()..color = deck;
    final pocket = Paint()..color = Colors.white.withValues(alpha: 0.07);
    if (vertical) {
      final p = Path()
        ..moveTo(28, 0)
        ..cubicTo(6, h * 0.25, 6, h * 0.75, 28, h)
        ..lineTo(w, h)
        ..lineTo(w, 0)
        ..close();
      canvas.drawPath(p, fill);
      return;
    }
    // Top edge: flat in the middle, flaring down towards both sides.
    const rise = 34.0;
    final p = Path()
      ..moveTo(0, rise)
      ..cubicTo(w * 0.18, rise, w * 0.22, 0, w * 0.36, 0)
      ..lineTo(w * 0.64, 0)
      ..cubicTo(w * 0.78, 0, w * 0.82, rise, w, rise)
      ..lineTo(w, h)
      ..lineTo(0, h)
      ..close();
    canvas.drawPath(p, fill);
    // Pockets around the side buttons (they sit at the edges, 40 px down).
    const r = 34.0;
    final cy = 40 + 44.0;
    canvas.drawRRect(RRect.fromLTRBR(-r, cy - r, 70, cy + r, const Radius.circular(r)), pocket);
    canvas.drawRRect(RRect.fromLTRBR(w - 70, cy - r, w + r, cy + r, const Radius.circular(r)), pocket);
  }

  @override
  bool shouldRepaint(_DeckPainter old) => old.deck != deck || old.card != card || old.vertical != vertical;
}

/// One past-year question as an expandable tile.
class _PyqTile extends StatelessWidget {
  final Question question;
  const _PyqTile({required this.question});

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final theme = Theme.of(context);
    final c = AppColors.of(context);
    final res = app.lastResult[question.id];
    final preview = markdownToPlain(question.q).replaceAll('\n', ' ');
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Theme(
        data: theme.copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          key: PageStorageKey('pyq-${question.id}'),
          maintainState: true,
          tilePadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 18),
          leading: Icon(
            res == null ? Icons.radio_button_unchecked_rounded : (res ? Icons.check_circle_rounded : Icons.cancel_rounded),
            color: res == null ? c.muted : (res ? c.correct : c.wrong),
          ),
          title: Text(question.pyqLabel, style: theme.textTheme.titleSmall),
          subtitle: Text(preview, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(color: c.muted, fontSize: 13.5)),
          children: [QuestionBody(question: question, showMeta: false)],
        ),
      ),
    );
  }
}
