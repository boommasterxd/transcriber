import 'dart:convert';

import 'package:http/http.dart' as http;

import '../service_exceptions.dart';
import 'audio_upload.dart';

/// Streams the validated audio range as Base64 inside a JSON request body.
final class InlineAudioRequest extends http.BaseRequest {
  InlineAudioRequest(
    Uri uri,
    this._file,
    this._audioLength,
    Map<String, Object> payload,
  ) : super('POST', uri) {
    // Only the empty JSON field is a slot. Quotes inside user data are escaped.
    const slot = '"data":""';
    final encoded = jsonEncode(payload);
    final index = encoded.indexOf(slot);
    if (index < 0 || index != encoded.lastIndexOf(slot)) {
      throw ArgumentError('Expected exactly one inline audio slot.');
    }
    final split = index + slot.length - 1;
    _prefix = utf8.encode(encoded.substring(0, split));
    _suffix = utf8.encode(encoded.substring(split));
    headers['Content-Type'] = 'application/json';
    contentLength =
        _prefix.length + ((_audioLength + 2) ~/ 3) * 4 + _suffix.length;
  }

  final AudioUpload _file;
  final int _audioLength;
  late final List<int> _prefix;
  late final List<int> _suffix;

  @override
  http.ByteStream finalize() {
    super.finalize();
    return http.ByteStream(_body());
  }

  static const _changed = RemoteApiException(
    'The audio file changed during upload.',
  );

  Stream<List<int>> _body() async* {
    yield _prefix;
    var remaining = _audioLength;
    var readFailed = false;
    final audio = _file.openRead(_audioLength).map((chunk) {
      remaining -= chunk.length;
      if (remaining < 0) throw _changed;
      return chunk;
    });
    // Forward the transport's subscription cancellation to the file stream.
    yield* const _Base64Bytes().bind(audio).handleError((Object _) {
      readFailed = true;
      if (remaining < 0) throw _changed;
      throw const RemoteApiException('The audio file could not be read.');
    });
    if (readFailed) return;
    if (remaining != 0) throw _changed;
    yield _suffix;
  }
}

/// Let the SDK write encoded bytes straight to the transport. Its Base64
/// encoder accepts a StringConversionSink with a UTF-8 destination, avoiding
/// both an intermediate String and a second pass over every audio chunk.
final class _Base64Bytes extends Converter<List<int>, List<int>> {
  const _Base64Bytes();

  @override
  List<int> convert(List<int> input) => ascii.encode(base64Encode(input));

  @override
  ByteConversionSink startChunkedConversion(Sink<List<int>> sink) =>
      base64.encoder.startChunkedConversion(_AsciiDestination(sink));
}

final class _AsciiDestination extends StringConversionSink {
  _AsciiDestination(this._output);

  final Sink<List<int>> _output;

  @override
  ByteConversionSink asUtf8Sink(bool allowMalformed) =>
      ByteConversionSink.from(_output);

  @override
  void addSlice(String chunk, int start, int end, bool isLast) {
    _output.add(ascii.encode(chunk.substring(start, end)));
    if (isLast) close();
  }

  @override
  void close() => _output.close();
}
