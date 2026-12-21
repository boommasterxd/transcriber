import 'dart:io';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import '../remote/remote_audio_limits.dart';
import '../remote/remote_cancellation.dart';
import 'recording_limits.dart';
import 'wave_header.dart';

const _header = RecordingLimits.headerBytes;

/// Input bounds apply to the WAV, output bounds to the complete FLAC file.
enum FlacTarget {
  inline(8 * 1024 * 1024, 4 * 1024 * 1024),
  multipart(maxRemoteAudioBytes, maxOpenAiTranscriptionBytes);

  const FlacTarget(this.maxInput, this.maxOutput);
  final int maxInput;
  final int maxOutput;

  int _budget(int wavBytes) {
    // Even a small saving is useful when the original cannot be uploaded.
    if (this == multipart && wavBytes > maxOutput) return maxOutput;
    return min(maxOutput, wavBytes * 88 ~/ 100);
  }
}

typedef _Pages = List<Uint8List>?;

// Keep file ownership in the worker. Cooperatively stop at a block boundary
// so that its finally clauses close the file even when cancellation races startup.
Future<_Pages> _compress(
  Future<_Pages> Function(bool Function()) encode,
  RemoteCancellation? cancellation,
) async {
  if (cancellation == null) return _runEncoder(encode, null);
  cancellation.throwIfCancelled();
  SendPort? worker;
  var cancelled = false;
  final ready = RawReceivePort((SendPort port) {
    worker = port;
    if (cancelled) port.send(null);
  });
  final remove = cancellation.listen(() {
    cancelled = true;
    worker?.send(null);
  });
  try {
    return await _runEncoder(encode, ready.sendPort);
  } finally {
    remove();
    ready.close();
  }
}

Future<_Pages> _runEncoder(
  Future<_Pages> Function(bool Function()) encode,
  SendPort? ready,
) => Isolate.run(() async {
  var cancelled = false;
  final stop = RawReceivePort((_) {
    cancelled = true;
  });
  ready?.send(stop.sendPort);
  try {
    return await encode(() => cancelled);
  } finally {
    stop.close();
  }
});

/// Optimize only finalized 16 kHz mono PCM16 files. Keep the original file
/// authoritative and fall back before sending any request.
Future<List<Uint8List>?> losslessWave(
  String path,
  int length, {
  RemoteCancellation? cancellation,
  int? sourceLength,
  FlacTarget target = FlacTarget.inline,
}) async {
  final size = sourceLength ?? length;
  if (length < 128 * 1024 ||
      length > target.maxInput ||
      length.isOdd ||
      size < length ||
      !path.toLowerCase().endsWith('.wav')) {
    return null;
  }
  try {
    return await _compress(
      (cancelled) => _encodeFile(path, length, sourceLength, target, cancelled),
      cancellation,
    );
  } on Exception {
    return null;
  }
}

Future<_Pages> _encodeFile(
  String path,
  int length,
  int? sourceLength,
  FlacTarget target,
  bool Function() cancelled,
) async {
  final file = File(path).openSync();
  try {
    final size = sourceLength ?? length;
    final prefix = file.readSync(
      sourceLength == null ? waveProbeBytes : _header,
    );
    final wave = pcmWaveInfo(prefix, size);
    if (wave == null || wave.rate != 16000 || file.lengthSync() != size) {
      return null;
    }
    // A validated live prefix must never be part of the tail upload.
    file.setPositionSync(wave.offset + size - length);
    final block = Uint8List(4096 * 2);
    return await _encode(length - wave.offset, target, cancelled, (_, bytes) {
      if (file.readIntoSync(block, 0, bytes) != bytes) return null;
      return ByteData.sublistView(block, 0, bytes);
    });
  } finally {
    file.closeSync();
  }
}

