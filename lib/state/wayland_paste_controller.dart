import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../services/desktop/desktop_host.dart';
import '../services/desktop/paste_grant.dart';

enum PasteAccess { unsupported, off, denied, once, remembered, storageError }

final waylandPasteProvider =
    AsyncNotifierProvider<WaylandPasteController, PasteAccess>(
      WaylandPasteController.new,
    );

/// Remembering access never opens a session. Only a verified insertion can
/// redeem the single-use token. Serialize rotation with revocation and reset.
final class WaylandPasteController extends AsyncNotifier<PasteAccess> {
  int _revision = 0;
  Future<void> _writes = Future.value();
  static const _storage = FlutterSecureStorage();

  Future<void> get pendingWrites => _writes;

  @override
  Future<PasteAccess> build() async {
    if (!Platform.isLinux) return PasteAccess.unsupported;
    final revision = _revision;
    final active = await DesktopHost.channel.invokeMethod<bool>('pasteAccess');
    if (active == null) return PasteAccess.unsupported;
    if (active) return PasteAccess.once;
    final token = await _storage.read(key: pasteGrantKey);
    if (!ref.mounted || revision != _revision || token == null) {
      return PasteAccess.off;
    }
    final ready = await DesktopHost.channel.invokeMethod<bool>(
      'pasteAccess',
      token,
    );
    return ready == true && revision == _revision
        ? PasteAccess.remembered
        : PasteAccess.off;
  }

  Future<void> _store(String? token) {
    final write = _writes.then((_) async {
      if (token == null) {
        await _storage.delete(key: pasteGrantKey);
      } else {
        await _storage.write(key: pasteGrantKey, value: token);
      }
      if (await _storage.read(key: pasteGrantKey) != token) {
        throw const FormatException('Access storage unavailable');
      }
    });
    _writes = write.catchError((Object _) {});
    return write;
  }

  Future<bool> change(bool enabled, {bool fromPill = false}) async {
    if (state.isLoading || state.value == PasteAccess.unsupported) return false;
    final revision = ++_revision;
    state = const AsyncLoading();
    var next = PasteAccess.off;
    try {
      final result = await DesktopHost.channel.invokeMethod<Object>(
        'pasteAccess',
        enabled && fromPill ? const {'pill': true} : enabled,
      );
      if (!ref.mounted || revision != _revision) return false;
      if (!enabled) {
        await _store(null);
        next = PasteAccess.off;
      } else if (result is String) {
        return await _remember(result, revision);
      } else {
        next = result == true ? PasteAccess.once : PasteAccess.denied;
      }
    } on Exception {
      next = enabled ? PasteAccess.denied : PasteAccess.storageError;
    }
    if (!ref.mounted || revision != _revision) return false;
    state = AsyncData(next);
    return next == PasteAccess.once;
  }

  Future<void> renewed(String token) async {
    if (state.value != PasteAccess.remembered) return;
    await _remember(token, ++_revision);
  }

  Future<bool> _remember(String token, int revision) async {
    var next = PasteAccess.remembered;
    try {
      await _store(token);
    } on Exception {
      next = PasteAccess.storageError;
      if (ref.mounted && revision == _revision) {
        try {
          await DesktopHost.channel.invokeMethod<bool>('pasteAccess', false);
        } on Exception {
          // The host can already be shutting down during token rotation.
        }
      }
    }
    if (!ref.mounted || revision != _revision) return false;
    state = AsyncData(next);
    return next == PasteAccess.remembered;
  }

  void closed() {
    final revision = ++_revision;
    state = const AsyncData(PasteAccess.off);
    unawaited(
      _store(null).catchError((Object _) {
        if (ref.mounted && revision == _revision) {
          state = const AsyncData(PasteAccess.storageError);
        }
      }),
    );
  }
}
