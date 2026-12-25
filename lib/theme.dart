import 'ui.dart';

/// Zen-browser palette (zen-browser/www src/styles/global.css): sandal paper,
/// dark ink, terracotta/coral and zen blue. Light theme "Sandal", dark theme
/// "Espresso". Text pairs are checked for WCAG AA in test/contrast_test.dart.
class Palette {
  // ---------------------------------------------------------- light "Sandal"
  static const paper = Color(0xFFFBF8F1); // background (Zen paper)
  static const paperRaised = Color(0xFFFFFFFF); // cards, sheets
  static const paperSunken = Color(0xFFF1ECE1); // tracks, inputs
  static const paperTop = Color(0xFFFFFDF8); // background gradient start
  static const ink = Color(0xFF1C1915); // Zen dark
  static const inkSoft = Color(0xFF5F574D); // secondary text
  static const brown = Color(0xFF5E4130); // accents, selected pills
  static const terracotta = Color(0xFFEA7350); // Zen theme colour (fills only)
  static const coral = Color(0xFFF76F53); // Zen coral (fills only)
  static const accentText = Color(0xFFB4432A); // warm accent as text
  static const blue = Color(0xFF3A5BC7); // cool accent as text
  static const blueFill = Color(0xFF6287F5); // Zen blue (fills, chart line)
  static const sage = Color(0xFF356E4F); // success
  static const rust = Color(0xFFB3473A); // wrong answers
  static const amber = Color(0xFFB57C24); // over time
  /// 12-14 % ink over paper, kept opaque so `withValues(alpha:)` stays sane.
  static const hairline = Color(0xFFEAE4D8);

  // ------------------------------------------------------- dark "Espresso"
  static const espressoTop = Color(0xFF221A14); // gradient, top-left
  static const espressoBottom = Color(0xFF131210); // gradient, bottom-right
  static const espresso = Color(0xFF171410); // solid background (pushed pages)
  static const espressoSurface = Color(0xFF241F1A); // ~5 % white, opaque
  static const espressoSunken = Color(0xFF2E2823);
  static const darkInk = Color(0xFFF6F1E7);
  static const darkInkSoft = Color(0xFFC0B8AA);
  static const darkCoral = Color(0xFFFF8F70);
  static const darkTerracotta = Color(0xFFE08A70);
  static const teal = Color(0xFF8FD3C4);
  static const periwinkle = Color(0xFF8FA8F8);
  static const gold = Color(0xFFE6BF96); // serif hero numbers
  static const darkSage = Color(0xFF8CC7A1);
  static const darkRust = Color(0xFFEB9A8A);
  static const darkAmber = Color(0xFFE9C083);
  static const darkHairline = Color(0xFF342D27);
}

/// Every colour role the app uses, for one brightness of one palette.
class Tones {
  final Color bg, bgTop, bgBottom, surface, surfaceLow, sunken, text, muted, hairline;
  final Color primary, onPrimary, warm, warmText, cool, coolFill, correct, wrong, amber, hero, codeBg, glass;
  /// Fill for tracks and segmented controls (may be translucent in dark).
  final Color sunkenFill;
  const Tones({
    required this.bg,
    required this.bgTop,
    required this.bgBottom,
    required this.surface,
    required this.surfaceLow,
    required this.sunken,
    required this.text,
    required this.muted,
    required this.hairline,
    required this.primary,
    required this.onPrimary,
    required this.warm,
    required this.warmText,
    required this.cool,
    required this.coolFill,
    required this.correct,
    required this.wrong,
    required this.amber,
    required this.hero,
    required this.codeBg,
    required this.glass,
    required this.sunkenFill,
  });
}

/// A colour theme with a light and a dark version. Text pairs in every
/// palette are checked for WCAG AA in test/contrast_test.dart.
class AppPalette {
  final String id;
  final String name;
  final String blurb;
  final Tones light;
  final Tones dark;
  const AppPalette(this.id, this.name, this.blurb, {required this.light, required this.dark});

  Tones tones(Brightness b) => b == Brightness.dark ? dark : light;

