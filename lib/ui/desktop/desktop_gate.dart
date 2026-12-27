import 'dart:async';
import 'dart:collection';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/app_dictation_focus.dart';
import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_icons.dart';
import '../../core/toast.dart';
import '../../services/desktop/desktop_host.dart';
import '../../services/storage/managed_audio_file.dart';
import '../../state/app_shutdown.dart';
import '../../state/update_controller.dart';
import '../../data/models/app_release.dart';
import '../../services/updates/desktop_download.dart';
import '../../state/desktop_controller.dart';
import '../../state/desktop_dictation.dart';
import '../../state/processing_controller.dart';
import '../../state/providers.dart';
import '../../state/recording_controller.dart';
import '../../state/settings_controller.dart';
import '../../state/wayland_paste_controller.dart';
import '../screens/share/share_overlay_sheet.dart';
import '../screens/home/audio_import.dart';
import '../widgets/app_dialog.dart';
import 'desktop_pill.dart';
import 'desktop_routes.dart';
import 'desktop_shortcut_label.dart';
import 'shortcut_capture.dart';

/// The native host survives navigation and delivers both cold and warm opens.
/// Preserve dialogs, unsaved work and recordings. Only replace saved results.
class DesktopGate extends ConsumerStatefulWidget {
  const DesktopGate({
    this.onLaunch,
    required this.ready,
    required this.child,
    super.key,
  });

  final VoidCallback? onLaunch;
  final bool ready;
  final Widget child;

  @override
  ConsumerState<DesktopGate> createState() => _DesktopGateState();
}

