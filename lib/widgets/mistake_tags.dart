import '../models/attempt.dart';
import '../theme.dart';
import '../ui.dart';

/// "What went wrong?" chips. Tapping the selected chip clears it.
class MistakeTagChips extends StatelessWidget {
  final MistakeTag? selected;
  final ValueChanged<MistakeTag?> onChanged;
  final VoidCallback? onSkip;
  final bool showTitle;
  const MistakeTagChips({super.key, required this.selected, required this.onChanged, this.onSkip, this.showTitle = true});

  @override
  Widget build(BuildContext context) {
    final muted = AppColors.of(context).muted;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (showTitle) ...[
          Text('What went wrong?', style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: 2),
          Text('One tap tags this mistake, so the Progress page can spot patterns. Optional.',
              style: TextStyle(color: muted, fontSize: 13)),
          const SizedBox(height: 10),
        ],
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final t in MistakeTag.values)
              ChoiceChip(
                label: Text(t.label),
                selected: selected == t,
                showCheckmark: false,
                onSelected: (v) => onChanged(v ? t : null),
              ),
            if (onSkip != null && selected == null)
              ActionChip(label: Text('Skip', style: TextStyle(color: muted)), onPressed: onSkip),
          ],
        ),
      ],
    );
  }
}

/// Bottom sheet to pick or change a tag later. Returns (changed, tag).
Future<(bool, MistakeTag?)> pickMistakeTag(BuildContext context, MistakeTag? current) async {
  final r = await showModalBottomSheet<(bool, MistakeTag?)>(
    context: context,
    builder: (ctx) {
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('What went wrong?', style: Theme.of(ctx).textTheme.titleMedium),
              const SizedBox(height: 14),
              MistakeTagChips(
                selected: current,
                showTitle: false,
                onChanged: (t) => Navigator.pop(ctx, (true, t)),
              ),
              if (current != null) ...[
                const SizedBox(height: 12),
                TextButton.icon(
                  onPressed: () => Navigator.pop(ctx, (true, null)),
                  icon: const Icon(Icons.close_rounded, size: 18),
                  label: const Text('Remove tag'),
                ),
              ],
            ],
          ),
        ),
      );
    },
  );
  return r ?? (false, current);
}
