import 'dart:async';
import 'dart:io';
import 'dart:isolate';

typedef AudioCacheEntry = ({File file, int size, DateTime modified});

const audioCacheBatchSize = 256;

/// Enumerate metadata off the UI isolate. Only the owner can check current
/// leases and decide which files to remove.
Stream<AudioCacheEntry> scanAudioCache(List<Directory> directories) async* {
  final batches = ReceivePort();
  final scan = _startScan(directories, batches.sendPort);
  // Wake the reader even if listing failed. Await the original result below
  // so an error cannot be mistaken for an empty directory.
  unawaited(
    scan.then<void>(
      (_) => batches.close(),
      onError: (Object _) => batches.close(),
    ),
  );
  final List<AudioCacheEntry> tail;
  try {
    await for (final message in batches) {
      final (entries, reply) = message as (List<AudioCacheEntry>, SendPort);
      var consumed = false;
      try {
        yield* Stream.fromIterable(entries);
        consumed = true;
      } finally {
        reply.send(consumed);
      }
    }
  } finally {
    batches.close();
    tail = await scan;
  }
  for (final entry in tail) {
    yield entry;
  }
}

Future<List<AudioCacheEntry>> _startScan(
  List<Directory> directories,
  SendPort output,
) => Isolate.run(() async {
  final batch = <AudioCacheEntry>[];
  for (final directory in directories) {
    await for (final file in directory.list(followLinks: false)) {
      if (file is! File) continue;
      final stat = file.statSync();
      if (stat.type == FileSystemEntityType.notFound) {
        // A concurrent discard may already have removed the entry. Never
        // count a metadata failure as a negative file size.
        if (!file.existsSync()) continue;
        throw const FileSystemException('Cannot read audio cache metadata');
      }
      batch.add((file: file, size: stat.size, modified: stat.modified));
      if (batch.length < audioCacheBatchSize) continue;
      if (!await _offer(output, batch)) return <AudioCacheEntry>[];
      batch.clear();
    }
  }
  // Small scans only need the worker's return message.
  return batch;
});

// Keep at most one batch in flight, even if a deletion is slow. A cancelled
// reader replies false and stops the scan at this boundary.
Future<bool> _offer(SendPort output, List<AudioCacheEntry> entries) async {
  final reply = ReceivePort();
  try {
    output.send((entries, reply.sendPort));
    return await reply.first == true;
  } finally {
    reply.close();
  }
}
