/// Only unambiguous protocol incompatibilities allow a downgrade. Provider
/// errors often combine "not found" with "or you do not have access".
String? setupRejection(Object? code, Object? message, {Object? parameter}) {
  final id = code?.toString().toLowerCase() ?? '';
  final details = '$id ${message ?? ''}'.toLowerCase();
  if (details.length > 4096 || _ambiguous.hasMatch(details)) return null;
  final field = parameter is String ? parameter.toLowerCase() : '';
  if (_modelRefusal(id, field)) return 'unsupported_stream';
  if (!_invalid.contains(id)) return null;
  if (!_refusal.hasMatch(details)) return null;
  if (field.endsWith('transcription.delay') ||
      details.contains('transcription.delay')) {
    return 'unsupported_delay';
  }
  if (details.contains('smart') &&
      (details.contains('mode') || details.contains('transcription'))) {
    return 'unsupported_smart';
  }
  if (field.endsWith('transcription.model') ||
      _endpoint.hasMatch(details) && details.contains('model')) {
    return 'unsupported_stream';
  }
  return null;
}

bool _modelRefusal(String id, String field) =>
    const {
      'unsupported_model',
      'model_not_supported',
      'unsupported_transcription_model',
    }.contains(id) &&
    (field.isEmpty ||
        field == 'model' ||
        field.endsWith('transcription.model'));

const _invalid = {
  '400',
  '1007',
  '1008',
  'invalid_argument',
  'invalid_request_error',
  'invalid_value',
  'unsupported_value',
  'unsupported_parameter',
};
final _ambiguous = RegExp(
  r'auth|access|permission|forbidden|credential|api.?key|billing|balance|funds|credit|quota|limit|exhaust|capacity|overload|network|timeout|temporar|unavailable|not.found|does not exist|not exist|not enabled|not allowed|upgrade|subscription|restricted|payment|entitlement|denied|region|project|organization|account|plan tier|401|403|429',
);
final _refusal = RegExp(
  r'unsupported|not supported|does not support|not compatible|incompatible',
);
final _endpoint = RegExp(
  r'\bbidigeneratecontent\b|\brealtime transcription\b|\btranscription sessions?\b|\brealtime api\b|\blive (api|transcription)\b',
);
