/// Presentation only. Never send these labels back to a provider.
String modelName(String id, {String? label}) {
  final clean = label?.trim();
  if (clean != null &&
      clean.isNotEmpty &&
      clean.length <= 128 &&
      clean != id &&
      !_unsafeLabel.hasMatch(clean) &&
      !_technicalLabel.hasMatch(clean)) {
    return clean;
  }
  if (id.isEmpty || id.length > 200 || id.contains(' ')) return id;
  if (id.startsWith('ft:')) {
    final parts = id.split(':');
    if (parts.length == 5) {
      return '${_readable(parts[1])} · FT · ${parts.last}';
    }
  }
  final date = _snapshot.firstMatch(id);
  if (date == null) return _readable(id);
  return '${_readable(id.substring(0, date.start))} · ${date[1]}';
}

final _unsafeLabel = RegExp(r'[\x00-\x1F\x7F-\x9F\u202A-\u202E\u2066-\u2069]');
final _technicalLabel = RegExp(r'^[a-z0-9._]+[-_][a-z0-9._-]+$');
final _snapshot = RegExp(r'-(\d{4}-\d{2}-\d{2})$');
final _wordBreak = RegExp('[-_]+');
final _reasoningSeries = RegExp(r'^o\d');

String _readable(String id) {
  final words = id.split(_wordBreak).where((part) => part.isNotEmpty);
  return words
      .map(
        (part) => switch (part) {
          'gpt' || 'asr' || 'tts' || 'stt' => part.toUpperCase(),
          'chatgpt' => 'ChatGPT',
          'openai' => 'OpenAI',
          _ when _reasoningSeries.hasMatch(part) => part,
          _ => part[0].toUpperCase() + part.substring(1),
        },
      )
      .join(' ');
}