  static AppPalette byId(String? id) => all.firstWhere((p) => p.id == id, orElse: () => ember);

  static const all = [ember, zen, neutral, sage, ink];

  /// Near-black with glowing ember-orange and violet cards.
  static const ember = AppPalette(
    'ember',
    'Ember glow',
    'Deep black with glowing orange and violet cards',
    light: Tones(
      bg: Color(0xFFF6F4F1),
      bgTop: Color(0xFFFBFAF8),
      bgBottom: Color(0xFFF1EEEA),
      surface: Color(0xFFFFFFFF),
      surfaceLow: Color(0xFFFAF8F6),
      sunken: Color(0xFFECE8E3),
      text: Color(0xFF17140F),
      muted: Color(0xFF5A554F),
      hairline: Color(0xFFE4DFD8),
      primary: Color(0xFF17140F),
      onPrimary: Color(0xFFFFFFFF),
      warm: Color(0xFFE8581C),
      warmText: Color(0xFFB33F0C),
      cool: Color(0xFF8B2FD9),
      coolFill: Color(0xFFA855F7),
      correct: Color(0xFF15803D),
      wrong: Color(0xFFB91C1C),
      amber: Color(0xFFB45309),
      hero: Color(0xFF17140F),
      codeBg: Color(0xFFF3F0EC),
      glass: Color(0xE6FFFFFF),
      sunkenFill: Color(0xFFECE8E3),
    ),
    dark: Tones(
      bg: Color(0xFF0A0A0B),
      bgTop: Color(0xFF101011),
      bgBottom: Color(0xFF070708),
      surface: Color(0xFF161618),
      surfaceLow: Color(0xFF121214),
      sunken: Color(0xFF222225),
      text: Color(0xFFF5F5F4),
      muted: Color(0xFFA8A8AE),
      hairline: Color(0xFF27272B),
      primary: Color(0xFFF5F5F4),
      onPrimary: Color(0xFF0A0A0B),
      warm: Color(0xFFFF7A3D),
      warmText: Color(0xFFFFA47A),
      cool: Color(0xFFD9A2F5),
      coolFill: Color(0xFFB06AD6),
      correct: Color(0xFF86EFAC),
      wrong: Color(0xFFFCA5A5),
      amber: Color(0xFFFCD34D),
      hero: Color(0xFFF5F5F4),
      codeBg: Color(0xFF141416),
      glass: Color(0x14FFFFFF),
      sunkenFill: Color(0x14FFFFFF),
    ),
  );

  /// Zen browser's own sandal paper, dark ink and terracotta.
  static const zen = AppPalette(
    'zen',
    'Zen sandal',
    'Warm sandal paper with terracotta',
    light: Tones(
      bg: Palette.paper,
      bgTop: Palette.paperTop,
      bgBottom: Color(0xFFF7F2E8),
      surface: Palette.paperRaised,
      surfaceLow: Color(0xFFF8F4EC),
      sunken: Palette.paperSunken,
      text: Palette.ink,
      muted: Palette.inkSoft,
      hairline: Palette.hairline,
      primary: Palette.brown,
      onPrimary: Palette.paper,
      warm: Palette.terracotta,
      warmText: Palette.accentText,
      cool: Palette.blue,
      coolFill: Palette.blueFill,
      correct: Palette.sage,
      wrong: Palette.rust,
      amber: Palette.amber,
      hero: Palette.ink,
      codeBg: Color(0xFFF5F0E6),
      glass: Color(0xE6FFFFFF),
      sunkenFill: Palette.paperSunken,
    ),
    dark: Tones(
      bg: Palette.espresso,
      bgTop: Palette.espressoTop,
      bgBottom: Palette.espressoBottom,
      surface: Palette.espressoSurface,
      surfaceLow: Color(0xFF1E1A16),
      sunken: Palette.espressoSunken,
      text: Palette.darkInk,
      muted: Palette.darkInkSoft,
      hairline: Palette.darkHairline,
      primary: Palette.gold,
      onPrimary: Color(0xFF1F1A15),
      warm: Palette.darkCoral,
      warmText: Palette.darkCoral,
      cool: Palette.teal,
      coolFill: Palette.teal,
      correct: Palette.darkSage,
      wrong: Palette.darkRust,
      amber: Palette.darkAmber,
      hero: Palette.gold,
      codeBg: Color(0xFF221D19),
      glass: Color(0x0DFFFFFF),
      sunkenFill: Color(0x14FFFFFF),
    ),
  );

