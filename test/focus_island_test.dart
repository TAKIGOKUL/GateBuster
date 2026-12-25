import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gate_study/widgets/focus_overlay.dart';

void main() {
  MediaQueryData mq({double top = 0, List<ui.DisplayFeature> features = const []}) => MediaQueryData(
    size: const Size(450, 1002),
    padding: EdgeInsets.only(top: top),
    displayFeatures: features,
  );
  ui.DisplayFeature cutout(Rect r) =>
      ui.DisplayFeature(bounds: r, type: ui.DisplayFeatureType.cutout, state: ui.DisplayFeatureState.unknown);

  test('island is centred on a centre camera hole and stays inside the inset', () {
    const hole = Rect.fromLTWH(213, 14, 24, 24);
    final r = focusIslandRect(mq(top: 52, features: [cutout(hole)]));
    expect(r.center, hole.center);
    expect(r.top, greaterThanOrEqualTo(0));
    expect(r.bottom, lessThanOrEqualTo(52));
  });

  test('lopsided bounds from the Nothing Phone (2a) still centre on the lens', () {
    const dpr = 385 / 160;
    final data = MediaQueryData(
      size: const Size(1084 / dpr, 2412 / dpr),
      padding: const EdgeInsets.only(top: 126 / dpr),
      displayFeatures: [cutout(const Rect.fromLTRB(454 / dpr, 0, 540 / dpr, 126 / dpr))],
    );
    final r = focusIslandRect(data);
    expect(r.center.dx * dpr, closeTo(540.2, 3));
    expect(r.center.dy * dpr, closeTo(62.3, 2));
  });

  test('corner cameras, notches and plain screens get a centred island', () {
    for (final f in [
      <ui.DisplayFeature>[],
      [cutout(const Rect.fromLTWH(10, 10, 24, 24))],
      [cutout(const Rect.fromLTWH(125, 0, 200, 30))],
    ]) {
      final r = focusIslandRect(mq(features: f));
      expect(r.center.dx, 225);
      expect(r.top, 8);
    }
  });

  test('hours get a wider island', () {
    expect(focusIslandRect(mq(), long: true).width, greaterThan(focusIslandRect(mq()).width));
  });
}
