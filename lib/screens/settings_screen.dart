import '../state/app_state.dart';
import '../theme.dart';
import '../ui.dart';
import '../widgets/accuracy_chart.dart' show shortDate;
import '../widgets/common.dart';
import '../widgets/glow.dart';
import '../widgets/platform_settings.dart';
import '../widgets/practice_widgets.dart';
import '../widgets/voice_picker.dart';
import 'palette_screen.dart';
import '../widgets/zoom_controls.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final c = AppColors.of(context);
    final s = app.settings;

    final pad = pagePadding(context);

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        bottom: false,
        child: ListView(
        padding: pad.copyWith(top: Space.l, bottom: 120),
        children: [
          CenteredColumn(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const PageHeader('Settings'),
                const SizedBox(height: Space.l),
                const _ExamHero(),
                const SizedBox(height: Space.s),
                SettingsGroup('Appearance', children: [
                  SettingBlock(
                    icon: Icons.palette_outlined,
                    title: 'Colours',
                    subtitle: AppPalette.byId(s.palette).name,
                    trailing: Icon(Icons.chevron_right_rounded, color: c.muted),
                    onTap: () => Navigator.of(context).push(PaletteScreen.route()),
                  ),
                  SettingBlock(
                    icon: Icons.contrast_rounded,
                    title: 'Theme',
                    child: PillToggle<ThemeMode>(
                      items: const [(ThemeMode.system, 'System'), (ThemeMode.light, 'Light'), (ThemeMode.dark, 'Dark')],
                      value: s.themeMode,
                      onChanged: (v) => app.updateSettings((x) => x.themeMode = v),
                    ),
                  ),
                  SettingBlock(
                    icon: Icons.format_size_rounded,
                    title: 'Page zoom in notes',
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const ZoomControls(),
                        const SizedBox(height: 6),
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(color: c.sunken, borderRadius: BorderRadius.circular(Radii.control)),
                          child: Text(
                            'A stack works like a pile of plates: the last plate you put on is the first one you take off.',
                            style: TextStyle(fontSize: 16 * s.textScale, height: 1.55),
                          ),
                        ),
                      ],
                    ),
                  ),
                ]),
                SettingsGroup('Study', children: [
                  for (final (id, name) in const [('CSE', 'GATE CSE date'), ('DA', 'GATE DA date')])
                    SettingBlock(
                      icon: Icons.event_outlined,
                      title: name,
                      subtitle: '${app.daysToExamFor(id) < 0 ? 0 : app.daysToExamFor(id)} days left',
                      trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                        Text('${shortDate(app.examDateFor(id))} ${app.examDateFor(id).year}', style: TextStyle(fontSize: 14, color: c.muted)),
                        Icon(Icons.chevron_right_rounded, size: 20, color: c.muted),
                      ]),
                      onTap: () async {
                        final now = DateTime.now();
                        final picked = await showDatePicker(
                          context: context,
                          initialDate: app.examDateFor(id),
                          firstDate: DateTime(now.year - 1),
                          lastDate: DateTime(now.year + 3),
                          helpText: name,
                        );
                        if (picked != null) {
                          app.updateSettings((x) => id == 'DA' ? x.daExamDate = picked : x.examDate = picked);
                        }
                      },
                    ),
                  SettingBlock(
                    icon: Icons.lock_clock_outlined,
                    title: 'Past questions open after',
                    child: PillToggle<int>(
                      items: const [(5, '5 minutes'), (10, '10 minutes')],
                      value: s.pyqMinutes,
                      onChanged: (v) => app.updateSettings((x) => x.pyqMinutes = v),
                    ),
                  ),
                ]),
                SettingsGroup('Read aloud', children: [
                  const SettingBlock(icon: Icons.speed_rounded, title: 'Default speed', child: SpeedSlider()),
                  ListenableBuilder(
                    listenable: app.tts,
                    builder: (context, _) => SettingBlock(
                      icon: Icons.record_voice_over_outlined,
                      title: 'Voice',
                      subtitle: s.voiceName == null ? 'Automatic · ${app.tts.voiceLabel}' : app.tts.voiceLabel,
                      trailing: Icon(Icons.chevron_right_rounded, size: 20, color: c.muted),
                      onTap: () => showVoicePicker(context),
                    ),
                  ),
                  SettingBlock(
                    icon: Icons.volume_up_outlined,
                    title: 'Play a sample',
                    trailing: Icon(Icons.play_arrow_rounded, size: 22, color: c.warmText),
                    onTap: app.tts.preview,
                  ),
                ]),
                const PracticeSettingsGroup(),
                const PlatformSettingsSection(), // focus lock + study calls
                SettingsGroup('Data', children: [
                  SettingBlock(
                    icon: Icons.save_outlined,
                    title: '${plural(app.attempts.length, 'answer')} · ${plural(app.readTopics.length, 'topic')} read',
                    subtitle: 'Stored only on this device',
                  ),
                  SettingBlock(
                    icon: Icons.restart_alt_rounded,
                    color: c.wrong,
                    title: 'Reset progress',
                    onTap: () async {
                      final ok = await showDialog<bool>(
                        context: context,
                        builder: (ctx) => AlertDialog(
                          title: const Text('Reset progress?'),
                          content: const Text(
                            'This clears read topics, reading time, answered questions, mistake tags and the progress chart. '
                            'Your settings stay. This cannot be undone.',
                          ),
                          actions: [
                            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
                            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Reset')),
                          ],
                        ),
                      );
                      if (ok == true) {
                        await app.resetProgress();
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Progress reset.')));
                        }
                      }
                    },
                  ),
                ]),
                SettingsGroup('About', children: [
                  SettingBlock(
                    icon: Icons.info_outline_rounded,
                    title: 'Gate Blaster',
                    subtitle: '${app.content.subjects.length} subjects · ${app.content.allTopics.length} topics · '
                        '${app.content.allQuestions.length} questions',
                    child: app.content.warnings.isEmpty
                        ? null
                        : Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [for (final w in app.content.warnings) Text('• $w', style: TextStyle(color: c.wrong, fontSize: 13))],
                          ),
                  ),
                ]),
              ],
            ),
          ),
        ],
      ),
      ),
    );
  }
}


/// Top card on Settings: both exam countdowns side by side as dot numbers.
/// Tap a half to change that date.
class _ExamHero extends StatelessWidget {
  const _ExamHero();

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    Widget half(String id) {
      final d = app.daysToExamFor(id);
      final date = app.examDateFor(id);
      return Expanded(
        child: Semantics(
          label: 'GATE $id in ${d < 0 ? 0 : d} days, ${shortDate(date)}',
          excludeSemantics: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              GlassChip('GATE $id', icon: Icons.event_outlined),
              const SizedBox(height: 14),
              DotNumber('${d < 0 ? 0 : d}', dot: 6),
              const SizedBox(height: 8),
              Text('days · ${shortDate(date)}',
                  style: TextStyle(color: Colors.white.withValues(alpha: 0.85), fontSize: 13)),
            ],
          ),
        ),
      );
    }

    return GlowCard(
      glow: Glow.ember,
      padding: const EdgeInsets.all(18),
      child: Row(children: [
        half('CSE'),
        Container(width: 1, height: 70, color: Colors.white.withValues(alpha: 0.18)),
        const SizedBox(width: 18),
        half('DA'),
      ]),
    );
  }
}
