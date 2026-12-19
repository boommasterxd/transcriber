import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;

import '../../core/platform.dart';
import '../desktop/document_picker.dart';
import 'dictionary_file.dart';

const _channel = MethodChannel('app/text_document');

/// Read no more than one byte past the limit, including from growing files
/// and Android providers that do not report the size up front.
Future<Uint8List?> openDictionaryFile(String label) async {
  const limit = DictionaryFile.maxBytes + 1;
  if (!isDesktop) {
    return _channel.invokeMethod<Uint8List>('openDictionary', limit);
  }
  final path = await openDesktopDocument(label, const ['txt', 'csv']);
  if (path == null) return null;
  if (!p.isAbsolute(path) ||
      await FileSystemEntity.type(path, followLinks: false) !=
          FileSystemEntityType.file) {
    throw const FileSystemException('Invalid dictionary path');
  }
  final input = await File(path).open();
  try {
    final size = await input.length();
    if (size >= limit) throw DictionaryFileError.tooLarge;
    final bytes = await input.read(limit);
    if (bytes.length != size) throw DictionaryFileError.unreadable;
    return bytes;
  } finally {
    await input.close();
  }
}

enum TextDocument {
  note('Transcriber.txt'),
  dictionary('Transcriber-Dictionary.txt'),
  dictionaryCsv('Transcriber-Dictionary.csv');

  const TextDocument(this.fileName);
  final String fileName;

  Future<bool> save(String text, String fileType, String title) async {
    if (!isDesktop) {
      return await _channel.invokeMethod<bool>('save', {
            'name': fileName,
            'text': text,
          }) ??
          false;
    }
    final extension = p.extension(fileName).substring(1);
    final path = await saveDesktopDocument(
      title,
      fileType,
      fileName,
      extension,
    );
    if (path == null) return false;
    await _write(path, text);
    return true;
  }
}

/// Never derive paths from user text or truncate an existing export on error.
Future<void> _write(String path, String text) async {
  final type = await FileSystemEntity.type(path, followLinks: false);
  if (!p.isAbsolute(path) ||
      type != FileSystemEntityType.file &&
          type != FileSystemEntityType.notFound) {
    throw const FileSystemException('Invalid export path');
  }
  final staging = await File(path).parent.createTemp('.transcriber-export-');
  final output = File(p.join(staging.path, 'document'));
  try {
    await output.writeAsString(text, flush: true);
    await output.rename(path);
  } finally {
    if (await output.exists()) await output.delete();
    await staging.delete();
  }
}