/// Snapshot only the used PCM bytes after Stop. Keep the original pages for
/// the single WAV upload if encoding is unavailable or not worthwhile.
Future<List<Uint8List>?> losslessPcm(
  Iterable<Uint8List> pages,
  int bytes, {
  RemoteCancellation? cancellation,
  FlacTarget target = FlacTarget.inline,
}) async {
  if (bytes < 256 * 1024 || bytes + _header > target.maxInput || bytes.isOdd) {
    return null;
  }
  final chunks = <Uint8List>[];
  var remaining = bytes;
  for (final page in pages) {
    if (remaining <= 0) return null;
    final count = min(page.length, remaining);
    chunks.add(Uint8List.sublistView(page, 0, count));
    remaining -= count;
  }
  if (remaining != 0) return null;
  try {
    final data = TransferableTypedData.fromList(chunks);
    return await _compress(
      (cancelled) => _encodePcm(data, target, cancelled),
      cancellation,
    );
  } on Exception {
    return null;
  }
}

Future<_Pages> _encodePcm(
  TransferableTypedData data,
  FlacTarget target,
  bool Function() cancelled,
) {
  final buffer = data.materialize();
  return _encode(
    buffer.lengthInBytes,
    target,
    cancelled,
    (offset, bytes) => buffer.asByteData(offset, bytes),
  );
}

Future<_Pages> _encode(
  int size,
  FlacTarget target,
  bool Function() cancelled,
  ByteData? Function(int, int) read,
) async {
  // Allocate only the pages that contain encoded audio. Views into the last
  // page can retain at most one partial page throughout a slow upload.
  final budget = target._budget(size + _header);
  final pages = <Uint8List>[];
  const pageSize = 64 * 1024;
  var used = 0;
  void append(Uint8List bytes) {
    var start = 0;
    while (start < bytes.length) {
      final offset = used % pageSize;
      if (offset == 0) pages.add(Uint8List(min(pageSize, budget - used)));
      final count = min(pages.last.length - offset, bytes.length - start);
      pages.last.setRange(offset, offset + count, bytes, start);
      start += count;
      used += count;
    }
  }

  append(_streamInfo(size ~/ 2));
  final residuals = Uint32List(4096 - 1);
  var index = 0;
  for (var offset = 0; offset < size; offset += 8192) {
    if (index % 16 == 0) {
      await Future<void>.delayed(Duration.zero);
      if (cancelled()) return null;
    }
    final data = read(offset, min(size - offset, 8192));
    if (data == null) return null;
    final frame = _frame(data, index++, residuals);
    if (frame.length > budget - used) return null;
    append(frame);
  }
  final last = used - (pages.length - 1) * pageSize;
  pages.last = Uint8List.sublistView(pages.last, 0, last);
  return pages;
}

// RFC 9639, fixed-block stream. Frame lengths and MD5 are unspecified.
Uint8List _streamInfo(int count) {
  final header = ByteData(42)
    ..setUint32(0, 0x664c6143)
    ..setUint32(4, 0x80000022)
    ..setUint16(8, 4096)
    ..setUint16(10, 4096)
    ..setUint64(18, (16000 << 44) | (15 << 36) | count);
  return header.buffer.asUint8List();
}

Uint8List _frame(ByteData pcm, int index, Uint32List scratch) {
  final count = pcm.lengthInBytes ~/ 2;
  final out = _Bits();
  out.write(0xfff8, 16);
  out.write(count == 4096 ? 0xc0 : 0x70, 8);
  out.write(8, 8);
  if (index < 128) {
    out.write(index, 8);
  } else if (index < 2048) {
    out.write(0xc0 | (index >> 6), 8);
    out.write(0x80 | (index & 63), 8);
  } else {
    // A 100 MiB input uses at most 12,800 fixed-size frames.
    out.write(0xe0 | (index >> 12), 8);
    out.write(0x80 | ((index >> 6) & 63), 8);
    out.write(0x80 | (index & 63), 8);
  }
  if (count != 4096) out.write(count - 1, 16);
  out.write(out.checksum(_crc8, 8), 8);
  _samples(pcm, count, out, Uint32List.sublistView(scratch, 0, count - 1));
  out.align();
  out.write(out.checksum(_crc16, 16), 16);
  return Uint8List.sublistView(out.buffer, 0, out.position);
}