  /// Clean white and grey with one orange accent.
  static const neutral = AppPalette(
    'neutral',
    'Clean neutral',
    'White and soft grey, one orange accent',
    light: Tones(
      bg: Color(0xFFF7F7F8),
      bgTop: Color(0xFFFCFCFD),
      bgBottom: Color(0xFFF3F3F5),
      surface: Color(0xFFFFFFFF),
      surfaceLow: Color(0xFFF9F9FA),
      sunken: Color(0xFFEDEDF0),
      text: Color(0xFF18181B),
      muted: Color(0xFF55555E),
      hairline: Color(0xFFE3E3E8),
      primary: Color(0xFF18181B),
      onPrimary: Color(0xFFFFFFFF),
      warm: Color(0xFFF97316),
      warmText: Color(0xFFC2410C),
      cool: Color(0xFF2563EB),
      coolFill: Color(0xFF3B82F6),
      correct: Color(0xFF15803D),
      wrong: Color(0xFFB91C1C),
      amber: Color(0xFFB45309),
      hero: Color(0xFF18181B),
      codeBg: Color(0xFFF4F4F5),
      glass: Color(0xE6FFFFFF),
      sunkenFill: Color(0xFFEDEDF0),
    ),
    dark: Tones(
      bg: Color(0xFF111113),
      bgTop: Color(0xFF17171A),
      bgBottom: Color(0xFF0E0E10),
      surface: Color(0xFF1C1C1F),
      surfaceLow: Color(0xFF161618),
      sunken: Color(0xFF27272B),
      text: Color(0xFFF4F4F5),
      muted: Color(0xFFA9A9B2),
      hairline: Color(0xFF2E2E33),
      primary: Color(0xFFF4F4F5),
      onPrimary: Color(0xFF111113),
      warm: Color(0xFFFB923C),
      warmText: Color(0xFFFDBA74),
      cool: Color(0xFF93C5FD),
      coolFill: Color(0xFF60A5FA),
      correct: Color(0xFF86EFAC),
      wrong: Color(0xFFFCA5A5),
      amber: Color(0xFFFCD34D),
      hero: Color(0xFFF4F4F5),
      codeBg: Color(0xFF1A1A1D),
      glass: Color(0x0DFFFFFF),
      sunkenFill: Color(0x14FFFFFF),
    ),
  );

  /// Soft cool sage and teal.
  static const sage = AppPalette(
    'sage',
    'Soft sage',
    'Cool sage green with teal',
    light: Tones(
      bg: Color(0xFFF4F7F4),
      bgTop: Color(0xFFF9FBF9),
      bgBottom: Color(0xFFEEF3EF),
      surface: Color(0xFFFFFFFF),
      surfaceLow: Color(0xFFF7FAF7),
      sunken: Color(0xFFE6EDE7),
      text: Color(0xFF16201B),
      muted: Color(0xFF4A5A51),
      hairline: Color(0xFFDAE3DB),
      primary: Color(0xFF24564A),
      onPrimary: Color(0xFFFFFFFF),
      warm: Color(0xFF2E9A86),
      warmText: Color(0xFF1C6A5C),
      cool: Color(0xFF3A5BA0),
      coolFill: Color(0xFF6E8FD8),
      correct: Color(0xFF2B7A4B),
      wrong: Color(0xFFB0463A),
      amber: Color(0xFF9A6410),
      hero: Color(0xFF16201B),
      codeBg: Color(0xFFEFF4F0),
      glass: Color(0xE6FFFFFF),
      sunkenFill: Color(0xFFE6EDE7),
    ),
    dark: Tones(
      bg: Color(0xFF111714),
      bgTop: Color(0xFF16201C),
      bgBottom: Color(0xFF0D1210),
      surface: Color(0xFF1A2320),
      surfaceLow: Color(0xFF151C19),
      sunken: Color(0xFF24302B),
      text: Color(0xFFEDF3EF),
      muted: Color(0xFFA7B7AE),
      hairline: Color(0xFF2A3530),
      primary: Color(0xFF9DD6C6),
      onPrimary: Color(0xFF0F201B),
      warm: Color(0xFF7CCBB7),
      warmText: Color(0xFF8ED8C4),
      cool: Color(0xFFA3BAF3),
      coolFill: Color(0xFF8FA8F0),
      correct: Color(0xFF8DD0A6),
      wrong: Color(0xFFEFA093),
      amber: Color(0xFFE8C27F),
      hero: Color(0xFFCDEBE1),
      codeBg: Color(0xFF17201C),
      glass: Color(0x0DFFFFFF),
      sunkenFill: Color(0x14FFFFFF),
    ),
  );

