import 'dart:async';

import 'package:flutter/services.dart';

import '../../core/app_dictation_focus.dart';
import 'desktop_host.dart';

/// Only a positive refusal *before* dispatch permits another insertion.
/// A lost acknowledgement must never cause a duplicate paste.
enum InsertionResult { inserted, notSent, uncertain }

/// Captures a destination at the user's gesture, before provider cleanup.
/// A later focus change may invalidate it, but can never replace it.
final class DesktopInsertion {
  // A manual stop without an initial editor is distinct from confirmation
  // of a waiting draft, which uses the empty string on both hosts.
  static const withoutField = 'unbound';

  // These are pre-dispatch refusals. An unknown reply must never allow a
  // second attempt, since the text may already have reached the field.
  static const clipboardRefusals = {'pasteInspect', 'pasteRich'};

  DesktopInsertion.atStop(
    this._original, {
    required bool automatic,
    AppInsertion? initialField,
  }) {
    _local = automatic ? initialField : AppInsertion.capture();
    _target = automatic ? Future.value(_original) : _prepare(_original);
  }

  DesktopInsertion.atConfirmation() : this.atStop('', automatic: false);

  late final AppInsertion? _local;
  final String _original;
  late final Future<String> _target;
  bool _closed = false;
  bool _used = false;
  String? _notice;

  String? get notice => _notice;

  Future<String> _prepare(String original) async {
    try {
      return await DesktopHost.channel.invokeMethod<String>(
            'prepare',
            original,
          ) ??
          '';
    } on PlatformException catch (error) {
      // Only a fixed reason code is shown. Never retain system error details.
      _notice = switch (error.code) {
        'unsupportedSelection' ||
        'pasteRequired' ||
        'pasteDisabled' => error.code,
        final code when clipboardRefusals.contains(code) => code,
        _ => null,
      };
      return '';
    } on Exception {
      // Preparing a field is read-only with respect to text.
      return '';
    }
  }

  // Read a pending draft only after the asynchronous destination check. A
  // cancelled or expired draft must not survive in that request's closure.
  Future<InsertionResult> insert(
    String? Function() draft, {
    required bool clipboard,
  }) async {
    if (_closed || _used) return InsertionResult.uncertain;
    _used = true;
    final id = await _target;
    if (_closed || id.isEmpty) return InsertionResult.notSent;
    if (id == AppDictationFocus.id) {
      if (_local == null || !await _active() || _closed) {
        return InsertionResult.notSent;
      }
      final text = draft();
      if (text == null || text.isEmpty) return InsertionResult.notSent;
      return _local.insert(text)
          ? InsertionResult.inserted
          : InsertionResult.notSent;
    }
    final text = draft();
    if (text == null || text.isEmpty) return InsertionResult.notSent;
    try {
      final result = await DesktopHost.channel.invokeMethod<String>('commit', {
        'id': id,
        'text': text,
        'clipboard': clipboard,
      });
      if (clipboardRefusals.contains(result)) {
        _notice = result;
        return InsertionResult.notSent;
      }
      return switch (result) {
        'inserted' => InsertionResult.inserted,
        'notSent' => InsertionResult.notSent,
        _ => InsertionResult.uncertain,
      };
    } on Exception {
      return InsertionResult.uncertain;
    }
  }

  Future<bool> _active() async {
    try {
      return await DesktopHost.channel.invokeMethod<bool>(
            'validate',
            AppDictationFocus.id,
          ) ==
          true;
    } on Exception {
      return false;
    }
  }

  static Future<void> release(String id) async {
    if (id.isEmpty || id == AppDictationFocus.id || id == withoutField) return;
    try {
      await DesktopHost.channel.invokeMethod<void>('end', id);
    } on Exception {
      // The window host may have shut down already.
    }
  }

  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    _local?.close();
    final original = release(_original);
    final target = await _target;
    if (target != _original) await release(target);
    await original;
  }
}
