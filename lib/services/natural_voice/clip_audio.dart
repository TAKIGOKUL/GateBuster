import 'dart:typed_data';

/// Cuts the silence a voice leaves at both ends of a sentence and adds one
/// even [pause] (seconds) after it, so sentences follow each other naturally.
Float32List tidyClip(Float32List samples, int sampleRate, {double pause = 0.25, double quiet = 0.01}) {
  var start = 0, end = samples.length;
  while (start < end && samples[start].abs() < quiet) {
    start++;
  }
  while (end > start && samples[end - 1].abs() < quiet) {
    end--;
  }
  if (start == end) return samples; // silent throughout: leave it alone
  final edge = sampleRate ~/ 50; // keep 20 ms so soft sounds aren't clipped
  start = start > edge ? start - edge : 0;
  end = end + edge < samples.length ? end + edge : samples.length;
  return Float32List(end - start + (pause * sampleRate).round())..setRange(0, end - start, samples, start);
}