  /// Crisp black on white, highest contrast.
  static const ink = AppPalette(
    'ink',
    'Paper and ink',
    'Crisp black on white with a blue accent',
    light: Tones(
      bg: Color(0xFFFFFFFF),
      bgTop: Color(0xFFFFFFFF),
      bgBottom: Color(0xFFFAFAFA),
      surface: Color(0xFFFFFFFF),
      surfaceLow: Color(0xFFFAFAFA),
      sunken: Color(0xFFF0F0F0),
      text: Color(0xFF000000),
      muted: Color(0xFF3F3F3F),
      hairline: Color(0xFFD4D4D4),
      primary: Color(0xFF000000),
      onPrimary: Color(0xFFFFFFFF),
      warm: Color(0xFF1F55E0),
      warmText: Color(0xFF0A45C0),
      cool: Color(0xFF5B3CC4),
      coolFill: Color(0xFF7C5CE6),
      correct: Color(0xFF0D6A2E),
      wrong: Color(0xFFAE1E14),
      amber: Color(0xFF855000),
      hero: Color(0xFF000000),
      codeBg: Color(0xFFF5F5F5),
      glass: Color(0xF2FFFFFF),
      sunkenFill: Color(0xFFF0F0F0),
    ),
    dark: Tones(
      bg: Color(0xFF000000),
      bgTop: Color(0xFF0A0A0A),
      bgBottom: Color(0xFF000000),
      surface: Color(0xFF121212),
      surfaceLow: Color(0xFF0A0A0A),
      sunken: Color(0xFF1F1F1F),
      text: Color(0xFFFFFFFF),
      muted: Color(0xFFC9C9C9),
      hairline: Color(0xFF353535),
      primary: Color(0xFFFFFFFF),
      onPrimary: Color(0xFF000000),
      warm: Color(0xFF7FAAFF),
      warmText: Color(0xFF9DBEFF),
      cool: Color(0xFFC4B5FD),
      coolFill: Color(0xFFA78BFA),
      correct: Color(0xFF7FE3A1),
      wrong: Color(0xFFFF9D93),
      amber: Color(0xFFFFD47E),
      hero: Color(0xFFFFFFFF),
      codeBg: Color(0xFF141414),
      glass: Color(0x14FFFFFF),
      sunkenFill: Color(0x1AFFFFFF),
    ),
  );
}

/// Extra colours that do not fit ColorScheme roles.
class AppColors extends ThemeExtension<AppColors> {
  /// Secondary text (≥ 4.5:1 on the background).
  final Color muted;
  final Color correct;
  final Color wrong;
  final Color codeBg;
  /// Success / done.
  final Color sage;
  /// Cool accent (blue in light, teal in dark): charts, review, info.
  final Color cool;
  /// Warm accent for text (terracotta that passes AA).
  final Color warmText;
  /// Warm fill (terracotta / coral) for progress lines and dots.
  final Color warm;
  /// Colour of the big serif numerals.
  final Color hero;
  /// Hairline borders and dividers.
  final Color hairline;
  /// Translucent card fill.
  final Color glass;
  /// Sunken fill for tracks and segmented controls.
  final Color sunken;
  /// Over-time warnings and the countdown ring.
  final Color amber;
  /// Line colour for charts.
  final Color chartLine;
  /// Selected text in nav and toggles (light: primary; dark: text).
  final Color selected;
  /// Opaque sunken tint for open accordion bodies.
  final Color tint;
  final Color bgTop;
  final Color bgBottom;

