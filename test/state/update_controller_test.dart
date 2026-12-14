import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:transcriber/data/models/app_release.dart';
import 'package:transcriber/services/updates/android_updates.dart';
import 'package:transcriber/services/updates/github_releases.dart';
import 'package:transcriber/state/app_version_provider.dart';
import 'package:transcriber/state/update_controller.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'a fresh main launch checks once without downloading or installing',
    () async {
      final flow = _Flow();
      final update = flow.controller;
      final found = await update.onLaunch(
        notice: () async {
          expect(flow.calls, isEmpty);
          return flow.container
              .read(updatePreferenceProvider.notifier)
              .save(true);
        },
      );
      expect(found?.version, '1.2.0');
      expect(await update.onLaunch(notice: _unexpectedNotice), isNull);
      expect(flow.calls, ['list']);
    },
  );

  test('a forwarded audio intent never checks for releases', () async {
    final flow = _Flow(main: false);
    expect(await flow.controller.onLaunch(notice: _unexpectedNotice), isNull);
    expect(flow.calls, isEmpty);
  });

  test('the first notice can defer the request', () async {
    final flow = _Flow();
    expect(await flow.controller.onLaunch(notice: () async => false), isNull);
    expect(flow.calls, isEmpty);
  });

  test(
    'disabling automatic checks persists and leaves manual refresh available',
    () async {
      final flow = _Flow();
      final container = flow.container;
      await container.read(updatePreferenceProvider.future);
      expect(
        await container.read(updatePreferenceProvider.notifier).save(false),
        isTrue,
      );
      container.invalidate(updatePreferenceProvider);
      expect(await container.read(updatePreferenceProvider.future), isFalse);
      expect(await flow.controller.onLaunch(notice: _unexpectedNotice), isNull);
      expect(flow.calls, isEmpty);
      await flow.controller.check();
      expect(flow.calls, ['list']);
    },
  );

  test(
    'granting access refreshes permission and never installs on resume',
    () async {
      final flow = _Flow();
      final update = flow.controller;
      await update.check();
      await update.download();
      expect(flow.stage, UpdateStage.permission);
      await update.install();
      await update.openSourceSettings();
      await update.refreshAccess();
      expect(flow.stage, UpdateStage.ready);
      expect(flow.calls, ['list', 'download', 'verify', 'settings', 'access']);
      await update.install();
      expect(flow.calls.last, 'install');
      expect(flow.stage, UpdateStage.ready);
      expect(
        flow.container.read(updateProvider).failure,
        UpdateFailure.cancelled,
      );
    },
  );
  _openingTests();
  _transferTests();
}

Future<bool> _unexpectedNotice() async {
  fail('No startup disclosure should be shown for this launch');
}

void _openingTests() {
  test(
    'opening after setup loads notes once even with concurrent visits',
    () async {
      final flow = _Flow();
      await flow.enable();
      final update = flow.controller;
      await Future.wait([update.onOpen(), update.onOpen()]);
      expect(flow.calls, ['list']);
      expect(
        flow.container.read(updateProvider).history.first.notes,
        'Details',
      );
      await update.check();
      expect(flow.calls, ['list', 'list']);
    },
  );

  test(
    'launch history is shared until exactly five minutes after success',
    () async {
      final flow = _Flow();
      await flow.enable();
      final update = flow.controller;
      await update.onLaunch(notice: _unexpectedNotice);
      expect(
        flow.container.read(updateProvider).history.first.notes,
        'Details',
      );
      flow.now = flow.now.add(const Duration(minutes: 4, seconds: 59));
      await update.onOpen();
      expect(flow.calls, ['list']);
      flow.now = flow.now.add(const Duration(seconds: 1));
      await update.onOpen();
      expect(flow.calls, ['list', 'list']);
      await update.onOpen();
      expect(flow.calls, ['list', 'list']);
    },
  );

  test(
    'opening never bypasses the initial notice or a disabled preference',
    () async {
      final flow = _Flow();
      await flow.controller.onOpen();
      await flow.container.read(updatePreferenceProvider.notifier).save(false);
      await flow.controller.onOpen();
      expect(flow.calls, isEmpty);
    },
  );

  test(
    'offline history stays readable but cannot authorize a download',
    () async {
      final flow = _Flow();
      await flow.enable();
      final update = flow.controller;
      await update.onOpen();
      flow.now = flow.now.add(const Duration(minutes: 5));
      flow.offline = true;
      await update.onOpen();
      final failed = flow.container.read(updateProvider);
      expect(failed.failure, UpdateFailure.network);
      expect(failed.history.first.notes, 'Details');
      expect(failed.releases, isEmpty);
      await update.download();
      flow.offline = false;
      await update.onOpen();
      expect(flow.calls, ['list', 'list', 'list']);
      expect(flow.stage, UpdateStage.listed);
    },
  );
}

