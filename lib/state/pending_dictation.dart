import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../services/desktop/desktop_insertion.dart';

/// One unsent result. No recorder, provider, credentials or editor
/// reference survives while the user is choosing a destination.
final class PendingDictation {
  PendingDictation(
    this._text,
    this._changed,
    this._expired, {
    this.draft = false,
  }) {
    _timer = Timer.periodic(const Duration(seconds: 1), _tick);
  }

  static const _limit = Duration(minutes: 5);
  final _deadline = DateTime.now().add(_limit);
  final VoidCallback _changed;
  final VoidCallback _expired;
  final bool draft;
  late final Timer _timer;
  String _text;
  DesktopInsertion? _attempt;
  int _remaining = _limit.inSeconds;
  bool _missed = false;
  String? _notice;

  bool get inserting => _attempt != null;
  bool get missed => _missed;
  String? get notice => _notice;
  int get remaining => _remaining;

  void _tick(Timer timer) {
    // Account for delayed timers and sleep without extending the deadline
    // when the wall clock is adjusted backwards.
    final millis = _deadline.difference(DateTime.now()).inMilliseconds;
    _remaining = math.min(
      _limit.inSeconds - timer.tick,
      (millis + 999) ~/ 1000,
    );
    if (_remaining <= 0) {
      _expired();
    } else {
      _changed();
    }
  }

  String? _readDraft() {
    if (_text.isEmpty) return null;
    if (!DateTime.now().isBefore(_deadline)) {
      _expired();
      return null;
    }
    return _text;
  }

  Future<InsertionResult?> confirm({required bool clipboard}) async {
    if (inserting || _readDraft() == null) return null;
    final attempt = DesktopInsertion.atConfirmation();
    _attempt = attempt;
    _changed();
    final result = await attempt.insert(_readDraft, clipboard: clipboard);
    await attempt.close();
    if (_attempt != attempt) return null;
    _attempt = null;
    _notice = attempt.notice;
    _missed = true;
    if (result != InsertionResult.notSent) dispose();
    return result;
  }

  void dispose() {
    _timer.cancel();
    _text = '';
    unawaited(_attempt?.close());
    _attempt = null;
  }
}
