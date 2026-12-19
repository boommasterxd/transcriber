import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

/// Keep hashing off the UI isolate. Cancellation is cooperative so the file
/// is closed before the caller removes any temporary download artifacts.
final class ImageComparison {
  SendPort? _stop;
  bool _cancelled = false;

  void cancel() {
    _cancelled = true;
    _stop?.send(null);
  }

  Future<List<ImageRange>> compare(
    File file,
    Uint8List hashes,
    int size,
  ) async {
    if (_cancelled) return const [];
    final ready = ReceivePort();
    ready.listen((port) {
      _stop = port as SendPort;
      if (_cancelled) cancel();
    });
    try {
      return await _run(file.path, hashes, size, ready.sendPort);
    } finally {
      ready.close();
      _stop = null;
    }
  }

  static Future<List<ImageRange>> _run(
    String path,
    Uint8List hashes,
    int size,
    SendPort ready,
  ) => Isolate.run(() async {
    var cancelled = false;
    final stop = ReceivePort()..listen((_) => cancelled = true);
    ready.send(stop.sendPort);
    try {
      return await imageRanges(
        File(path),
        hashes,
        size,
        stopped: () => cancelled,
      );
    } finally {
      stop.close();
    }
  });
}

/// Matches the block size in tool/package/linux/appimage_update.sh.
const imageBlockSize = 128 * 1024;
typedef ImageRange = ({int start, int end, int? source});

/// Compare blocks at matching offsets. Merge adjacent ranges and fall back to
/// a full download if fragmentation would turn into many small HTTP requests.
Future<List<ImageRange>> imageRanges(
  File current,
  Uint8List hashes,
  int size, {
  required bool Function() stopped,
}) async {
  if (hashes.length != ((size + imageBlockSize - 1) ~/ imageBlockSize) * 32) {
    throw const FormatException();
  }
  final result = <ImageRange>[];
  final input = await current.open();
  var reused = 0;
  try {
    for (var start = 0; start < size; start += imageBlockSize) {
      final end = (start + imageBlockSize).clamp(0, size);
      final data = await input.read(end - start);
      if (stopped()) return const [];
      final i = start ~/ imageBlockSize * 32;
      final same =
          data.length == end - start &&
          sha256.convert(data) == Digest(hashes.sublist(i, i + 32));
      if (same) reused += data.length;
      final merge = result.isNotEmpty && (result.last.source != null) == same;
      final begin = merge ? result.removeLast().start : start;
      result.add((start: begin, end: end, source: same ? begin : null));
      if (result.length > 24) return const [];
    }
    return reused >= size ~/ 10 ? result : const [];
  } finally {
    await input.close();
  }
}
