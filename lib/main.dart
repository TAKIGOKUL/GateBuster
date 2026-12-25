import 'package:flutter/foundation.dart' show LicenseEntryWithLineBreaks, LicenseRegistry;
import 'package:flutter/services.dart' show rootBundle;
import 'package:shared_preferences/shared_preferences.dart';

import 'data/content_loader.dart';
import 'screens/shell.dart';
import 'services/platform_services.dart';
import 'state/app_state.dart';
import 'theme.dart';
import 'ui.dart';

/// Bundled fonts (SIL Open Font License), shown in the licence page.
void _registerFontLicenses() {
  LicenseRegistry.addLicense(() async* {
    for (final (pkg, file) in const [
      ('Inter', 'Inter-OFL.txt'),
      ('Instrument Serif', 'InstrumentSerif-OFL.txt'),
      ('Noto Sans Math', 'NotoSansMath-OFL.txt'),
    ]) {
      try {
        yield LicenseEntryWithLineBreaks([pkg], await rootBundle.loadString('assets/fonts/licenses/$file'));
      } catch (_) {}
    }
  });
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  _registerFontLicenses();
  final content = await ContentLoader.load();
  final prefs = await SharedPreferences.getInstance();
  final state = AppState(content, prefs);
  await PlatformServices.init(state, prefs); // immersive mode, focus lock, study calls
  runApp(GateStudyApp(state: state));
}

class GateStudyApp extends StatefulWidget {
  final AppState state;
  const GateStudyApp({super.key, required this.state});

  @override
  State<GateStudyApp> createState() => _GateStudyAppState();
}

class _GateStudyAppState extends State<GateStudyApp> with WidgetsBindingObserver {
  late ThemeMode _mode = widget.state.settings.themeMode;
  late String _palette = widget.state.settings.palette;
  late ThemeData _light, _dark;

  void _buildThemes() {
    final p = AppPalette.byId(_palette);
    _light = buildTheme(Brightness.light, p);
    _dark = buildTheme(Brightness.dark, p);
  }

  @override
  void initState() {
    super.initState();
    _buildThemes();
    widget.state.addListener(_onState);
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.state.removeListener(_onState);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.paused || s == AppLifecycleState.hidden || s == AppLifecycleState.detached) {
      widget.state.saveNow();
    }
  }

  void _onState() {
    // Only the theme mode and palette affect MaterialApp itself.
    final s = widget.state.settings;
    if (s.themeMode != _mode || s.palette != _palette) {
      setState(() {
        _mode = s.themeMode;
        if (s.palette != _palette) {
          _palette = s.palette;
          _buildThemes();
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AppScope(
      state: widget.state,
      child: MaterialApp(
        title: 'GATE Study',
        debugShowCheckedModeBanner: false,
        theme: _light,
        darkTheme: _dark,
        themeMode: _mode,
        navigatorKey: PlatformServices.navigatorKey,
        navigatorObservers: PlatformServices.observers,
        builder: PlatformServices.builder,
        home: const HomeShell(),
      ),
    );
  }
}
