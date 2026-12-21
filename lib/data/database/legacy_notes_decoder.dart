import 'dart:convert';
import 'dart:isolate';

import 'package:crypto/crypto.dart';

import '../models/transcript_note.dart';
import 'legacy_array.dart';

typedef _Span = (int, int);

/// Keep only source ranges until the transaction requests the next batch.
final class LegacyNotes {
  const LegacyNotes(this._raw, this._ranges, this.rejected, this.fingerprint);

  final String fingerprint;
  int get count => _ranges.length;
  final String _raw;
  final Map<String, _Span> _ranges;
  String original(String id) {
    final (start, end) = _ranges[id]!;
    return _raw.substring(start, end);
  }

  final List<Object?>? rejected;

  Stream<List<TranscriptNote>> batches(int offset) async* {
    var batch = <_Span>[];
    var size = 0;
    for (final span in _ranges.values.skip(offset)) {
      final length = span.$2 - span.$1;
      if (batch.isNotEmpty && (batch.length >= 32 || size + length > 524288)) {
        yield await _readBatch(_raw, batch);
        batch = [];
        size = 0;
      }
      batch.add(span);
      size += length;
    }
    if (batch.isNotEmpty) yield await _readBatch(_raw, batch);
  }
}

Future<List<TranscriptNote>> _readBatch(String raw, List<_Span> spans) =>
    Isolate.run(
      () => [
        for (final (start, end) in spans)
          TranscriptNote.fromJson(
            _validatedNoteJson(jsonDecode(raw.substring(start, end))),
          ),
      ],
    );

const _preserveSource = LegacyNotes('', {}, null, '');

Future<LegacyNotes> decodeLegacyNotes(
  String? raw, {
  required bool includeValues,
}) async {
  if (raw == null) return _preserveSource;
  return Isolate.run(() => _decodeNotes(raw, includeValues));
}

LegacyNotes _decodeNotes(String raw, bool includeValues) {
  final ranges = <String, _Span>{};
  final ids = <String>{};
  List<Object?>? rejected = [];
  var rejectedSize = 0;
  try {
    for (final (start, end) in legacyItems(raw)) {
      final value = jsonDecode(raw.substring(start, end));
      final note = _tryReadNote(value, ids);
      if (note != null) {
        if (includeValues) ranges[note.id] = (start, end);
      } else {
        rejectedSize += end - start;
        // Keep the original preference instead of duplicating a large recovery.
        if (rejectedSize > 524288 || rejected?.length == 512) rejected = null;
        rejected?.add(value);
      }
    }
  } on FormatException {
    return _preserveSource;
  }
  if (ids.isEmpty && rejectedSize > 0) return _preserveSource;
  return LegacyNotes(
    raw,
    ranges,
    rejected,
    includeValues ? _fingerprint(raw) : '',
  );
}

String _fingerprint(String raw) {
  final sink = _DigestSink();
  final bytes = sha256.startChunkedConversion(sink);
  final input = utf8.encoder.startChunkedConversion(bytes);
  for (var start = 0; start < raw.length; start += 65536) {
    input.addSlice(raw, start, (start + 65536).clamp(0, raw.length), false);
  }
  input.close();
  return sink.value.toString();
}

TranscriptNote? _tryReadNote(Object? value, Set<String> ids) {
  try {
    final json = _validatedNoteJson(value);
    final note = TranscriptNote.fromJson(json);
    return ids.add(note.id) ? note : null;
  } catch (_) {
    return null;
  }
}

Map<String, dynamic> _validatedNoteJson(Object? value) {
  if (value is! Map) throw const FormatException('note object');
  final json = value.cast<String, dynamic>();
  final id = json['id'];
  if (id is! String || id.isEmpty) throw const FormatException('note id');
  final createdAt = json['createdAt'];
  if (createdAt is! String || DateTime.tryParse(createdAt) == null) {
    throw const FormatException('note timestamp');
  }
  return json;
}

Future<String> mergeLegacyRecoveryRecords(
  Object? current,
  List<Object?> rejected,
) => Isolate.run(() => _mergeRecoveryRecords(current, rejected));

String _mergeRecoveryRecords(Object? current, List<Object?> rejected) {
  final existing = _readRecoveryRecords(current);
  final seen = existing.map(jsonEncode).toSet();
  final additions = rejected.where((record) => seen.add(jsonEncode(record)));
  return jsonEncode([...existing, ...additions]);
}

List<Object?> _readRecoveryRecords(Object? value) {
  if (value == null) return [];
  if (value is String) {
    try {
      final decoded = jsonDecode(value);
      if (decoded is List) return decoded;
    } on FormatException {
      // Preserve unfamiliar prior recovery data as a separate record.
    }
  }
  return [
    {'unparsedRecoveryValue': value.toString()},
  ];
}

final class _DigestSink implements Sink<Digest> {
  late final Digest value;
  @override
  void add(Digest data) => value = data;
  @override
  void close() {}
}
