import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:transcriber/services/audio/wave_header.dart';

void main() {
  test('WAV metadata is never counted or sent as recorded samples', () {
    const hour = Duration(hours: 1);
    const rate = 16000;
    final size = hour.inSeconds * rate * 2 + 2;
    final header = waveHeader(size, rate);
    final tagged = Uint8List.fromList([
      ...header.take(36),
      ...'JUNK'.codeUnits,
      1,
      0,
      0,
      0,
      42,
      0,
      ...'LIST'.codeUnits,
      4,
      0,
      0,
      0,
      ...'INFO'.codeUnits,
      ...header.skip(36),
    ]);
    final length = tagged.length + size;
    final data = ByteData.sublistView(tagged);
    data.setUint32(4, length - 8, Endian.little);
    final info = pcmWaveInfo(tagged, length)!;
    expect(info.offset, tagged.length);
    expect(info.duration, greaterThan(hour));
    expect(waveDuration(Uint8List.sublistView(tagged, 0, 44), length), isNull);
    data.setUint32(tagged.length - 4, size - 2, Endian.little);
    expect(pcmWaveInfo(tagged, length), isNull);
    data.setUint32(tagged.length - 4, size, Endian.little);
    data.setUint32(40, 0xffffffff, Endian.little);
    expect(pcmWaveInfo(tagged, length), isNull);
  });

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
