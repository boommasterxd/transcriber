import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;

/// A desktop launch supplies a path without a trusted audio content type.
/// Check the private copy, so swapping the source cannot skip the check.
Future<void> checkDesktopAudio(File copy) async {
  final input = await copy.open();
  try {
    final bytes = await input.read(256);
    if (!_matchesContainer(p.extension(copy.path), bytes)) {
      throw const FormatException('Unrecognized audio container');
    }
  } finally {
    await input.close();
  }
}

bool _matchesContainer(String extension, Uint8List bytes) {
  if (bytes.length < 12) return false;
  final header = String.fromCharCodes(bytes);
  return switch (extension) {
    '.wav' =>
      (header.startsWith('RIFF') || header.startsWith('RF64')) &&
          header.startsWith('WAVE', 8),
    '.flac' => header.startsWith('fLaC') || header.startsWith('ID3'),
    '.mp3' || '.mpga' || '.mpeg' =>
      header.startsWith('ID3') ||
          (bytes.first == 0xff && (bytes[1] & 0xe0) == 0xe0),
    '.m4a' || '.mp4' => header.startsWith('ftyp', 4),
    '.ogg' || '.opus' => header.startsWith('OggS'),
    '.webm' => header.startsWith('\x1a\x45\xdf\xa3') && header.contains('webm'),
    _ => false,
  };
}

/// Explorer can pass device names, network paths or an alternate data stream.
bool localAudioPath(String path) {
  if (!p.isAbsolute(path) || path.startsWith(r'\\') || path.startsWith('//')) {
    return false;
  }
  if (!Platform.isWindows) return true;
  return RegExp(r'^[a-zA-Z]:[\\/]').hasMatch(path) &&
      !path.substring(2).contains(':');
}
