import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:transcriber/data/models/remote_provider.dart';
import 'package:transcriber/services/dictation/google_live_transcription_client.dart';
import 'package:transcriber/services/dictation/live_socket.dart';
import 'package:transcriber/services/dictation/live_transcription.dart';
import 'package:transcriber/services/dictation/openai_live_transcription_client.dart';

import 'live_test_support.dart';

void main() {
  _registerNativeAbortAndReadBudgetTests();
  _registerOriginAndHandshakeTests();
  _registerBacklogTest();
  _registerIncomingFrameTests();
}

void _registerOriginAndHandshakeTests() {
  test('uses the upgrade default ports for WebSocket URLs', () async {
    for (final (scheme, secureScheme, port) in [
      ('ws', 'http', 80),
      ('wss', 'https', 443),
    ]) {
      final client = _UpgradeRequestProbe();
      await expectLater(
        HttpOverrides.runZoned(
          () =>
              connectLiveSocket(Uri.parse('$scheme://provider.test/live'), {}),
          createHttpClient: (_) => client,
        ),
        throwsA(isA<SocketException>()),
      );
      final target = client.upgradeTarget!;
      expect(target.scheme, secureScheme);
      expect(target.host, 'provider.test');
      expect(target.port, port);
    }
  });

  test('keeps provider headers on the initial origin', () async {
    final original = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final destination = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => original.close(force: true));
    addTearDown(() => destination.close(force: true));
    var forwarded = false;
    final requests = destination.listen((request) {
      forwarded = true;
      unawaited(request.response.close());
    });
    final redirects = original.listen((request) {
      unawaited(
        request.response.redirect(
          Uri.parse('http://127.0.0.1:${destination.port}'),
          status: HttpStatus.temporaryRedirect,
        ),
      );
    });
    addTearDown(requests.cancel);
    addTearDown(redirects.cancel);

    await expectLater(
      connectLiveSocket(Uri.parse('ws://127.0.0.1:${original.port}'), {
        'x-goog-api-key': 'synthetic-key',
      }),
      throwsA(isA<IOException>()),
    );
    expect(forwarded, isFalse);
  });
}

final class _UpgradeRequestProbe implements HttpClient {
  Uri? upgradeTarget;

  @override
  Future<HttpClientRequest> openUrl(String method, Uri url) async {
    upgradeTarget = url;
    throw const SocketException('Synthetic upgrade intercept.');
  }

  @override
  void close({bool force = false}) {}

  @override
  dynamic noSuchMethod(Invocation invocation) {
    if (invocation.isSetter) return null;
    return super.noSuchMethod(invocation);
  }
}

void _registerNativeAbortAndReadBudgetTests() {
  test('rejects a single oversized frame before delivering it', () async {
    final connection = await _LoopbackConnection.open();
    addTearDown(connection.close);
    final messages = connection.transport.messages.toList();
    final tooLarge = Uint8List(LiveTranscriptionLimits.maximumFrameBytes + 1);

    connection.peer.add(tooLarge);

    expect(await messages, isEmpty);
    expect(connection.transport.closeCode, WebSocketStatus.protocolError);
  });
}

final class _LoopbackConnection {
  _LoopbackConnection(
    this.server,
    this.subscription,
    this.transport,
    this.peer,
  );

  final HttpServer server;
  final StreamSubscription<WebSocket> subscription;
  final LiveSocket transport;
  final WebSocket peer;

  static Future<_LoopbackConnection> open() async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final peer = Completer<WebSocket>();
    final subscription = server
        .transform(WebSocketTransformer())
        .listen(peer.complete);
    try {
      final transport = await connectLiveSocket(
        Uri.parse('ws://127.0.0.1:${server.port}'),
        {},
      );
      return _LoopbackConnection(
        server,
        subscription,
        transport,
        await peer.future,
      );
    } catch (_) {
      await subscription.cancel();
      await server.close(force: true);
      rethrow;
    }
  }

  Future<void> close() async {
    await transport.close();
    await peer.close();
    await subscription.cancel();
    await server.close(force: true);
  }
}

