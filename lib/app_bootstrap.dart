import 'dart:async';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' hide AsyncError;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'core/l10n/device_language.dart';
import 'core/platform.dart';
import 'data/database/app_database.dart';
import 'data/database/legacy_audio_repair.dart';
import 'data/database/legacy_preferences_migrator.dart';
import 'data/models/app_settings.dart';
import 'data/models/remote_provider.dart';
import 'data/models/transcript_note.dart';
import 'data/repositories/read_preferences.dart';
import 'data/repositories/settings_repository.dart';
import 'services/desktop/window_host.dart';
import 'services/storage/audio_cache_manager.dart';
import 'services/storage/desktop_reset.dart';
import 'services/storage/keyring_failure.dart';
import 'services/storage/legacy_shared_audio.dart';
import 'state/app_shutdown.dart';
import 'state/notes_controller.dart';
import 'state/providers.dart';
import 'ui/screens/startup/bootstrap_status.dart';
import 'ui/screens/startup/launch_transition.dart';

/// Fully initialized application dependencies and synchronous seed state.
final class AppBootstrapData {
  const AppBootstrapData({
    required this.database,
    required this.settings,
    required this.connections,
    required this.notes,
    required this.cacheManager,
    this.lifecycle = (
      runMaintenance: null,
      ownsDatabase: false,
      recoverPendingAudioDeletes: false,
    ),
  });

  final AppDatabase database;
  final AppSettings settings;
  final Map<RemoteProviderId, bool> connections;
  final List<TranscriptNote> notes;
  final AudioCacheManager cacheManager;
  final ({
    Future<void> Function()? runMaintenance,
    bool ownsDatabase,
    bool recoverPendingAudioDeletes,
  })
  lifecycle;
}

final class BootstrapShutdown {
  const BootstrapShutdown({
    required this.drain,
    required this.finish,
    this.reset,
  });

  final Future<void> Function(ProviderContainer) drain;
  final Future<void> Function() finish;
  final DesktopReset? reset;
}

/// Mounts the startup view and exposes dependencies once loading succeeds.
Future<void> runBootstrappedApp({
  required Widget app,
  Future<AppBootstrapData> Function()? loadBootstrap,
  bool recoverPendingAudioDeletes = true,
  bool enforceAudioCacheQuota = true,
  BootstrapShutdown? shutdown,
}) async {
  WidgetsFlutterBinding.ensureInitialized();
  final gate = _BootstrapGate(
    app: app,
    load:
        loadBootstrap ??
        () => loadAppBootstrap(
          recoverPendingAudioDeletes: recoverPendingAudioDeletes,
          enforceAudioCacheQuota: enforceAudioCacheQuota,
        ),
    shutdown: shutdown,
  );
  runApp(isDesktop ? withDesktopMotion(gate) : gate);
}

Widget withDesktopMotion(Widget child) => ValueListenableBuilder<bool>(
  valueListenable: WindowHost.reducedMotion,
  child: child,
  builder: (context, reduced, app) {
    final media = MediaQuery.of(context);
    return MediaQuery(
      data: media.copyWith(
        disableAnimations: reduced || media.disableAnimations,
      ),
      child: app!,
    );
  },
);

class _BootstrapGate extends StatefulWidget {
  const _BootstrapGate({
    required this.app,
    required this.load,
    required this.shutdown,
  });

  final Widget app;
  final Future<AppBootstrapData> Function() load;
  final BootstrapShutdown? shutdown;

  @override
  State<_BootstrapGate> createState() => _BootstrapGateState();
}

class _BootstrapGateState extends State<_BootstrapGate> {
  AppBootstrapData? _bootstrap;
  ProviderContainer? _container;
  AppLifecycleListener? _lifecycle;
  Future<void>? _maintenance;
  Future<void>? _closing;
  late Future<void> _attempt;
  bool _failed = false;
  bool _keyringUnavailable = false;
  bool _detached = false;
  bool _resetting = false;
  bool _resetFailed = false;

