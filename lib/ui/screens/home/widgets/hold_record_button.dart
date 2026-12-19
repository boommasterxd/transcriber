import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/theme/app_icons.dart';
import '../../../../core/toast.dart';
import '../../../../state/recording_controller.dart';
import '../../../navigation.dart';
import '../../record/record_transition.dart';
import '../../../widgets/buttons.dart';
import '../../../widgets/record_hold.dart';
import '../../../widgets/recording_slide.dart';
import '../../record/record_screen.dart';

class HoldRecordButton extends ConsumerStatefulWidget {
  const HoldRecordButton({required this.strings, this.dock, super.key});
  final AppStrings strings;
  final BuildContext? dock;

  @override
  ConsumerState<HoldRecordButton> createState() => _HoldRecordButtonState();
}

class _HoldRecordButtonState extends ConsumerState<HoldRecordButton>
    with WidgetsBindingObserver, SingleTickerProviderStateMixin {
  late final _entry = AnimationController(vsync: this);
  final _preview = OverlayPortalController();
  GlobalKey? _screen;
  late RecordOrigin _origin;
  late RecordingSlide _slide;
  RecordingController? _capture;
  bool _opening = false;
  bool _finishing = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed && !_finishing) _cancel();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    if (!_finishing) {
      _discard();
    } else if (_screen != null) {
      _origin.pane?.parent = kAlwaysDismissedAnimation;
    }
    _entry.dispose();
    super.dispose();
  }

  bool get _current => mounted && ModalRoute.of(context)?.isCurrent == true;

  Future<void> _start() async {
    if (_opening || _capture != null || !_current) return;
    final capture = ref.read(recordingControllerProvider.notifier);
    _capture = capture;
    _opening = true;
    try {
      final started = await capture.start();
      if (!mounted || _capture == null || !_current) return;
      if (!started) {
        // A permission explanation can open immediately. The old pointer must
        // never start recording later when the system permission is granted.
        _capture = null;
        unawaited(
          AppNavigator.openRecord(
            context,
            RecordOrigin.from(context, widget.dock),
          ),
        );
        return;
      }
      // Navigator.push cancels pointers already down. Keep the gesture in its
      // original route until lift, then move this same screen into navigation.
      _origin = RecordOrigin.from(context, widget.dock);
      _slide = RecordingSlide();
      _screen = GlobalKey();
      _entry.duration = _origin.duration(context);
      _origin.pane?.parent = _entry;
      _preview.show();
      _entry.forward(from: 0);
      unawaited(HapticFeedback.lightImpact());
    } catch (_) {
      if (_capture != null) _failed();
    } finally {
      _opening = false;
      if (!_current && mounted) _cancel();
    }
  }

  void _move(Offset position) {
    if (_screen != null && !_finishing && _slide.reach(position)) {
      unawaited(_stop(pause: true));
    }
  }

  Future<void> _stop({bool pause = false}) async {
    final capture = _capture;
    if (capture == null || _finishing) return;
    if (_opening || !_current) return _cancel();
    _finishing = true;
    final release = !pause && ref.read(recordingControllerProvider).active
        ? _slide
        : null;
    try {
      if (pause) {
        if (!await capture.pauseHold() && mounted) {
          showAppToast(widget.strings.recFailure, isError: true);
        }
      } else {
        await capture.finishHold(transcribe: release != null);
      }
      if (_capture == null) return;
      if (!mounted || !_current) {
        if (mounted) _preview.hide();
        _discard();
        return;
      }
      final hold = (key: _screen!, progress: _entry.value, release: release);
      _entry.stop();
      _preview.hide();
      _screen = null;
      _capture = null;
      unawaited(AppNavigator.openRecord(context, _origin, fromHold: hold));
    } catch (_) {
      _failed();
    } finally {
      _finishing = false;
    }
  }

  void _failed() {
    _cancel();
    if (mounted) showAppToast(widget.strings.recStartFailure, isError: true);
  }

  void _cancel() {
    if (mounted && _preview.isShowing) {
      _entry.stop();
      _preview.hide();
    }
    _discard();
  }

  void _discard() {
    final capture = _capture;
    if (_screen != null) _origin.pane?.parent = kAlwaysDismissedAnimation;
    _capture = null;
    _screen = null;
    if (capture != null) unawaited(capture.cancel().catchError((Object _) {}));
  }

  @override
  Widget build(BuildContext context) => OverlayPortal(
    controller: _preview,
    overlayChildBuilder: (context) => BlockSemantics(
      child: AbsorbPointer(
        child: MediaQuery(
          // The portal inherits the library's already consumed safe insets.
          data: MediaQuery.of(Overlay.of(context).context),
          child: RecordScreen(
            key: _screen,
            animation: _entry,
            origin: _origin,
            slide: _slide,
            onHoldCancel: _cancel,
          ),
        ),
      ),
    ),
    child: RecordHold(
      start: _start,
      slide: (startArea: null, onMove: _move),
      stop: _stop,
      cancel: _cancel,
      child: PillButton(
        icon: AppIcons.mic,
        label: widget.strings.tabRecord,
        onTap: () {
          if (_capture == null && !_opening && _current) {
            AppNavigator.openRecord(
              context,
              RecordOrigin.from(context, widget.dock),
              capture: ref.read(recordingControllerProvider.notifier),
            );
          }
        },
      ),
    ),
  );
}
