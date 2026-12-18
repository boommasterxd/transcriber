import 'dart:math';
import 'dart:typed_data';

enum AudioActivity { silent, background, possibleSpeech }

/// Conservative endpoint detector for mono PCM16. Learn only steady,
/// low-level, unvoiced noise. Never mute samples or modify the payload.
final class SpeechActivity {
  double _floor = 0;
  int _stable = 0;

  // Excludes interruptions and level changes. A caller may only reconsider
  // tentative noise if the entire uncertain interval fits inside this run.
  int get stationarySamples => _stable;

  AudioActivity classify(Uint8List pcm, int rate) {
    if (pcm.length.isOdd) return AudioActivity.possibleSpeech;
    final data = ByteData.sublistView(pcm);
    var result = AudioActivity.silent;
    final window = rate ~/ 50 * 2;
    for (var start = 0; start < pcm.length; start += window) {
      final end = min(start + window, pcm.length);
      final activity = _window(data, start, end, rate);
      if (activity.index > result.index) result = activity;
    }
    return result;
  }

  AudioActivity _window(ByteData data, int start, int end, int rate) {
    var power = 0;
    var peak = 0;
    var crossings = 0;
    var previous = 0;
    var correlation = 0;
    for (var i = start; i < end; i += 2) {
      final value = data.getInt16(i, Endian.little);
      power += value * value;
      peak = max(peak, value.abs());
      if ((value < 0) != (previous < 0)) crossings++;
      correlation += previous * value;
      previous = value;
    }
    if (power == 0) return AudioActivity.silent;
    final count = (end - start) ~/ 2;
    final rms = sqrt(power / count);
    final stationary =
        rms <= 350 &&
        count >= rate ~/ 100 &&
        peak <= rms * 4.5 &&
        crossings >= count * 0.28 &&
        correlation.abs() < power * 0.45;
    if (stationary) {
      if ((rms - _floor).abs() > _floor * 0.22) {
        _floor = rms;
        _stable = 0;
      }
      _floor += 0.06 * (rms - _floor);
      _stable = min(rate, _stable + count);
      if (_stable >= rate ~/ 3) return AudioActivity.background;
    } else {
      _stable = 0;
    }
    return peak <= 128 && rms <= 48
        ? AudioActivity.background
        : AudioActivity.possibleSpeech;
  }
}