void _registerBacklogTest() {
  test(
    'a connected upload exceeding its backlog closes with a safe failure',
    () async {
      final socket = FakeLiveSocket();
      final client = OpenAiLiveTranscriptionClient(
        const LiveTranscriptionConfig(
          provider: RemoteProviderId.openai,
          modelId: 'gpt-live-transcribe',
          credentials: DictationCredentials('synthetic-key'),
          languageCode: null,
        ),
        connector: (_, _, _) async => socket,
      );
      final events = collectEvents(client);
      await connectLiveClient(client, socket, {'type': 'session.updated'});
      final writeGate = Completer<void>();
      socket.sendGate = writeGate;
      final audio = Uint8List(48 * 1024);

      for (var index = 0; index < 5; index++) {
        client.addAudio(audio);
      }
      await pumpEventQueue();

      expect(client.isClosed, isTrue);
      expect(socket.closed, isTrue);
      expect(
        events.whereType<LiveTranscriptionFailure>().single.code,
        'connection_failed',
      );
      expect(socket.sent, hasLength(2));
      expect(jsonDecode(socket.sent.last)['type'], 'input_audio_buffer.append');
      writeGate.complete();
      await pumpEventQueue();
      expect(socket.sent, hasLength(2));
      await client.close();
    },
  );
}

void _registerIncomingFrameTests() {
  test('large frames preserve transcript and close order', () async {
    final connection = await _LoopbackConnection.open();
    addTearDown(connection.close);
    final client = _googleClient(connection.transport);
    addTearDown(client.close);
    final received = expectLater(
      client.events,
      emitsInOrder([
        isA<LiveTranscriptionReady>(),
        isA<LiveTranscriptionPartial>().having(
          (event) => event.text,
          'text',
          'First',
        ),
        isA<LiveTranscriptionPartial>().having(
          (event) => event.text,
          'text',
          'Second',
        ),
        isA<LiveTranscriptionFinal>().having(
          (event) => event.text,
          'text',
          'Final',
        ),
        isA<LiveTranscriptionDisconnected>(),
      ]),
    );
    final connected = client.connect();
    connection.peer.add('{"setupComplete":{}}');
    await connected;
    client.addAudio(Uint8List(2));
    final padding = 'a' * (3 * 1024 * 1024);
    connection.peer.add(utf8.encode(_partialMessage('First', padding)));
    connection.peer.add(_partialMessage('Second', padding));
    connection.peer.add(
      '{"serverContent":{"inputTranscription":{"text":"Final"}}}',
    );
    final closing = connection.peer.close(WebSocketStatus.normalClosure);
    await received;
    await closing;
  });

  test('applies the UTF-8 byte limit to a large text response', () async {
    final socket = FakeLiveSocket();
    final client = _googleClient(socket);
    addTearDown(client.close);
    await connectLiveClient(client, socket, {'setupComplete': {}});
    final rejected = expectLater(
      client.events,
      emitsInOrder([
        isA<LiveTranscriptionFailure>().having(
          (event) => event.code,
          'code',
          'provider_rejected',
        ),
        emitsDone,
      ]),
    );
    final padding = 'ä' * (LiveTranscriptionLimits.maximumFrameBytes ~/ 2);
    socket.controller.add(_partialMessage('Oversized', padding));
    await rejected;
    expect(socket.closed, isTrue);
  });

  test(
    'discarding an in-flight decode suppresses transcript delivery',
    () async {
      final socket = FakeLiveSocket();
      final client = _googleClient(socket);
      addTearDown(client.close);
      final events = collectEvents(client);
      await connectLiveClient(client, socket, {'setupComplete': {}});
      client.addAudio(Uint8List(2));
      socket.controller.add(_partialMessage('Discarded', 'a' * (256 * 1024)));
      // Let the socket subscription receive the frame before discarding it.
      await Future<void>.value();
      await client.close();
      expect(events, [isA<LiveTranscriptionReady>()]);
    },
  );
}

GoogleLiveTranscriptionClient _googleClient(LiveSocket socket) =>
    GoogleLiveTranscriptionClient(
      const LiveTranscriptionConfig(
        provider: RemoteProviderId.google,
        modelId: 'gemini-transcribe-live-1',
        credentials: DictationCredentials('synthetic-key'),
        languageCode: null,
      ),
      connector: (_, _, _) async => socket,
    );

String _partialMessage(String text, String padding) => jsonEncode({
  'serverContent': {
    'interimInputTranscription': {'text': text},
  },
  'padding': padding,
});
