import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:transcriber/data/models/remote_provider.dart';
import 'package:transcriber/data/models/speech_preferences.dart';
import 'package:transcriber/services/remote/remote_api_client.dart';
import 'package:transcriber/services/transcription/text_cleanup.dart';
import 'package:transcriber/services/transcription/transcript_formatter.dart';

const _speech = SpeechPreferences(
  cleanup: CleanupModes(recordings: CleanupMode.advanced),
  editor: (provider: RemoteProviderId.openai, modelId: 'gpt-6.2-sol'),
);

void main() {
  test(
    'formatting preserves dates, short text, literal code and prior lists',
    () async {
      const source =
          '1. Mai und 2. Juni.\nFirst we test.\n'
          'Budget: 1. Quartal und 2. Quartal.\nDatum: 1. Urlaubstag.\n'
          'Shopping list: bread, milk and apples, please.\n'
          'Wichtig: `mkdir a`.\n## Liste\n- Eins\n- Zwei';
      expect(
        await const TranscriptFormatter(TranscriptFormat.markdown)
            .formatRecording(source),
        source,
      );
      const steps =
          'Erstens: Code sichern. Second, run tests und drittens: push.';
      expect(
        await const TranscriptFormatter(TranscriptFormat.standard)
            .formatRecording(steps),
        steps,
      );
      expect(
        await const TranscriptFormatter(TranscriptFormat.structured)
            .formatRecording(steps),
        '1. Code sichern.\n2. run tests\n3. push.',
      );
    },
  );

  test('parallel edits preserve order and stop on a failed chunk', () async {
    final source = '${'hallo Welt. ' * 2100}Ende.';
    final gate = Completer<void>();
    final client = _Editor(first: gate.future);
    final result = TextCleanup(_speech, client).refine(source, null);
    await pumpEventQueue();
    expect(client.chunks, hasLength(4));
    gate.complete();
    expect(await result, source.replaceAll('hallo', 'Hallo'));

    final failure = _Editor(failSecond: true, first: Completer<void>().future);
    expect(await TextCleanup(_speech, failure).refine(source, null), source);
    expect(failure.chunks, hasLength(2));
  });

  test('unusable partial edits never start a billable request', () async {
    final client = _Editor();
    final cleanup = TextCleanup(_speech, client);
    for (final source in [
      'hallo Welt. ' * 45000,
      '${'hallo Welt. ' * 450}${'X' * 10000}',
    ]) {
      expect(await cleanup.refine(source, null), source);
      expect(client.chunks, isEmpty);
    }
    expect(await cleanup.refine('hallo.', null), 'Hallo.');
    expect(client.chunks, ['hallo.']);
  });

  test(
    'ordinary prose fits one edit without losing the last sentence',
    () async {
      final client = _Editor();
      final source = '${'hallo Welt. ' * 600}Ende.';
      final result = await TextCleanup(_speech, client).refine(source, null);
      expect(result, source.replaceAll('hallo', 'Hallo'));
      expect(client.chunks.single, source);

      final live = _Editor();
      final edited = await TextCleanup(
        _speech,
        live,
      ).refine(source, null, live: true);
      expect(edited, result);
      expect(live.chunks, hasLength(2));
      expect(live.chunks.first.length, lessThanOrEqualTo(6000));
    },
  );

  test(
    'dense text keeps sentence boundaries and the original on failure',
    () async {
      final source = '${'hallo 世界. ' * 700}Ende.';
      final client = _Editor();
      final result = await TextCleanup(_speech, client).refine(source, null);
      expect(result, source.replaceAll('hallo', 'Hallo'));
      expect(client.chunks, hasLength(2));
      expect(client.chunks.first.length, lessThanOrEqualTo(6000));
      final failure = _Editor(failSecond: true);
      final fallback = await TextCleanup(_speech, failure).refine(source, null);
      expect(fallback, source);
      expect(failure.chunks, client.chunks);
    },
  );
}

class _Editor implements SummaryProviderClient {
  _Editor({this.failSecond = false, this.first});

  final Future<void>? first;
  final bool failSecond;
  final chunks = <String>[];

  @override
  Future<String> summarize({
    required String systemPrompt,
    required String userPrompt,
    required String modelId,
    int? outputTokens,
    ProcessingSpeed speed = ProcessingSpeed.standard,
    RemoteCancellation? cancellation,
  }) async {
    final text = jsonDecode(userPrompt)['text'] as String;
    chunks.add(text);
    if (chunks.length == 1 && first != null) {
      final cancelled = Completer<void>();
      final remove = cancellation!.listen(cancelled.complete);
      try {
        await Future.any([first!, cancelled.future]);
        cancellation.throwIfCancelled();
      } finally {
        remove();
      }
    }
    if (failSecond && chunks.length == 2) throw StateError('unavailable');
    return jsonEncode({'text': text.replaceAll('hallo', 'Hallo')});
  }
}
