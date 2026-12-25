import '../state/app_state.dart';
import '../theme.dart';
import '../ui.dart';
import '../widgets/common.dart';

/// Pick one of four colour themes. Each shows a real notes page and a
/// practice card in its light and dark version.
class PaletteScreen extends StatelessWidget {
  const PaletteScreen({super.key});

  static Route<void> route() => MaterialPageRoute(builder: (_) => const PaletteScreen());

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final current = app.settings.palette;
    return Scaffold(
      appBar: AppBar(title: const Text('Colours')),
      body: ListView(
        padding: pagePadding(context).copyWith(top: Space.s, bottom: pageEndSpace(context)),
        children: [
          CenteredColumn(
            maxWidth: 860,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final p in AppPalette.all) ...[
                  _PaletteCard(
                    palette: p,
                    selected: p.id == current,
                    onTap: () => app.updateSettings((s) => s.palette = p.id),
                  ),
                  const SizedBox(height: Space.l),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _PaletteCard extends StatelessWidget {
  final AppPalette palette;
  final bool selected;
  final VoidCallback onTap;
  const _PaletteCard({required this.palette, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final theme = Theme.of(context);
    return Semantics(
      button: true,
      selected: selected,
      label: '${palette.name} colours',
      child: Material(
        color: theme.colorScheme.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Radii.card),
          side: BorderSide(color: selected ? c.warm : c.hairline, width: selected ? 2 : 1),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(Space.m),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(4, 2, 4, Space.m),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(palette.name, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                            const SizedBox(height: 2),
                            Text(palette.blurb, style: TextStyle(color: c.muted, fontSize: 13)),
                          ],
                        ),
                      ),
                      Icon(
                        selected ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded,
                        color: selected ? c.warm : c.muted,
                      ),
                    ],
                  ),
                ),
                Row(
                  children: [
                    Expanded(child: PalettePreview(palette: palette, brightness: Brightness.light)),
                    const SizedBox(width: Space.s),
                    Expanded(child: PalettePreview(palette: palette, brightness: Brightness.dark)),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A small, real sample of the app drawn in [palette]: a notes page with a
/// highlighted sentence and a practice card with a right and a wrong answer.
class PalettePreview extends StatelessWidget {
  final AppPalette palette;
  final Brightness brightness;
  const PalettePreview({super.key, required this.palette, required this.brightness});

  @override
  Widget build(BuildContext context) {
    final data = buildTheme(brightness, palette);
    return IgnorePointer(
      child: Theme(
        data: data,
        child: Builder(builder: (context) {
          final c = AppColors.of(context);
          final scheme = Theme.of(context).colorScheme;
          final t = palette.tones(brightness);
          return Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [t.bgTop, t.bg, t.bgBottom],
              ),
              borderRadius: BorderRadius.circular(Radii.control),
              border: Border.all(color: c.hairline),
            ),
            padding: const EdgeInsets.all(10),
            child: DefaultTextStyle(
              style: TextStyle(color: scheme.onSurface, fontSize: 11, height: 1.45, fontFamily: sansFont),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(brightness == Brightness.dark ? 'Dark' : 'Light',
                      style: TextStyle(color: c.muted, fontSize: 10, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 6),
                  const Text('Stacks', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, height: 1.2)),
                  const SizedBox(height: 4),
                  Text.rich(TextSpan(children: [
                    const TextSpan(text: 'A stack adds and removes from one end. '),
                    TextSpan(
                      text: 'The last item pushed is the first popped.',
                      style: TextStyle(backgroundColor: c.warm.withValues(alpha: 0.22)),
                    ),
                  ])),
                  const SizedBox(height: 6),
                  ThinBar(value: 0.6, color: c.warm),
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: scheme.surface,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: c.hairline),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text('GATE 2021 · PYQ', style: TextStyle(color: c.warmText, fontSize: 9.5, fontWeight: FontWeight.w600)),
                        const SizedBox(height: 3),
                        const Text('Push 1, 2, 3 then pop. What comes out?', style: TextStyle(fontWeight: FontWeight.w500)),
                        const SizedBox(height: 5),
                        _option(context, 'A  3', c.correct, Icons.check_rounded),
                        const SizedBox(height: 4),
                        _option(context, 'B  1', c.wrong, Icons.close_rounded),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  Container(
                    height: 26,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(color: scheme.primary, borderRadius: BorderRadius.circular(8)),
                    child: Text('Continue',
                        style: TextStyle(color: scheme.onPrimary, fontSize: 11, fontWeight: FontWeight.w600)),
                  ),
                ],
              ),
            ),
          );
        }),
      ),
    );
  }

  Widget _option(BuildContext context, String text, Color color, IconData icon) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.10),
          borderRadius: BorderRadius.circular(7),
          border: Border.all(color: color.withValues(alpha: 0.6)),
        ),
        child: Row(children: [
          Expanded(child: Text(text)),
          Icon(icon, size: 12, color: color),
        ]),
      );
}