// Fixed predictor of order one with a single Rice partition. Bound packed
// size first, falling back to verbatim for incompressible blocks.
void _samples(ByteData pcm, int count, _Bits out, Uint32List residuals) {
  final first = pcm.getInt16(0, Endian.little);
  var last = first;
  var sum = 0;
  for (var i = 1; i < count; i++) {
    final value = pcm.getInt16(i * 2, Endian.little);
    final delta = value - last;
    final folded = (delta << 1) ^ (delta >> 31);
    residuals[i - 1] = folded;
    sum += folded;
    last = value;
  }
  if (sum == 0) {
    out.write(0, 8);
    out.write(first, 16);
    return;
  }
  final k = ((sum ~/ residuals.length).bitLength - 1).clamp(0, 14);
  var bits = 26 + residuals.length * (1 + k);
  // Shifting the sum rounds down only once. This upper bound usually
  // proves the block fits without counting every unary prefix again.
  if (bits + (sum >> k) >= count * 16) {
    for (final value in residuals) {
      bits += value >> k;
      if (bits >= count * 16) break;
    }
  }
  if (bits >= count * 16) {
    out.verbatim(pcm);
    return;
  }
  out.write(0x12, 8);
  out.write(first, 16);
  out.write(k, 10);
  out.rice(residuals, k);
}

final _crc8 = _table(8, 7);
final _crc16 = _table(16, 0x8005);

List<int> _table(int width, int polynomial) => List.generate(256, (i) {
  var value = i << (width - 8);
  for (var bit = 0; bit < 8; bit++) {
    value = (value << 1) ^ ((value >> (width - 1)) & 1 == 1 ? polynomial : 0);
  }
  return value & ((1 << width) - 1);
});

final class _Bits {
  final buffer = Uint8List(8192 + 32);
  int position = 0;
  int _word = 0;
  int _used = 0;

  void verbatim(ByteData pcm) {
    write(2, 8);
    final bytes = ByteData.sublistView(buffer);
    for (var i = 0; i < pcm.lengthInBytes; i += 2) {
      bytes.setUint16(position, pcm.getUint16(i, Endian.little));
      position += 2;
    }
  }

  // At most 31 bits remain after a flush. Adding up to 32 at once fits in
  // a Dart integer. Longer unary prefixes use the byte-aligned zero run.
  void rice(Uint32List residuals, int k) {
    final words = ByteData.sublistView(buffer);
    final flag = 1 << k;
    final mask = flag - 1;
    for (final value in residuals) {
      final code = flag | (value & mask);
      final width = (value >> k) + k + 1;
      if (width > 32) {
        _flushBytes();
        _zeros(value >> k);
        write(code, k + 1);
        continue;
      }
      _word = (_word << width) | code;
      _used += width;
      if (_used >= 32) {
        _used -= 32;
        words.setUint32(position, _word >>> _used);
        position += 4;
      }
    }
    _flushBytes();
  }

  void _zeros(int count) {
    if (count + _used >= 8) {
      count -= 8 - _used;
      write(0, 8 - _used);
      position += count ~/ 8;
      count %= 8;
    }
    write(0, count);
  }

  void write(int value, int n) {
    _word = (_word << n) | (value & ((1 << n) - 1));
    _used += n;
    _flushBytes();
  }

  void _flushBytes() {
    while (_used >= 8) {
      _used -= 8;
      buffer[position++] = _word >> _used;
    }
    _word &= (1 << _used) - 1;
  }

  void align() {
    if (_used > 0) write(0, 8 - _used);
  }

  int checksum(List<int> table, int width) {
    var value = 0;
    final mask = (1 << width) - 1;
    for (var i = 0; i < position; i++) {
      value = ((value << 8) & mask) ^ table[(value >> (width - 8)) ^ buffer[i]];
    }
    return value;
  }
}
