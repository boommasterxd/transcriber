const minimumVoiceAmplitude = .12;

/// The outer contour reaches 40.1% of the height from center at most.
/// Leave space for the stroke at every phase, including in compact pills.
const compactVoicePeak = 1.15;

/// Visual gain only. Both meters map -45…0 dBFS to 0…1.
/// Rise immediately above the noise floor and ease into the peak at -9 dBFS.
double voiceAmplitude(double level, {double peak = 1}) {
  final t = ((level - .05) / .75).clamp(0.0, 1.0);
  final gain = t * (1.5 - .5 * t * t);
  return minimumVoiceAmplitude + (peak - minimumVoiceAmplitude) * gain;
}

Duration voiceResponse(double current, double target) =>
    Duration(milliseconds: target > current ? 65 : 155);