void _transferTests() {
  test(
    'a visible previous release cannot start a transfer during refresh',
    () async {
      final flow = _Flow();
      final update = flow.controller;
      await update.check();
      final release = flow.container.read(updateProvider).latest;
      final refresh = update.check();
      final pending = flow.container.read(updateProvider);
      expect(pending.displayed.latest, same(release));
      expect(pending.stage, UpdateStage.checking);
      expect(pending.available, isFalse);
      await Future.wait([update.download(), update.install(), refresh]);
      expect(flow.calls, ['list', 'list']);
      expect(flow.container.read(updateProvider).refreshing, isFalse);
    },
  );

  test(
    'an active replaced asset can be cancelled but never installed',
    () async {
      final old = _release('1.2.0', 'b');
      final flow = _Flow()
        ..saved = UpdateTransfer(old, TransferPhase.downloading, 42);
      await flow.controller.check();
      expect(flow.container.read(updateProvider).transferring, old);
      await flow.controller.download();
      flow.saved = UpdateTransfer(old, TransferPhase.complete, 100);
      await flow.controller.refreshAccess();
      await flow.controller.install();
      expect(flow.stage, UpdateStage.listed);
      expect(flow.calls, ['list']);
    },
  );

  test('a background transfer rejoins without a second request or automatic install', () async {
    final flow = _Flow()..saved = _transfer(TransferPhase.downloading);
    await flow.controller.check();
    expect(flow.stage, UpdateStage.downloading);
    expect(flow.container.read(updateProvider).percent, 62);
    await flow.controller.download();
    expect(flow.calls, ['list']);
    flow.saved = _transfer(TransferPhase.complete);
    await flow.controller.refreshAccess();
    await flow.controller.download();
    expect(flow.stage, UpdateStage.permission);
    expect(flow.calls, ['list', 'verify']);
  });

  test('restores a complete cached APK offline and checks it before presenting install', () async {
    final flow = _Flow(offline: true)
      ..saved = _transfer(TransferPhase.complete);
    await flow.controller.check();
    expect(flow.stage, UpdateStage.permission);
    expect(flow.container.read(updateProvider).latest.notes, 'Details');
    expect(flow.calls, ['list', 'verify']);
  });

  test(
    'opening Updates restores local progress with automatic checks off',
    () async {
      final flow = _Flow()..saved = _transfer(TransferPhase.paused);
      await flow.container.read(updatePreferenceProvider.future);
      await flow.container.read(updatePreferenceProvider.notifier).save(false);
      expect(await flow.controller.onLaunch(notice: _unexpectedNotice), isNull);
      await flow.controller.refreshAccess();
      expect(flow.stage, UpdateStage.paused);
      expect(flow.calls, isEmpty);
      await flow.controller.download();
      expect(flow.calls, ['download', 'verify']);
    },
  );

  test('cancellation discards a paused transfer without downloading', () async {
    final flow = _Flow()..saved = _transfer(TransferPhase.paused);
    await flow.controller.check();
    await flow.controller.cancel();
    expect(flow.calls, ['list', 'cancel']);
    expect(flow.stage, UpdateStage.listed);
    expect(flow.saved, isNull);
  });

  test('a replaced or older APK is never offered for install', () async {
    for (final release in [_release('1.2.0', 'b'), _release('1.0.0', 'a')]) {
      final flow = _Flow()
        ..saved = UpdateTransfer(release, TransferPhase.complete, 100);
      await flow.controller.check();
      await flow.controller.install();
      expect(flow.stage, UpdateStage.listed);
      expect(flow.calls, ['list']);
    }
  });
}

AppRelease _release(String version, String hash) => AppRelease(
  version: version,
  published: DateTime.utc(2026),
  bytes: 3,
  digest: hash * 64,
  notes: 'Details',
);
UpdateTransfer _transfer(TransferPhase phase) => UpdateTransfer(
  _release('1.2.0', 'a'),
  phase,
  phase == TransferPhase.complete ? 100 : 62,
);

class _Flow extends AndroidUpdates {
  _Flow({this.main = true, this.offline = false}) {
    SharedPreferences.setMockInitialValues({});
    container = ProviderContainer(
      overrides: [
        appVersionProvider.overrideWith((_) async => '1.1.0+999'),
        updateProvider.overrideWith(
          () => UpdateController(
            platform: this,
            now: () => now,
            client: () => _Client(calls, offline),
          ),
        ),
        updateSupportProvider.overrideWith((_) async => true),
      ],
    );
    addTearDown(container.dispose);
  }

  Future<void> enable() async {
    await container.read(updatePreferenceProvider.future);
    await container.read(updatePreferenceProvider.notifier).save(true);
  }

  DateTime now = DateTime.utc(2026);
  bool offline;
  final bool main;
  final calls = <String>[];
  late final ProviderContainer container;
  UpdateController get controller => container.read(updateProvider.notifier);
  UpdateStage get stage => container.read(updateProvider).stage;

  @override
  Future<bool> startupAllowed() async => main;
  @override
  Future<void> openSourceSettings() async => calls.add('settings');
  UpdateTransfer? saved;

  @override
  Future<void> download(AppRelease release) async {
    calls.add('download');
    saved = _transfer(TransferPhase.complete);
  }

  @override
  Future<UpdateTransfer?> transfer({bool cancel = false}) async {
    if (cancel) {
      calls.add('cancel');
      saved = null;
    }
    return saved;
  }

  @override
  Future<bool> prepare(
    AppRelease release,
    String hash,
    UpdateAction action,
  ) async {
    calls.add(action.name);
    if (action == UpdateAction.install) throw UpdateFailure.cancelled;
    return calls.contains('settings');
  }
}

class _Client extends GitHubReleases {
  _Client(this.calls, this.offline);
  final List<String> calls;
  final bool offline;

  @override
  Future<List<AppRelease>> list() async {
    calls.add('list');
    if (offline) throw UpdateFailure.network;
    return [_release('1.2.0', 'a')];
  }
}
