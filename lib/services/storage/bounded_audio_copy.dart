import 'dart:io';

/// Streams a stable app copy without relying on a source length sampled before opening it.
Future<void> copyAudioWithinLimit(
  File source,
  File target,
  int maximumBytes,
) async {
  final input = await source.open();
  try {
    final output = await target.open(mode: FileMode.write);
    try {
      await _copy(input, output, maximumBytes);
    } finally {
      await output.close();
    }
  } finally {
    await input.close();
  }
}

Future<void> _copy(
  RandomAccessFile input,
  RandomAccessFile output,
  int maximumBytes,
) async {
  // Limit pending I/O to one chunk and read at most one byte past the cap.
  const blockSize = 256 * 1024;
  var written = 0;
  while (true) {
    final bytes = await input.read(
      (maximumBytes - written + 1).clamp(1, blockSize),
    );
    if (bytes.isEmpty) break;
    written += bytes.length;
    if (written > maximumBytes) {
      throw const FileSystemException('Audio file size is not supported');
    }
    await output.writeFrom(bytes);
  }
  if (written == 0) {
    throw const FileSystemException('Audio file is empty');
  }
  await output.flush();
}