  @override
  void initState() {
    super.initState();
    _attempt = _load();
    if (widget.shutdown != null) {
      _lifecycle = AppLifecycleListener(onDetach: _detach);
    }
  }

  Future<void> _load() async {
    try {
      final reset = widget.shutdown?.reset;
      if (reset != null) await reset.resume();
      final data = await widget.load();
      if (mounted && _closing == null) {
        setState(() => _bootstrap = data);
      } else {
        _bootstrap = data;
      }
    } on Object catch (error) {
      if (!mounted || _closing != null) return;
      setState(() {
        _failed = true;
        _keyringUnavailable = _keyringFailed(error);
      });
    }
  }

  static bool _keyringFailed(Object error) {
    // Record.wait wraps a failed credential read. Don't mask a simultaneous
    // failure to load the settings database with advice about the keyring.
    final cause = switch (error) {
      ParallelWaitError(errors: (null, AsyncError(error: final failure))) =>
        failure,
      _ => error,
    };
    return isKeyringFailure(cause);
  }

  void _retry() {
    if (!_failed || _closing != null) return;
    setState(() => _failed = false);
    _attempt = _load();
  }

  void _attachMaintenance(BuildContext context, AppBootstrapData data) {
    if (_container != null) return;
    final container = ProviderScope.containerOf(context, listen: false);
    _container = container;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _closing == null) {
        _maintenance = _runMaintenance(data, container);
        unawaited(_maintenance);
      }
    });
  }

  Future<void> _runMaintenance(
    AppBootstrapData data,
    ProviderContainer container,
  ) async {
    final maintenance = data.lifecycle.runMaintenance;
    try {
      await Future.wait<void>([
        if (maintenance != null) Future<void>.sync(maintenance),
        if (data.lifecycle.recoverPendingAudioDeletes)
          container
              .read(notesControllerProvider.notifier)
              .recoverPendingAudioDeletions(),
      ]);
    } catch (_) {
      // Maintenance can retry on another startup.
    }
  }

  Future<void> _requestClose() => _closing ??= _close();

  Future<void> _reset() async {
    final shutdown = widget.shutdown!;
    final reset = shutdown.reset!;
    final data = _bootstrap!;
    if (_closing != null || !data.lifecycle.ownsDatabase) {
      throw StateError('Cannot reset an unowned database');
    }
    await reset.begin();
    if (!mounted || _closing != null) return;
    _closing = _erase(shutdown, data);
    await _closing;
  }

  Future<void> _erase(BootstrapShutdown shutdown, AppBootstrapData data) async {
    try {
      await _maintenance;
      final container = _container!;
      await shutdown.drain(container);
      await drainResetWrites(container);
      // Unmount the reader and release playback and provider subscriptions
      // before removing files. A failed reset resumes before the next load.
      if (!mounted) return;
      setState(() => _resetting = true);
      await WidgetsBinding.instance.endOfFrame;
      await data.database.close();
      await shutdown.reset!.resume();
      await shutdown.finish();
    } on Object {
      if (!mounted) return;
      setState(() {
        _resetting = true;
        _resetFailed = true;
      });
    }
  }

  Future<void> _close() async {
    final shutdown = widget.shutdown;
    await _attempt;
    final container = _container;
    try {
      if (shutdown != null && container != null) {
        await shutdown.drain(container);
      }
    } catch (_) {
      // Dismissal still releases the owned database.
    }
    await _maintenance;
    final data = _bootstrap;
    if (data != null && data.lifecycle.ownsDatabase) {
      await _closeDatabase(data.database);
    }
    if (!_detached && mounted) await shutdown?.finish();
  }

  void _detach() {
    _detached = true;
    unawaited(_requestClose());
  }

  @override
  void dispose() {
    _lifecycle?.dispose();
    _detach();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_resetting) {
      return BootstrapStatus(
        failed: _resetFailed,
        resetFailed: _resetFailed,
        retry: () => unawaited(widget.shutdown!.finish()),
      );
    }
    if (widget.shutdown != null && !isDesktop) return _page();
    final loading = _bootstrap == null && !_failed;
    return LaunchTransition(
      animate: !_failed,
      loading: loading && isDesktop ? _page() : null,
      child: loading ? null : _page(),
    );
  }

  Widget _page() {
    final data = _bootstrap;
    if (data == null || (_closing != null && _container == null)) {
      return BootstrapStatus(
        failed: _failed,
        keyringUnavailable: _keyringUnavailable,
        retry: _retry,
        close: widget.shutdown == null || isDesktop ? null : _requestClose,
      );
    }
    return ProviderScope(
      overrides: [
        databaseProvider.overrideWithValue(data.database),
        initialSettingsProvider.overrideWithValue(data.settings),
        initialConnectionsProvider.overrideWithValue(data.connections),
        initialNotesProvider.overrideWithValue(data.notes),
        audioCacheManagerProvider.overrideWithValue(data.cacheManager),
        if (widget.shutdown != null)
          closeBootstrappedAppProvider.overrideWithValue(_requestClose),
        if (widget.shutdown?.reset != null)
          resetDesktopProvider.overrideWithValue(_reset),
      ],
      child: Builder(
        builder: (context) {
          _attachMaintenance(context, data);
          return widget.app;
        },
      ),
    );
  }
}

