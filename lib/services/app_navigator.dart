import '../screens/reader_screen.dart';
import '../ui.dart';
import 'focus_lock.dart';

/// The app's root navigator, so services (reminders, notifications) can open
/// screens without a BuildContext.
final appNavigatorKey = GlobalKey<NavigatorState>(debugLabel: 'appNavigator');

/// Starts the reading-session focus lock whenever a topic reader opens.
///
/// Works without touching the reader: a reader route is recognised by its
/// name ('reader' or '/reader') or by the page its builder makes.
class FocusRouteObserver extends NavigatorObserver {
  /// Called with the topic id each time a reader opens.
  final void Function(String topicId)? onReaderOpened;

  FocusRouteObserver({this.onReaderOpened});

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    final name = route.settings.name;
    if (name == 'reader' || name == '/reader') {
      final a = route.settings.arguments;
      _opened(a is String ? a : '');
      return;
    }
    if (route is! ModalRoute) return;
    // Look at the page once it is built; builders are never called here.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final ctx = route.subtreeContext;
      if (ctx == null || !route.isActive) return;
      final reader = _findReader(ctx);
      if (reader != null) _opened(reader.topicId);
    });
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    if (newRoute != null) didPush(newRoute, oldRoute);
  }

  void _opened(String topicId) {
    onReaderOpened?.call(topicId);
    FocusLock.instance.startReading();
  }

  /// Breadth-first search a few levels below the route's content root.
  static ReaderScreen? _findReader(BuildContext root) {
    var level = <Element>[];
    root.visitChildElements(level.add);
    for (var depth = 0; depth < 8 && level.isNotEmpty; depth++) {
      final next = <Element>[];
      for (final e in level) {
        final w = e.widget;
        if (w is ReaderScreen) return w;
        e.visitChildren(next.add);
      }
      level = next;
    }
    return null;
  }
}
