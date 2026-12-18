import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:transcriber/services/audio/wave_header.dart';

void main() {
  test('a fast duration cannot round down past the one-hour upload cap', () {
    const hour = Duration(hours: 1);
    const rate = 8000;
    final size = hour.inSeconds * rate * 2;
    final exact = waveHeader(size, rate);
    expect(waveDuration(exact, exact.length + size), hour);
    final extra = waveHeader(size + 2, rate);
    expect(waveDuration(extra, extra.length + size + 2), greaterThan(hour));

    // Unknown or inconsistent layouts must use the native duration reader.
    expect(waveDuration(exact, exact.length + size + 2), isNull);
    expect(waveDuration(Uint8List(20), size), isNull);
    exact[22] = 2;
    expect(waveDuration(exact, exact.length + size), isNull);
  });
}
