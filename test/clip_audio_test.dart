import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:gate_study/services/natural_voice/clip_audio.dart';

void main() {
  test('silence at the ends is replaced by one even pause', () {
    const rate = 1000;
    final speech = List.filled(500, 0.5);
    final raw = Float32List.fromList([...List.filled(300, 0.0), ...speech, ...List.filled(400, 0.001)]);
    final clip = tidyClip(raw, rate, pause: 0.25);
    expect(clip.length, 20 + 500 + 20 + 250);
    expect(clip[20], 0.5);
    expect(clip.last, 0);
  });

  test('an all-silent clip is left alone', () {
    expect(tidyClip(Float32List(100), 1000).length, 100);
  });
}