  const AppColors({
    required this.muted,
    required this.correct,
    required this.wrong,
    required this.codeBg,
    required this.sage,
    required this.cool,
    required this.warmText,
    required this.warm,
    required this.hero,
    required this.hairline,
    required this.glass,
    required this.sunken,
    required this.amber,
    required this.chartLine,
    required this.selected,
    required this.tint,
    required this.bgTop,
    required this.bgBottom,
  });

  factory AppColors.fromTones(Tones t, Brightness b) => AppColors(
        muted: t.muted,
        correct: t.correct,
        wrong: t.wrong,
        codeBg: t.codeBg,
        sage: t.correct,
        cool: t.cool,
        warmText: t.warmText,
        warm: t.warm,
        hero: t.hero,
        hairline: t.hairline,
        glass: t.glass,
        sunken: t.sunkenFill,
        amber: t.amber,
        chartLine: t.coolFill,
        selected: b == Brightness.dark ? t.text : t.primary,
        tint: b == Brightness.dark ? Colors.white.withValues(alpha: 0.025) : t.sunken.withValues(alpha: 0.45),
        bgTop: t.bgTop,
        bgBottom: t.bgBottom,
      );

  @override
  AppColors copyWith({Color? muted}) => AppColors(
        muted: muted ?? this.muted,
        correct: correct,
        wrong: wrong,
        codeBg: codeBg,
        sage: sage,
        cool: cool,
        warmText: warmText,
        warm: warm,
        hero: hero,
        hairline: hairline,
        glass: glass,
        sunken: sunken,
        amber: amber,
        chartLine: chartLine,
        selected: selected,
        tint: tint,
        bgTop: bgTop,
        bgBottom: bgBottom,
      );

  @override
  AppColors lerp(AppColors? other, double t) {
    if (other == null) return this;
    Color l(Color a, Color b) => Color.lerp(a, b, t)!;
    return AppColors(
      muted: l(muted, other.muted),
      correct: l(correct, other.correct),
      wrong: l(wrong, other.wrong),
      codeBg: l(codeBg, other.codeBg),
      sage: l(sage, other.sage),
      cool: l(cool, other.cool),
      warmText: l(warmText, other.warmText),
      warm: l(warm, other.warm),
      hero: l(hero, other.hero),
      hairline: l(hairline, other.hairline),
      glass: l(glass, other.glass),
      sunken: l(sunken, other.sunken),
      amber: l(amber, other.amber),
      chartLine: l(chartLine, other.chartLine),
      selected: l(selected, other.selected),
      tint: l(tint, other.tint),
      bgTop: l(bgTop, other.bgTop),
      bgBottom: l(bgBottom, other.bgBottom),
    );
  }

  static AppColors of(BuildContext context) => Theme.of(context).extension<AppColors>() ?? light;

  static final light = AppColors.fromTones(AppPalette.ember.light, Brightness.light);
  static final dark = AppColors.fromTones(AppPalette.ember.dark, Brightness.dark);
}

const monoFont = 'DejaVuSansMono';
const sansFont = 'Inter';
const serifFont = 'InstrumentSerif';

/// Fallbacks so maths symbols (₂, ∑, →, ≤) never show as boxes offline.
const fontFallback = ['NotoSansMath', 'DejaVuSansMono'];

/// Condensed serif used for hero numerals and big titles.
/// One type family everywhere for a neat, structured look: display sizes
/// map to Inter semibold at a calmer scale (the old serif ran large).
TextStyle serif(double size, {Color? color, bool italic = false, double height = 1.05}) {
  final s = italic ? size * 0.82 : (size <= 22 ? size * 0.9 : size * 0.76);
  return TextStyle(
    fontFamily: sansFont,
    fontFamilyFallback: fontFallback,
    fontSize: s,
    height: italic ? 1.45 : (height < 1.15 ? 1.18 : height),
    fontWeight: italic ? FontWeight.w500 : FontWeight.w600,
    fontStyle: FontStyle.normal,
    letterSpacing: s >= 24 ? -0.6 : -0.2,
    color: color,
  );
}