class _DesktopGateState extends ConsumerState<DesktopGate>
    with WidgetsBindingObserver {
  final _pending = Queue<String>();
  final _pill = DesktopPill();
  late final _dictation = DesktopDictation(
    ref.read(settingsRepositoryProvider),
    clientFactory: ref.read(desktopClientFactoryProvider),
  );
  DesktopOptions? _options;
  bool _inApp = false;
  bool _opening = false;
  bool _previewing = false;
  // A saved processing page can remain behind several preview dialogs.
  // The shared processing controller no longer owns it after the first one.
  final _savedPages = Expando<bool>();
  bool _recording = false;
  bool _quitting = false;
  bool _resetting = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    FocusManager.instance.addListener(_appFocus);
    desktopRoutes.changed = _scheduleOpen;
    desktopRoutes.installUpdate = _installUpdate;
    desktopRoutes.requestQuit = _requestQuit;
    desktopRoutes.restart = () => _requestQuit(restart: true);
    desktopRoutes.reset = _reset;
    _dictation.addListener(_present);
    DesktopHost.channel.setMethodCallHandler(_request);
    unawaited(_ready());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) => _appFocus();

  void _appFocus() {
    final active =
        widget.ready &&
        !_recording &&
        WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed &&
        AppDictationFocus.current != null;
    if (_inApp == active) return;
    _inApp = active;
    _fieldFocus(active);
  }

  void _fieldFocus(bool active) {
    if (active) _dictation.dismissNotice();
    final autoPin = !_recording && _options?.preferences.keepVisible == true;
    if (!active || autoPin) _dictation.pin(active);
  }

  Future<void> _ready() async {
    await cleanUpdateCache();
    if (!mounted) return;
    try {
      final paths = await DesktopHost.channel.invokeListMethod<String>(
        'ready',
        {
          ...DesktopPill.trayLabels(ref.read(stringsProvider)),
          'setup': !widget.ready,
        },
      );
      if (!mounted || paths == null) return;
      if (paths.isEmpty && widget.ready) widget.onLaunch?.call();
      for (final path in paths) {
        _enqueue(path);
      }
    } on Exception {
      if (mounted) {
        showAppToast(ref.read(stringsProvider).setupReadFailed, isError: true);
      }
    }
  }

  void _enqueue(String path) {
    if (_pending.length >= 8 || path.isEmpty || path.length > 32768) {
      showAppToast(ref.read(stringsProvider).audioImportFailed, isError: true);
      return;
    }
    _pending.add(path);
    _scheduleOpen();
  }

  bool get _unsavedAudio {
    if (_recording || _previewing) return true;
    final state = ref.read(processingControllerProvider);
    if (state.running || state.hasError) return true;
    final audio = desktopRoutes.top?.settings.arguments;
    if (audio is! ManagedAudioFile || _savedPages[audio] == true) return false;
    if (!ref.read(processingControllerProvider.notifier).hasSaved(audio)) {
      return true;
    }
    _savedPages[audio] = true;
    return false;
  }

  bool get _canOpen {
    if (!mounted || _pending.isEmpty || !widget.ready || _quitting) {
      return false;
    }
    final route = desktopRoutes.top;
    return route is PageRoute && route.isCurrent && !_unsavedAudio;
  }

  Future<void> _reset() async {
    if (_quitting ||
        _opening ||
        _recording ||
        ref.read(desktopProvider.notifier).saving) {
      throw StateError('Busy');
    }
    _resetting = true;
    _quitting = true;
    try {
      await _dictation.cancel();
      if (!mounted) return;
      await ref.read(resetDesktopProvider)();
    } finally {
      _resetting = false;
      _quitting = false;
    }
  }

  bool get _hasLiveWork =>
      _unsavedAudio || _dictation.active || _dictation.waiting;

  bool get _restartBlocked =>
      _hasLiveWork ||
      _opening ||
      _pending.isNotEmpty ||
      ref.read(desktopProvider.notifier).saving;

  Future<void> _installUpdate() async {
    if (_quitting || _restartBlocked) {
      showAppToast(ref.read(stringsProvider).desktopUpdateBusy, isError: true);
      return;
    }
    final nav = Navigator.of(context, rootNavigator: true);
    final blocker = AppProgressDialogRoute(
      context: context,
      label: ref.read(stringsProvider).desktopUpdating,
      icon: AppIcons.monitorDown,
    );
    _quitting = true;
    unawaited(nav.push(blocker));
    try {
      final package = ref.read(updateProvider).latest.package;
      await ref.read(updateProvider.notifier).installOnDesktop(() async {
        if (!mounted) return;
        final close = ref.read(closeBootstrappedAppProvider);
        if (package == ReleasePackage.windows) {
          await close();
        } else {
          await DesktopHost.restartAfter(close, updated: true);
        }
      });
    } finally {
      if (nav.mounted && blocker.isActive) nav.removeRoute(blocker);
      if (mounted) {
        _quitting = false;
        _scheduleOpen();
      }
    }
  }

  Future<void> _requestQuit({bool restart = false}) async {
    if (_quitting) return;
    if (restart && _restartBlocked) {
      showAppToast(ref.read(stringsProvider).desktopRestartBusy);
      return;
    }
    _quitting = true;
    var closing = false;
    try {
      if (_hasLiveWork) {
        await DesktopHost.channel.invokeMethod<void>('presentMain');
        if (!mounted) return;
        final accepted = await confirmDesktopQuit(
          context,
          ref.read(stringsProvider),
        );
        if (!accepted || !mounted) return;
      }
      await _dictation.cancel();
      if (!mounted) return;
      final close = ref.read(closeBootstrappedAppProvider);
      if (restart) {
        await DesktopHost.restartAfter(close);
      } else {
        await close();
      }
      closing = true;
    } on Exception {
      if (mounted) {
        showAppToast(ref.read(stringsProvider).errorTitle, isError: true);
      }
    } finally {
      if (!closing) {
        _quitting = false;
        if (mounted) _scheduleOpen();
      }
    }
  }

  void _scheduleOpen() {
    if (_opening || !_canOpen) return;
    _opening = true;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      try {
        if (_canOpen) await _openNext();
      } finally {
        _opening = false;
        _scheduleOpen();
      }
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  Future<void> _openNext() async {
    final cache = ref.read(audioCacheManagerProvider);
    final busy = pendingAudioImport(cache);
    if (busy != null) return busy;
    final route = desktopRoutes.top! as PageRoute;
    final target = route.subtreeContext;
    if (target == null || !target.mounted) return;
    final picker = ref.read(audioImportPickerProvider);
    final path = _pending.first;
    var started = false;
    await startAudioImport(
      target,
      cacheManager: cache,
      readSettings: () =>
          ref.read(settingsControllerProvider.notifier).readCurrent(),
      picker: () => picker.openDesktopFile(path, shared: true),
      starter: (context, request) {
        started = true;
        _previewing = true;
        return presentShareSheet(
          context: context,
          audio: request.audio,
          fileName: request.fileName,
        ).whenComplete(() {
          _previewing = false;
          _scheduleOpen();
        });
      },
    );
    if (started || route.isCurrent) _pending.removeFirst();
  }

  void _start(String id, {required bool click}) {
    final options = _options;
    if (options == null || _recording || !widget.ready || _quitting) {
      _dictation.busy(id);
      return;
    }
    if (!click && id == AppDictationFocus.id && !AppDictationFocus.inEditor) {
      id = '';
    }
    if (_missingField(id)) return;
    _dictation.press(
      id,
      captureProvider: ref.read(settingsControllerProvider).asrProvider,
      clipboard: options.preferences.clipboard,
      click: click,
    );
  }

  Future<void> _request(MethodCall call) async {
    if (!mounted || _resetting) return;
    if (ShortcutCapture.handle(call, ref)) return;
    final argument = call.arguments;
    switch (call.method) {
      case 'requestQuit':
        await _requestQuit();
      case 'openAudio':
        if (argument is String) _enqueue(argument);
      case 'fieldEntered':
        _fieldFocus(true);
      case 'fieldLeft':
        if (!_inApp) _fieldFocus(false);
      case 'pasteRenewed':
        if (argument is String) {
          await ref.read(waylandPasteProvider.notifier).renewed(argument);
        }
      case 'bindingsChanged':
        if (argument is Map && _options != null) {
          ref
              .read(desktopProvider.notifier)
              .shortcutsChanged(Map<String, String>.from(argument));
        }
      default:
        await _dictationRequest(call.method, argument);
    }
  }

  bool _missingField(Object? target) {
    if (target != AppDictationFocus.id) return false;
    if (AppDictationFocus.current != null) return false;
    _dictation.targetNotice('noField');
    return true;
  }

  Future<void> _dictationRequest(String method, Object? argument) async {
    switch (method) {
      case 'press' || 'click':
        if (argument is String) _start(argument, click: method == 'click');
      case 'release':
        if (argument is int) _dictation.release(argument);
      case 'finish':
        _dictation.finish();
      case 'insert':
        if (!_quitting && widget.ready) {
          await _dictation.confirm(
            clipboard: _options?.preferences.clipboard == true,
          );
        }
      case 'dismiss':
        _dictation.dismissNotice();
      case 'cancel':
        await _dictation.cancel();
      case 'pause':
        _dictation.pause();
      case 'show':
        if (!_dictation.pinned && _missingField(argument)) return;
        _dictation.pin(!_dictation.pinned);
      default:
        await _accessRequest(method);
    }
  }

  bool get _canOfferPaste =>
      !_quitting && _options?.preferences.clipboard == true;

  Future<void> _accessRequest(String method) async {
    switch (method) {
      case 'shortcutPause' || 'shortcutDiscard':
        if (!_quitting) await _dictation.shortcut(method);
      case 'overlayUnavailable':
        showAppToast(ref.read(stringsProvider).desktopNoOverlay, isError: true);
      case 'editorHidden':
        // Opening help here would raise the library over the target editor.
        // The user can open it explicitly from setup or Dictation settings.
        if (_dictation.notice != 'pastePrompt') {
          _dictation.noticeWhenIdle(method);
        }
      case 'pasteDisabled' ||
          'noField' ||
          'unsupportedSelection' ||
          'pasteInspect' ||
          'pasteRich':
        _dictation.targetNotice(method);
      case 'pasteRequired':
        if (_dictation.notice != 'pastePrompt' && _canOfferPaste) {
          _dictation.targetNotice('pasteOffer');
        }
      case 'pasteDismiss':
        _dictation.dismissOffer();
      case 'pasteAllow':
        await _allowFromPill();
      case 'pasteClosed':
        ref.read(waylandPasteProvider.notifier).closed();
      default:
        throw MissingPluginException();
    }
  }

  Future<void> _allowFromPill() async {
    if (_dictation.notice != 'pasteOffer' || !_canOfferPaste) {
      return;
    }
    _dictation.targetNotice('pastePrompt');
    final granted = await ref
        .read(waylandPasteProvider.notifier)
        .change(true, fromPill: true);
    if (!mounted || _quitting || _dictation.notice != 'pastePrompt') return;
    _dictation.targetNotice(granted ? 'pasteReady' : 'pasteDenied');
  }

  void _present() {
    if (mounted) _pill.present(_dictation);
  }

  void _configure(DesktopOptions options, AppStrings strings) {
    // Allow granting and revoking paste access in setup without arming dictation.
    _dictation.reducedMotion = MediaQuery.disableAnimationsOf(context);
    _pill.configure(
      context,
      strings,
      options: options,
      recording: _recording,
      setup: !widget.ready,
    );
    if (!widget.ready) return;
    final old = _options?.preferences;
    _options = options;
    final value = options.preferences;
    if (old?.keepVisible == true && !value.keepVisible) _dictation.pin(false);
    _present();
  }

  void _refresh() {
    if (widget.ready) {
      _recording = ref.read(recordingControllerProvider).path != null;
      _scheduleOpen();
    }
    final options = ref.read(desktopProvider).asData?.value;
    if (options != null) _configure(options, ref.read(stringsProvider));
  }

  @override
  Widget build(BuildContext context) {
    listenToDesktopOptions(ref, _refresh);
    ref.listen(stringsProvider, (_, _) => _refresh());
    if (widget.ready) {
      ref.read(waylandPasteProvider);
      ref.listen(processingControllerProvider, (_, _) => _scheduleOpen());
      ref.listen(
        recordingControllerProvider.select((value) => value.path != null),
        (_, _) => _refresh(),
      );
    }
    _refresh();
    return Listener(
      onPointerDown: (_) => _dictation.dismissNotice(),
      child: widget.child,
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    FocusManager.instance.removeListener(_appFocus);
    desktopRoutes.changed = null;
    desktopRoutes.requestQuit = null;
    desktopRoutes.restart = null;
    desktopRoutes.installUpdate = null;
    desktopRoutes.reset = null;
    DesktopHost.channel.setMethodCallHandler(null);
    _dictation.removeListener(_present);
    _dictation.dispose();
    super.dispose();
  }
}
