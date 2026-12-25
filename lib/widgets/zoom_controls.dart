import '../theme.dart';
import '../state/app_state.dart';
import '../ui.dart';

/// A− / A+ buttons and a 0.8×–2.0× slider for the reading page zoom. The
/// zoom scales the whole reading page (text, code, tables, spacing) and
/// reflows it to the screen width.
class ZoomControls extends StatelessWidget {
  /// Called instead of saving directly, so the reader can keep its place.
  final ValueChanged<double>? onChanged;
  const ZoomControls({super.key, this.onChanged});

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final s = app.settings.textScale;
    void set(double v) {
      final c = (v.clamp(0.8, 2.0) * 100).roundToDouble() / 100;
      if (onChanged != null) {
        onChanged!(c);
      } else {
        app.setTextScale(c);
      }
    }

    return Row(
      children: [
        IconButton.outlined(
          style: IconButton.styleFrom(side: BorderSide(color: AppColors.of(context).hairline), minimumSize: const Size(38, 38)),
          tooltip: 'Zoom out (Ctrl −)',
          onPressed: s <= 0.8 ? null : () => set(s - 0.1),
          icon: const Text('A−', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
        ),
        Expanded(
          child: Slider(
            min: 0.8,
            max: 2.0,
            divisions: 24,
            value: s.clamp(0.8, 2.0),
            label: '${(s * 100).round()}%',
            semanticFormatterCallback: (v) => 'Page zoom ${(v * 100).round()} percent',
            onChanged: set,
          ),
        ),
        IconButton.outlined(
          style: IconButton.styleFrom(side: BorderSide(color: AppColors.of(context).hairline), minimumSize: const Size(38, 38)),
          tooltip: 'Zoom in (Ctrl +)',
          onPressed: s >= 2.0 ? null : () => set(s + 0.1),
          icon: const Text('A+', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
        ),
        const SizedBox(width: 4),
        SizedBox(
          width: 52,
          child: TextButton(
            style: TextButton.styleFrom(padding: EdgeInsets.zero, minimumSize: const Size(44, 40)),
            onPressed: s == 1.0 ? null : () => set(1.0),
            child: Text('${(s * 100).round()}%'),
          ),
        ),
      ],
    );
  }
}

Future<void> showZoomSheet(BuildContext context, {ValueChanged<double>? onChanged}) => showModalBottomSheet(
      context: context,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(left: 4, bottom: 8, top: 12),
                child: Text('Page zoom', style: Theme.of(ctx).textTheme.titleMedium),
              ),
              ZoomControls(onChanged: onChanged),
              Padding(
                padding: const EdgeInsets.only(left: 4, top: 4),
                child: Text(
                  'Scales the whole page and reflows it. Pinch with two fingers on the notes, '
                  'or press Ctrl + and Ctrl − on a keyboard (Ctrl 0 resets).',
                  style: TextStyle(color: Theme.of(ctx).colorScheme.onSurfaceVariant, fontSize: 13),
                ),
              ),
            ],
          ),
        ),
      ),
    );
