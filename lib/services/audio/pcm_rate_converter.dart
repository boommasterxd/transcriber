import 'dart:typed_data';

/// Mono PCM16. Keep the fractional source position across chunks so neither
/// packet boundaries nor an odd number of samples cause clock drift.
final class PcmRateConverter {
  PcmRateConverter(this.input, this.output);
  final int input;
  final int output;
  int _phase = 0;
  int? _previous;

  Uint8List convert(Uint8List pcm) {
    if (input == output) return pcm;
    if (pcm.length.isOdd) throw const FormatException('Incomplete PCM sample');
    final src = ByteData.sublistView(pcm);
    final dest = ByteData(2 * ((pcm.length ~/ 2 * output + _phase) ~/ input));
    var offset = 0;
    for (var i = 0; i < src.lengthInBytes; i += 2) {
      final current = src.getInt16(i, Endian.little);
      final previous = _previous ?? current;
      _phase += output;
      while (_phase >= input) {
        _phase -= input;
        final sample = current + ((previous - current) * _phase ~/ output);
        dest.setInt16(offset, sample, Endian.little);
        offset += 2;
      }
      _previous = current;
    }
    return dest.buffer.asUint8List();
  }
}
