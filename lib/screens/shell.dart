import '../services/natural_voice/natural_voice.dart';
import '../state/app_state.dart';
import '../theme.dart';
import '../ui.dart';
import '../widgets/common.dart';
import '../widgets/glass_nav.dart';
import 'practice_screen.dart';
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

  @override
  void initState() {
    super.initState();
    // Android: offer the natural voice download straight away. It runs in the
    // background (Android's own downloader), so nothing waits for it.
    Future<void>.delayed(const Duration(milliseconds: 1500), _offerVoice);
  }

  Future<void> _offerVoice() async {
    if (!mounted) return;
    final k = AppScope.read(context).tts.natural;
    if (!k.supported || k.state == NaturalVoiceState.ready || k.state == NaturalVoiceState.downloading) return;
    final go = await showModalBottomSheet<bool>(
      context: context,
      builder: (ctx) => const _VoiceOffer(),
    );
    if (go == true) await k.download();
  }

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

/// Practice tab: the practice hub (review card and four start cards).
class PracticeTab extends StatelessWidget {
  const PracticeTab({super.key});

  @override
  Widget build(BuildContext context) => const PracticeHub();
}

/// First launch on Android: get the soft natural voice before reading.
class _VoiceOffer extends StatelessWidget {
  const _VoiceOffer();

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final t = Theme.of(context).textTheme;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(22, 4, 22, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(children: [
              Icon(Icons.graphic_eq_rounded, color: c.warm),
              const SizedBox(width: 10),
              Expanded(child: Text('Get the natural reading voice', style: t.titleMedium)),
            ]),
            const SizedBox(height: 10),
            Text(
              'A soft, natural voice for read-aloud. About ${NaturalVoice.downloadMb} MB, once, and it works offline after that. '
              'It downloads in the background, so you can keep studying or leave the app.',
              style: TextStyle(color: c.muted, height: 1.4),
            ),
            const SizedBox(height: 18),
            FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Download now')),
            const SizedBox(height: 4),
            TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Not now')),
          ],
        ),
      ),
    );
  }
}
