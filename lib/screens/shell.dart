import '../theme.dart';
import '../ui.dart';
import '../widgets/common.dart';
import '../widgets/glass_nav.dart';
import 'practice_screen.dart';
import 'progress_screen.dart';
import 'settings_screen.dart';
import 'study_screen.dart';

const _items = [
  PillNavItem('Study', Icons.auto_stories_outlined, Icons.auto_stories_rounded),
  PillNavItem('Practice', Icons.edit_note_outlined, Icons.edit_note_rounded),
  PillNavItem('Settings', Icons.tune_outlined, Icons.tune_rounded),
];

/// Top-level navigation: Study · Practice · Settings. A floating frosted pill
/// on phones, a slim frosted rail on wide screens.
class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  /// 0 Study, 1 Practice, 2 Settings.
  static void goTo(BuildContext context, int index) =>
      context.findAncestorStateOfType<_HomeShellState>()?._select(index);

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _index = 0;
  final _visited = <int>{0};

  void _select(int i) => setState(() {
        _index = i;
        _visited.add(i);
      });

  Widget _page(int i) {
    if (!_visited.contains(i)) return const SizedBox.shrink();
    return switch (i) {
      0 => const StudyScreen(),
      1 => const PracticeTab(),
      _ => const SettingsScreen(),
    };
  }

  @override
  Widget build(BuildContext context) {
    final body = IndexedStack(index: _index, children: [for (var i = 0; i < _items.length; i++) _page(i)]);
    final Widget layout;
    if (isWide(context)) {
      layout = GlassRailLayout(
        backgroundColor: Colors.transparent,
        body: body,
        rail: PillNavRail(
          items: _items,
          selectedIndex: _index,
          onSelected: _select,
        ),
      );
    } else {
      // Pages scroll under a glass pill that slides away while scrolling down.
      layout = GlassBottomNavScaffold(
        backgroundColor: Colors.transparent,
        selectedIndex: _index,
        body: body,
        navigationBar: PillNavBar(items: _items, selectedIndex: _index, onSelected: _select),
      );
    }
    return DecoratedBox(decoration: BoxDecoration(gradient: pageGradient(context)), child: layout);
  }
}

/// Practice tab: the practice area, with Progress one icon away at the top
/// right. Both views keep their state while switching.
class PracticeTab extends StatefulWidget {
  const PracticeTab({super.key});

  @override
  State<PracticeTab> createState() => _PracticeTabState();
}

class _PracticeTabState extends State<PracticeTab> {
  bool _progress = false;
  bool _progressBuilt = false;

  void _show(bool progress) => setState(() {
        _progress = progress;
        if (progress) _progressBuilt = true;
      });

  @override
  Widget build(BuildContext context) {
    final reduce = MediaQuery.disableAnimationsOf(context);
    Widget fade(bool visible, Widget child) => IgnorePointer(
          ignoring: !visible,
          child: AnimatedOpacity(
            opacity: visible ? 1 : 0,
            duration: reduce ? Duration.zero : const Duration(milliseconds: 220),
            child: TickerMode(enabled: visible, child: child),
          ),
        );
    return Stack(
      children: [
        Positioned.fill(
          child: Offstage(
            offstage: _progress && reduce,
            child: fade(!_progress, PracticeScreen(onShowProgress: () => _show(true))),
          ),
        ),
        if (_progressBuilt)
          Positioned.fill(
            child: Offstage(
              offstage: !_progress,
              child: fade(_progress, ProgressScreen(onBack: () => _show(false))),
            ),
          ),
      ],
    );
  }
}
