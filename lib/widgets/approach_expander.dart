import '../models/content.dart';
import '../services/links.dart';
import '../theme.dart';
import '../ui.dart';
import '../utils/approach_steps.dart';

/// "How to approach this type": the explanation as numbered steps, plus the
/// Google AI Mode button that asks for a reusable method.
class ApproachExpander extends StatefulWidget {
  final Question question;
  const ApproachExpander({super.key, required this.question});

  @override
  State<ApproachExpander> createState() => _ApproachExpanderState();
}

class _ApproachExpanderState extends State<ApproachExpander> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = AppColors.of(context);
    final steps = approachSteps(widget.question.explanation);
    return Container(
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: theme.colorScheme.outline.withValues(alpha: 0.7)),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            onTap: () => setState(() => _open = !_open),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              child: Row(
                children: [
                  Icon(Icons.lightbulb_outline_rounded, size: 20, color: c.cool),
                  const SizedBox(width: 10),
                  Expanded(child: Text('How to approach this type', style: theme.textTheme.titleSmall)),
                  AnimatedRotation(
                    turns: _open ? 0.5 : 0,
                    duration: const Duration(milliseconds: 200),
                    child: Icon(Icons.expand_more_rounded, color: c.muted),
                  ),
                ],
              ),
            ),
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            alignment: Alignment.topCenter,
            child: !_open
                ? const SizedBox(width: double.infinity)
                : Padding(
                    padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          'The same steps work when the numbers or variables change.',
                          style: TextStyle(color: c.muted, fontSize: 13.5),
                        ),
                        const SizedBox(height: 10),
                        if (steps.isEmpty)
                          Text('No worked steps for this one yet. Ask AI Mode for the method.', style: TextStyle(color: c.muted)),
                        for (var i = 0; i < steps.length; i++)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Container(
                                  width: 24,
                                  height: 24,
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                    color: theme.colorScheme.tertiaryContainer,
                                    shape: BoxShape.circle,
                                  ),
                                  child: Text('${i + 1}', style: theme.textTheme.labelMedium?.copyWith(fontWeight: FontWeight.w700)),
                                ),
                                const SizedBox(width: 10),
                                Expanded(child: Text(steps[i], style: const TextStyle(fontSize: 15, height: 1.5))),
                              ],
                            ),
                          ),
                        const SizedBox(height: 4),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: FilledButton.tonalIcon(
                            onPressed: () => openExternal(context, googleAiModeUrl(widget.question)),
                            icon: const Icon(Icons.auto_awesome_outlined, size: 18),
                            label: const Text('Ask AI Mode for the method'),
                          ),
                        ),
                      ],
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}
