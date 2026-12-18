/// Visual gain only. The microphone meter maps -45…0 dBFS to 0…1.
/// Leave a thin ribbon at the noise floor and soften loud peaks near -9 dBFS.
double voiceAmplitude(double level) {
  final t = ((level - .05) / .75).clamp(0.0, 1.0);
  return .12 + .88 * t * t * (3 - 2 * t);
}
