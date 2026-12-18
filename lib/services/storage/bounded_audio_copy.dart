import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

/// Streams a stable app copy without relying on a source length sampled before opening it.
Future<void> copyAudioWithinLimit(File source, File target, int maximumBytes) {
  final from = source.path;
  final to = target.path;
  return Isolate.run(() => _copyFiles(from, to, maximumBytes));
}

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
