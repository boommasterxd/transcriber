import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'desktop_audio_file.dart';

/// Check the completed private file on the same worker that copied it.
Future<void> copyDesktopAudioWithinLimit(
  File source,
  File target,
  int maximumBytes,
) {
  final from = source.path;
  final to = target.path;
  return Isolate.run(() {
    _copyFiles(from, to, maximumBytes);
    checkDesktopAudioSync(File(to));
  });
}

/// Keep the checks and temporary rename on the same worker as the copy.
/// The repository still owns promotion to the retained destination.
Future<void> stageAudioWithinLimit(
  String from,
  String stage,
  String destination,
  int maximumBytes,
) => Isolate.run(() {
  if (File(stage).existsSync() || File(destination).existsSync()) return;
  final partial = File('$stage.partial');
  try {
    _copyFiles(from, partial.path, maximumBytes);
    partial.renameSync(stage);
  } catch (_) {
    try {
      if (partial.existsSync()) partial.deleteSync();
    } on FileSystemException {
      // Startup also expires interrupted staging copies.
    }
    rethrow;
  }
});

// Keep both file handles and the reusable PCM or compressed data block on
// the worker. Only the paths, byte limit and completion cross isolates.
void _copyFiles(String from, String to, int maximumBytes) {
  final input = File(from).openSync();
  try {
    final output = File(to).openSync(mode: FileMode.write);
    try {
      _copy(input, output, maximumBytes);
    } finally {
      output.closeSync();
    }
  } finally {
    input.closeSync();
  }
}

void _copy(RandomAccessFile input, RandomAccessFile output, int maximumBytes) {
  // Limit pending I/O to one chunk and read at most one byte past the cap.
  final block = Uint8List(256 * 1024);
  var written = 0;
  while (true) {
    final end = (maximumBytes - written + 1).clamp(1, block.length);
    final count = input.readIntoSync(block, 0, end);
    if (count == 0) break;
    written += count;
    if (written > maximumBytes) {
      throw const FileSystemException('Audio file size is not supported');
    }
    output.writeFromSync(block, 0, count);
  }
  if (written == 0) {
    throw const FileSystemException('Audio file is empty');
  }
  output.flushSync();
}
