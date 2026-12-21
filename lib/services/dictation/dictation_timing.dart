import 'dart:developer';

import 'package:flutter/foundation.dart';

/// Local DevTools spans only. Never include text, audio or session identifiers.
enum DictationTiming {
  stop,
  transcription,
  cleanup,
  insertion;

  Future<T> measure<T>(Future<T> Function() operation) {
    if (kReleaseMode) return operation();
    final task = TimelineTask()..start('dictation.$name');
    return Future.sync(operation).whenComplete(() => task.finish());
  }
}
