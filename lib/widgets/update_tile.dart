import '../services/app_update.dart';
import '../services/native_bridge.dart';
import '../theme.dart';
import '../ui.dart';
import 'common.dart';

/// Settings row that updates the Android app from GitHub Releases.
class UpdateTile extends StatefulWidget {
  const UpdateTile({super.key});

  static bool get supported => NativeBridge.isAndroid;

  @override
  State<UpdateTile> createState() => _UpdateTileState();
}

class _UpdateTileState extends State<UpdateTile> {
  final _update = AppUpdate.instance;

  @override
  void initState() {
    super.initState();
    _update.loadInstalled();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: _update,
        builder: (context, _) {
          final c = AppColors.of(context);
          final u = _update;
          final now = u.installed == null ? 'Gets the newest version from GitHub' : 'You have build ${u.installed}';
          return SettingBlock(
            icon: Icons.system_update_rounded,
            title: u.state == UpdateState.ready ? 'Install build ${u.newBuild}' : 'Update app',
            subtitle: u.error ??
                switch (u.state) {
                  UpdateState.checking => 'Checking for a new build…',
                  UpdateState.upToDate => 'Build ${u.installed} is the newest',
                  UpdateState.downloading => 'Downloading build ${u.newBuild} · ${(u.progress * 100).round()}%',
                  UpdateState.ready => 'Downloaded. Tap to install; your progress is kept.',
                  _ => now,
                },
            trailing: u.busy
                ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                : Icon(u.state == UpdateState.upToDate ? Icons.check_rounded : Icons.download_rounded, size: 22, color: c.warmText),
            onTap: u.busy ? null : u.run,
            child: u.state == UpdateState.downloading ? LinearProgressIndicator(value: u.progress, minHeight: 4) : null,
          );
        },
      );
}