/// Opens Drift and loads the state needed to mount the main app surface.
Future<AppBootstrapData> loadAppBootstrap({
  AppDatabase? database,
  SharedPreferences? preferences,
  FlutterSecureStorage secureStorage = const FlutterSecureStorage(),
  AudioCacheManager? cacheManager,
  bool recoverPendingAudioDeletes = true,
  bool enforceAudioCacheQuota = true,
}) async {
  final resolvedDatabase = database ?? AppDatabase.defaults();
  try {
    final legacyPreferences = preferences ?? await readPreferences();
    final defaultLanguage = deviceLanguage;
    final migrator = legacyPreferences == null
        ? null
        : LegacyPreferencesMigrator(
            database: resolvedDatabase,
            preferences: legacyPreferences,
            defaultLanguage: defaultLanguage,
            secureStorage: secureStorage,
          );
    final cleanupLegacyCredentials = await migrator?.migrate() ?? false;
    final settingsRepository = SettingsRepository(
      resolvedDatabase,
      secureStorage: secureStorage,
      defaultLanguage: defaultLanguage,
    );
    final resolvedCacheManager = cacheManager ?? AudioCacheManager();
    // A repair completed before a delayed import could miss its recordings.
    if (migrator != null) {
      await repairLegacyRecordings(
        resolvedDatabase,
        resolvedCacheManager.ownsLegacyRecording,
      );
    }
    if (Platform.isAndroid && recoverPendingAudioDeletes) {
      await repairLegacySharedAudio(resolvedDatabase, resolvedCacheManager);
    }
    // Both the main app and the share engine need these independent stores.
    // Start only once migration and repair have settled.
    final (settings, connections) = await (
      settingsRepository.load(),
      settingsRepository.connectedProviders(),
    ).wait;
    return AppBootstrapData(
      database: resolvedDatabase,
      settings: settings,
      connections: connections,
      notes: const [],
      cacheManager: resolvedCacheManager,
      lifecycle: (
        ownsDatabase: database == null,
        recoverPendingAudioDeletes: recoverPendingAudioDeletes,
        runMaintenance: () async {
          await Future.wait<void>([
            if (cleanupLegacyCredentials)
              migrator!.cleanupObsoleteCredentials(),
            resolvedCacheManager.cleanup(enforceQuota: enforceAudioCacheQuota),
          ]);
        },
      ),
    );
  } catch (_) {
    if (database == null) await _closeDatabase(resolvedDatabase);
    rethrow;
  }
}

Future<void> _closeDatabase(AppDatabase database) async {
  try {
    await database.close();
  } catch (_) {
    // A connection that failed to open may also fail to close.
  }
}
