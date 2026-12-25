import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:gate_study/theme.dart';
import 'package:gate_study/ui.dart';

/// WCAG 2 relative luminance of an opaque colour.
double _luminance(Color c) {
  double ch(double v) => v <= 0.03928 ? v / 12.92 : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
  return 0.2126 * ch(c.r) + 0.7152 * ch(c.g) + 0.0722 * ch(c.b);
}

double contrast(Color a, Color b) {
  final la = _luminance(a), lb = _luminance(b);
  final hi = math.max(la, lb), lo = math.min(la, lb);
  return (hi + 0.05) / (lo + 0.05);
}

void main() {
  group('WCAG AA (4.5:1) for text pairs', () {
    final pairs = <String, (Color, Color)>{
      // Light "Sandal"
      'ink on paper': (Palette.ink, Palette.paper),
      'secondary ink on paper': (Palette.inkSoft, Palette.paper),
      'secondary ink on raised card': (Palette.inkSoft, Palette.paperRaised),
      'secondary ink on sunken track': (Palette.inkSoft, Palette.paperSunken),
      'brown on paper': (Palette.brown, Palette.paper),
      'brown on raised (selected pill)': (Palette.brown, Palette.paperRaised),
      'accent text on paper': (Palette.accentText, Palette.paper),
      'cool accent text on paper': (Palette.blue, Palette.paper),
      'success sage on paper': (Palette.sage, Palette.paper),
      'wrong rust on paper': (Palette.rust, Palette.paper),
      'paper on brown (filled button)': (Palette.paper, Palette.brown),
      // Dark "Espresso" (checked against both ends of the gradient)
      'body on espresso top': (Palette.darkInk, Palette.espressoTop),
      'body on espresso bottom': (Palette.darkInk, Palette.espressoBottom),
      'secondary on espresso top': (Palette.darkInkSoft, Palette.espressoTop),
      'secondary on espresso bottom': (Palette.darkInkSoft, Palette.espressoBottom),
      'secondary on frosted surface': (Palette.darkInkSoft, Palette.espressoSurface),
      'coral on espresso': (Palette.darkCoral, Palette.espresso),
      'teal on espresso': (Palette.teal, Palette.espresso),
      'gold hero on espresso': (Palette.gold, Palette.espresso),
      'sage on espresso': (Palette.darkSage, Palette.espresso),
      'rust on espresso': (Palette.darkRust, Palette.espresso),
      'dark text on gold (filled button)': (const Color(0xFF1F1A15), Palette.gold),
    };
    pairs.forEach((name, p) {
      test(name, () {
        final r = contrast(p.$1, p.$2);
        expect(r, greaterThanOrEqualTo(4.5), reason: '$name is ${r.toStringAsFixed(2)}:1');
      });
    });
  });

  group('every palette passes WCAG AA', () {
    for (final pal in AppPalette.all) {
      for (final b in Brightness.values) {
        final t = pal.tones(b);
        final pairs = <String, (Color, Color)>{
          'text on bg': (t.text, t.bg),
          'text on top of gradient': (t.text, t.bgTop),
          'muted on bg': (t.muted, t.bg),
          'muted on surface': (t.muted, t.surface),
          'muted on sunken': (t.muted, t.sunken),
          'warm text on bg': (t.warmText, t.bg),
          'warm text on surface': (t.warmText, t.surface),
          'cool on surface': (t.cool, t.surface),
          'correct on surface': (t.correct, t.surface),
          'wrong on surface': (t.wrong, t.surface),
          'primary on surface': (t.primary, t.surface),
          'on-primary on primary': (t.onPrimary, t.primary),
          'hero on bg': (t.hero, t.bg),
        };
        pairs.forEach((name, p) {
          test('${pal.name} ${b.name}: $name', () {
            final r = contrast(p.$1, p.$2);
            expect(r, greaterThanOrEqualTo(4.5), reason: '${pal.name} ${b.name} $name is ${r.toStringAsFixed(2)}:1');
          });
        });
        test('${pal.name} ${b.name}: amber on surface (3:1, icons and rings)', () {
          expect(contrast(t.amber, t.surface), greaterThanOrEqualTo(3.0));
        });
      }
    }
  });

  test('theme text roles use the checked colours', () {
    final light = buildTheme(Brightness.light);
    final dark = buildTheme(Brightness.dark);
    // The default palette is Ember glow.
    expect(light.extension<AppColors>()!.muted, AppPalette.ember.light.muted);
    expect(dark.extension<AppColors>()!.muted, AppPalette.ember.dark.muted);
    expect(light.colorScheme.onSurface, AppPalette.ember.light.text);
    expect(dark.colorScheme.onSurface, AppPalette.ember.dark.text);
  });
}
