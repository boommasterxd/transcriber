part of 'openai_live_transcription_client.dart';

/// With server VAD off, acknowledgements carry the assigned item ID but
/// don't echo our event ID. Keep at most one unacknowledged buffer.
final class _ManualTurn {
  _ManualTurn(this.eventId, this.deadline);

  final String eventId;
  final Timer deadline;
  String? id;
  String? text;
}

extension _LiveTurns on OpenAiLiveTranscriptionClient {
  void _emitDraft(String id, String? first) {
    if (first == null) {
      // Until the acknowledgement identifies the first turn, keep its
      // existing draft instead of replacing it with a different item.
      if (_awaitingAck != null && id != _partials.keys.first) return;
      emit(LiveTranscriptionPartial(_partials[id]!.toString()));
      return;
    }
    // At most one following buffer can be recording or awaiting its final.
    // Never guess an order between multiple unknown item IDs.
    final next = _commits.length == 2 ? _commits.last : null;
    final candidates = _partials.keys.where((key) => key != first);
    final following =
        next?.id ?? (candidates.length == 1 ? candidates.first : null);
    if (id != first && id != following) return;
    emit(
      LiveTranscriptionPartial(
        _partials[first]?.toString() ?? '',
        following: next?.text ?? _partials[following]?.toString() ?? '',
      ),
    );
  }

  _ManualTurn? get _awaitingAck {
    final last = _commits.lastOrNull;
    return last?.id == null ? last : null;
  }

  Future<void> _commit() {
    if (isClosed || activeSocket == null) return Future.value();
    // Let the pending speech finish first. Its acknowledgement can arrive
    // during stop, with only zero samples in the following buffer.
    if (_stopping && _commits.isNotEmpty && _canDeferSilence) {
      return _finalization!.future;
    }
    if (!_audioPending || _awaitingAck != null || _commits.length >= 2) {
      return _finalization?.future ?? Future.value();
    }
    _audioPending = false;
    _turn.reset();
    final completion = _finalization ??= Completer<void>();
    final event = 'finish-${++_commitSequence}';
    final deadline = Timer(_finalizationTimeout, () {
      _failTurns(TimeoutException('Transcription timed out'));
    });
    _commits.add(_ManualTurn(event, deadline));
    send({'type': 'input_audio_buffer.commit', 'event_id': event});
    return completion.future;
  }

  void _acknowledgeCommit(String id) {
    final pending = _awaitingAck;
    if (pending == null ||
        _completed.contains(id) ||
        _commits.any((turn) => turn.id == id)) {
      return;
    }
    pending.id = id;
    final early = _earlyTranscript;
    _earlyTranscript = null;
    // At stop, the server can process the tail as soon as the preceding
    // buffer has been sealed. Both results share the same waiting caller.
    if (_stopping && _audioPending) unawaited(_commit());
    if (early?.id == id) {
      _receiveTranscript(id, early!.text);
    } else if (pending == _commits.first && _partials.length > 1) {
      _emitDraft(id, id);
    }
  }

  void _emptyCommit(Object? eventId) {
    final pending = _awaitingAck;
    if (pending == null || (eventId != null && pending.eventId != eventId)) {
      return;
    }
    _commits.removeLast().deadline.cancel();
    _earlyTranscript = null;
    if (_stopping && _audioPending) unawaited(_commit());
    _resolveIfDrained();
  }

  void _receiveTranscript(String id, String text) {
    if (_completed.contains(id)) return;
    final turn = _commits.where((item) => item.id == id).firstOrNull;
    if (turn == null) {
      // Some transports deliver a final before its matching acknowledgement.
      // Neither publish it nor finish until the server confirms the ID.
      if (_awaitingAck != null) _earlyTranscript = (id: id, text: text);
      return;
    }
    if (turn.text != null) return;
    turn.deadline.cancel();
    turn.text = text;
    if (turn != _commits.first) {
      _emitDraft(id, _commits.first.id!);
      return;
    }
    // Append-only editors cannot repair an out-of-order insertion.
    while (_commits.isNotEmpty && _commits.first.text != null) {
      final ready = _commits.removeAt(0);
      _publishTranscript(ready.id!, ready.text!);
    }
    if (_partials.isNotEmpty) {
      emit(LiveTranscriptionPartial(_partials.values.last.toString()));
    }
    _resolveIfDrained();
  }

  void _resolveIfDrained() {
    if (_commits.isNotEmpty) return;
    _finalization?.complete();
    _finalization = null;
  }

  void _failFinalization(String code) =>
      _failTurns(LiveConnectionException(code));

  void _failTurns(Object error) {
    for (final turn in _commits) {
      turn.deadline.cancel();
    }
    _commits.clear();
    _earlyTranscript = null;
    _finalization?.completeError(error);
    _finalization = null;
  }
}