/// Shapes shared by the design language: sharp yet soft.
/// Corner sizes. Shapes are soft squircles (superellipse corners), never
/// full pills, following the Learning Platform reference.
class Radii {
  static const card = 22.0;
  static const control = 14.0;
  /// Small tags and chips.
  static const tag = 9.0;
  /// Bars such as the bottom navigation (was a full pill).
  static const pill = 18.0;
}

/// A squircle outline with [radius] corners.
RoundedSuperellipseBorder squircle(double radius, {BorderSide side = BorderSide.none}) =>
    RoundedSuperellipseBorder(borderRadius: BorderRadius.circular(radius), side: side);

/// Soft page background used behind the main tabs.
Gradient pageGradient(BuildContext context) {
  final c = AppColors.of(context);
  final bg = Theme.of(context).scaffoldBackgroundColor;
  return LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [c.bgTop, bg, c.bgBottom],
    stops: const [0, 0.5, 1],
  );
}

ThemeData buildTheme(Brightness b, [AppPalette palette = AppPalette.ember]) {
  final dark = b == Brightness.dark;
  final t = palette.tones(b);
  final ext = AppColors.fromTones(t, b);
  final bg = t.bg;
  final surface = t.surface;
  final sunken = t.sunken;
  final text = t.text;
  final muted = ext.muted;
  final outline = ext.hairline;
  final primary = t.primary;
  final onPrimary = t.onPrimary;
  final warm = t.warm;

  Color tint(Color c, double a) => Color.alphaBlend(c.withValues(alpha: a), surface);

  final scheme = ColorScheme(
    brightness: b,
    primary: primary,
    onPrimary: onPrimary,
    primaryContainer: tint(warm, dark ? 0.16 : 0.14),
    onPrimaryContainer: text,
    secondary: ext.cool,
    onSecondary: dark ? const Color(0xFF10201C) : Colors.white,
    secondaryContainer: tint(t.coolFill, dark ? 0.14 : 0.12),
    onSecondaryContainer: text,
    tertiary: ext.warmText,
    onTertiary: dark ? const Color(0xFF2A130C) : Colors.white,
    tertiaryContainer: tint(warm, dark ? 0.20 : 0.18),
    onTertiaryContainer: text,
    error: ext.wrong,
    onError: dark ? const Color(0xFF2A130C) : Colors.white,
    errorContainer: tint(ext.wrong, 0.16),
    onErrorContainer: text,
    surface: surface,
    onSurface: text,
    onSurfaceVariant: muted,
    surfaceContainerLowest: surface,
    surfaceContainerLow: t.surfaceLow,
    surfaceContainer: sunken,
    surfaceContainerHigh: sunken,
    surfaceContainerHighest: sunken,
    outline: outline,
    outlineVariant: outline,
    shadow: Colors.black,
    inverseSurface: text,
    onInverseSurface: bg,
    inversePrimary: warm,
  );

  final controlShape = squircle(Radii.control);
  final pillShape = squircle(Radii.tag + 1);
  final hair = BorderSide(color: outline);

  final base = ThemeData(
    useMaterial3: true,
    brightness: b,
    colorScheme: scheme,
    scaffoldBackgroundColor: bg,
    canvasColor: bg,
    dividerColor: outline,
    fontFamily: sansFont,
    fontFamilyFallback: fontFallback,
    splashFactory: InkSparkle.splashFactory,
    visualDensity: VisualDensity.standard,
  );

  // base.textTheme carries no sizes until MaterialApp localizes it, so merge
  // the M3 sizes in here; component styles below rely on them.
  final tt0 = Typography.englishLike2021
      .merge(base.textTheme)
      .apply(bodyColor: text, displayColor: text, fontFamily: sansFont, fontFamilyFallback: fontFallback);
  final tt = tt0.copyWith(
    displayLarge: serif(64, color: text),
    displayMedium: serif(52, color: text),
    displaySmall: serif(42, color: text),
    headlineLarge: serif(36, color: text, height: 1.1),
    headlineMedium: serif(32, color: text, height: 1.1),
    headlineSmall: serif(28, color: text, height: 1.12),
    titleLarge: serif(25, color: text, height: 1.15),
    titleMedium: tt0.titleMedium?.copyWith(fontSize: 15.5, fontWeight: FontWeight.w600, letterSpacing: -0.1, height: 1.35),
    titleSmall: tt0.titleSmall?.copyWith(fontSize: 14, fontWeight: FontWeight.w600, letterSpacing: 0, height: 1.35),
    bodyLarge: tt0.bodyLarge?.copyWith(fontSize: 17, height: 1.6, letterSpacing: 0),
    bodyMedium: tt0.bodyMedium?.copyWith(fontSize: 15, height: 1.5, letterSpacing: 0),
    bodySmall: tt0.bodySmall?.copyWith(fontSize: 13, height: 1.45, color: muted, letterSpacing: 0),
    labelLarge: tt0.labelLarge?.copyWith(fontSize: 14, fontWeight: FontWeight.w500, letterSpacing: 0),
    labelMedium: tt0.labelMedium?.copyWith(fontSize: 12.5, fontWeight: FontWeight.w500, letterSpacing: 0.1),
    labelSmall: tt0.labelSmall?.copyWith(fontSize: 11.5, fontWeight: FontWeight.w500, letterSpacing: 0.3),
  );

  return base.copyWith(
    textTheme: tt,
    primaryTextTheme: tt,
    appBarTheme: AppBarTheme(
      backgroundColor: bg,
      foregroundColor: text,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      toolbarHeight: 60,
      iconTheme: IconThemeData(color: text, size: 22),
      actionsIconTheme: IconThemeData(color: text, size: 22),
      titleTextStyle: serif(27, color: text, height: 1.1),
    ),
    iconTheme: IconThemeData(color: text, size: 22),
    cardTheme: CardThemeData(
      color: surface,
      surfaceTintColor: Colors.transparent,
      shadowColor: Colors.transparent,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: squircle(Radii.card, side: hair),
    ),
    dividerTheme: DividerThemeData(color: outline, thickness: 1, space: 1),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: surface,
      surfaceTintColor: Colors.transparent,
      indicatorColor: scheme.primaryContainer,
      elevation: 0,
      height: 64,
      labelTextStyle: WidgetStatePropertyAll(tt.labelMedium?.copyWith(color: muted)),
    ),
    navigationRailTheme: NavigationRailThemeData(
      backgroundColor: Colors.transparent,
      indicatorColor: scheme.primaryContainer,
      selectedLabelTextStyle: tt.labelMedium?.copyWith(color: text, fontWeight: FontWeight.w600),
      unselectedLabelTextStyle: tt.labelMedium?.copyWith(color: muted),
      selectedIconTheme: IconThemeData(color: text),
      unselectedIconTheme: IconThemeData(color: muted),
    ),
    chipTheme: base.chipTheme.copyWith(
      shape: pillShape,
      side: hair,
      backgroundColor: Colors.transparent,
      selectedColor: dark ? Colors.white.withValues(alpha: 0.10) : surface,
      checkmarkColor: primary,
      labelStyle: tt.labelLarge?.copyWith(color: text),
      secondaryLabelStyle: tt.labelLarge?.copyWith(color: ext.selected, fontWeight: FontWeight.w600),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      elevation: 0,
      pressElevation: 0,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        shape: controlShape,
        elevation: 0,
        minimumSize: const Size(48, 46),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
        textStyle: tt.labelLarge?.copyWith(fontWeight: FontWeight.w600, fontSize: 14.5),
      ),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        shape: controlShape,
        elevation: 0,
        backgroundColor: surface,
        foregroundColor: text,
        side: hair,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        shape: controlShape,
        side: hair,
        foregroundColor: text,
        minimumSize: const Size(48, 46),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
        textStyle: tt.labelLarge?.copyWith(fontWeight: FontWeight.w500, fontSize: 14.5),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        shape: controlShape,
        foregroundColor: ext.warmText,
        textStyle: tt.labelLarge?.copyWith(fontWeight: FontWeight.w600),
      ),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(iconSize: 21, foregroundColor: text),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(
        shape: WidgetStatePropertyAll(controlShape),
        side: WidgetStatePropertyAll(hair),
        backgroundColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? (dark ? Colors.white.withValues(alpha: 0.10) : surface) : Colors.transparent,
        ),
        foregroundColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? ext.selected : muted,
        ),
        textStyle: WidgetStateProperty.resolveWith(
          (s) => tt.labelLarge?.copyWith(fontWeight: s.contains(WidgetState.selected) ? FontWeight.w600 : FontWeight.w500),
        ),
        visualDensity: VisualDensity.compact,
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: dark ? Colors.white.withValues(alpha: 0.04) : surface,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(Radii.control), borderSide: hair),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(Radii.control), borderSide: hair),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(Radii.control),
        borderSide: BorderSide(color: warm, width: 1.4),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
    ),
    sliderTheme: SliderThemeData(
      activeTrackColor: warm,
      inactiveTrackColor: sunken,
      thumbColor: warm,
      trackHeight: 3,
      thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 8, elevation: 0, pressedElevation: 0),
      overlayShape: const RoundSliderOverlayShape(overlayRadius: 18),
      overlayColor: warm.withValues(alpha: 0.12),
      tickMarkShape: SliderTickMarkShape.noTickMark,
      valueIndicatorColor: text,
      valueIndicatorTextStyle: TextStyle(color: bg),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? onPrimary : muted),
      trackColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? primary : sunken),
      trackOutlineColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? primary : outline),
    ),
    checkboxTheme: CheckboxThemeData(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
      side: BorderSide(color: muted, width: 1.4),
    ),
    expansionTileTheme: ExpansionTileThemeData(
      shape: squircle(Radii.card),
      collapsedShape: squircle(Radii.card),
      iconColor: muted,
      collapsedIconColor: muted,
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: surface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      shape: squircle(Radii.card, side: hair),
      titleTextStyle: serif(26, color: text),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: surface,
      surfaceTintColor: Colors.transparent,
      elevation: 2,
      shadowColor: Colors.black.withValues(alpha: 0.25),
      shape: squircle(Radii.card, side: hair),
      textStyle: tt.bodyMedium,
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: surface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      showDragHandle: true,
      dragHandleColor: outline,
      shape: RoundedRectangleBorder(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(Radii.card)),
        side: hair,
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      shape: controlShape,
      elevation: 0,
      backgroundColor: text,
      contentTextStyle: tt.bodyMedium?.copyWith(color: bg),
    ),
    tabBarTheme: TabBarThemeData(
      labelColor: text,
      unselectedLabelColor: muted,
      labelStyle: tt.labelLarge?.copyWith(fontWeight: FontWeight.w600),
      unselectedLabelStyle: tt.labelLarge,
      indicatorColor: warm,
      dividerColor: outline,
      dividerHeight: 1,
      indicatorSize: TabBarIndicatorSize.label,
      overlayColor: WidgetStatePropertyAll(warm.withValues(alpha: 0.06)),
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(
      color: warm,
      linearTrackColor: sunken,
      circularTrackColor: sunken,
      linearMinHeight: 3,
    ),
    listTileTheme: ListTileThemeData(
      shape: controlShape,
      iconColor: muted,
      minTileHeight: 52,
      titleTextStyle: tt.bodyLarge?.copyWith(fontSize: 15.5, height: 1.35),
      subtitleTextStyle: tt.bodySmall,
    ),
    tooltipTheme: TooltipThemeData(
      decoration: BoxDecoration(color: text, borderRadius: BorderRadius.circular(10)),
      textStyle: tt.labelMedium?.copyWith(color: bg),
    ),
    extensions: [ext],
  );
}
