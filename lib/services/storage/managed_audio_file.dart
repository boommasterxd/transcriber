import 'package:path/path.dart' as p;

import '../../data/models/audio_ownership.dart';

export '../../data/models/audio_ownership.dart';

/// An audio file accompanied by explicit ownership information.
final class ManagedAudioFile {
  const ManagedAudioFile({
    required this.path,
    required this.ownership,
    this._displayName,
  });

  final String path;
  final AudioOwnership ownership;
  final String? _displayName;

  // ShareAudioCache prefixes managed filenames to avoid name collisions.
  static final _importId = RegExp(
    r'^\d{13}_[a-f0-9]{8}(?:-[a-f0-9]{4}){3}-[a-f0-9]{12}_',
  );

  String get displayName {
    if (_displayName case final String label) return label;
    final name = p.basename(path);
    return ownership == AudioOwnership.temporary
        ? name.replaceFirst(_importId, '')
        : name;
  }
}
