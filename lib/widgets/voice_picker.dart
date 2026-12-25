import '../services/natural_voice/natural_voice.dart';
import '../services/tts_service.dart';
import '../state/app_state.dart';
import '../theme.dart';
import '../ui.dart';

/// Bottom sheet listing English voices, softest first.
Future<void> showVoicePicker(BuildContext context) {
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => const _VoiceSheet(),
  );
}

class _VoiceSheet extends StatelessWidget {
  const _VoiceSheet();

  @override
  Widget build(BuildContext context) {
    final app = AppScope.read(context);
    final tts = app.tts;
    return ListenableBuilder(
      listenable: tts,
      builder: (context, _) {
        final c = AppColors.of(context);
        final auto = app.settings.voiceName == null;
        return SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.75),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 12, 4),
                  child: Row(
                    children: [
                      Expanded(child: Text('Reading voice', style: Theme.of(context).textTheme.titleMedium)),
                      TextButton.icon(
                        onPressed: tts.preparingPreview ? null : tts.preview,
                        icon: tts.preparingPreview ? const _Spinner(18) : const Icon(Icons.volume_up_outlined, size: 18),
                        label: Text(tts.preparingPreview ? 'Preparing…' : 'Preview'),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 4),
                if (!tts.voicesLoaded && !tts.natural.supported)
                  const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator()))
                else
                  Flexible(
                    child: ListView(
                      shrinkWrap: true,
                      padding: const EdgeInsets.fromLTRB(8, 0, 8, 12),
                      children: [
                        if (tts.natural.supported) ..._natural(context, tts),
                        if (tts.natural.supported) _heading(context, 'Device voices · English (India)'),
                        _tile(context, null, auto, 'Automatic',
                            tts.usingNatural ? 'The natural voice' : (tts.bestVoice == null ? 'System default voice' : tts.bestVoice!.label)),
                        if (tts.voices.isEmpty)
                          Padding(
                            padding: const EdgeInsets.all(16),
                            child: Text(
                              'No English voices were reported by this device. On Android, install or update '
                              '"Speech Services by Google" and download an English voice in system settings.',
                              style: TextStyle(color: c.muted),
                            ),
                          ),
                        for (final v in tts.voices)
                          _tile(context, v, !auto && !tts.naturalChosen && tts.voice?.name == v.name && tts.voice?.locale == v.locale, v.label, null),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _heading(BuildContext context, String text) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
        child: Text(text, style: TextStyle(color: AppColors.of(context).muted, fontSize: 13, fontWeight: FontWeight.w600)),
      );

  /// Natural voice section (Android): download once, then pick one of its voices.
  List<Widget> _natural(BuildContext context, TtsService tts) {
    final k = tts.natural;
    final c = AppColors.of(context);
    final out = <Widget>[_heading(context, 'Natural voices · computer-generated, by Supertonic')];
    switch (k.state) {
      case NaturalVoiceState.ready:
        final auto = AppScope.read(context).settings.voiceName == null;
        for (final v in naturalSpeakers) {
          final sel = tts.naturalChosen && tts.naturalSpeaker.id == v.id || auto && v == naturalSpeakers.first;
          out.add(ListTile(
            selected: sel,
            selectedTileColor: Theme.of(context).colorScheme.primaryContainer,
            selectedColor: Theme.of(context).colorScheme.onSurface,
            leading: sel && tts.preparingPreview
                ? const _Spinner(24)
                : Icon(sel ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded),
            title: Text(v.name),
            onTap: () => tts.setNaturalSpeaker(v),
          ));
        }
        out.add(Align(
          alignment: Alignment.centerLeft,
          child: TextButton(
            onPressed: () => k.deleteModel(),
            child: Text('Remove natural voices (frees about ${NaturalVoice.downloadMb} MB)', style: TextStyle(color: c.muted)),
          ),
        ));
      case NaturalVoiceState.downloading:
        out.add(Padding(
          padding: const EdgeInsets.fromLTRB(16, 6, 8, 6),
          child: Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(k.progress >= 0.99
                    ? 'Unpacking…'
                    : k.waitingForNetwork
                        ? 'Waiting for a connection · ${(k.progress * 100).round()}%'
                        : 'Downloading · ${(k.progress * 100).round()}%'),
                const SizedBox(height: 8),
                LinearProgressIndicator(value: k.progress >= 0.99 ? null : k.progress, minHeight: 4),
                const SizedBox(height: 6),
                Text('Keeps going if you leave the app.', style: TextStyle(color: c.muted, fontSize: 12.5)),
              ]),
            ),
            TextButton(onPressed: k.cancelDownload, child: const Text('Cancel')),
          ]),
        ));
      case NaturalVoiceState.missing:
      case NaturalVoiceState.failed:
        out.add(ListTile(
          leading: Icon(Icons.download_rounded, color: c.warm),
          title: Text(k.state == NaturalVoiceState.failed ? 'Try the download again' : 'Download natural voices'),
          subtitle: Text(k.error ?? 'About ${NaturalVoice.downloadMb} MB, once. Works offline after that.'),
          onTap: k.download,
        ));
      case NaturalVoiceState.unsupported:
        break;
    }
    return out;
  }

  Widget _tile(BuildContext context, TtsVoice? v, bool selected, String title, String? subtitle) {
    final tts = AppScope.read(context).tts;
    return ListTile(
      selected: selected,
      selectedTileColor: Theme.of(context).colorScheme.primaryContainer,
      selectedColor: Theme.of(context).colorScheme.onSurface,
      leading: Icon(selected ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded),
      title: Text(title),
      subtitle: subtitle == null ? null : Text(subtitle),
      onTap: () async {
        await tts.setVoice(v);
        await tts.preview();
      },
    );
  }
}

class _Spinner extends StatelessWidget {
  final double size;
  const _Spinner(this.size);

  @override
  Widget build(BuildContext context) => SizedBox(
        width: size,
        height: size,
        child: const Padding(padding: EdgeInsets.all(2), child: CircularProgressIndicator(strokeWidth: 2)),
      );
}

/// Compact speed control: 0.5x – 2.0x.
class SpeedSlider extends StatelessWidget {
  const SpeedSlider({super.key});

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final speed = app.settings.speed;
    return Row(
      children: [
        Expanded(
          child: Slider(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            min: 0.5,
            max: 2.0,
            divisions: 30,
            value: speed,
            label: '${speed.toStringAsFixed(2)}×',
            onChanged: (v) => app.tts.setSpeed(v),
          ),
        ),
        SizedBox(width: 52, child: Text('${speed.toStringAsFixed(2)}×', textAlign: TextAlign.end, style: const TextStyle(fontFeatures: [FontFeature.tabularFigures()]))),
      ],
    );
  }
}
