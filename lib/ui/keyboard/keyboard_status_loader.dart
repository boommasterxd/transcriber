import 'dart:async';
import 'dart:ui' show ViewFocusEvent, ViewFocusState;

import 'package:material_ui/material_ui.dart';

import '../../services/dictation/dictation_platform.dart';

typedef KeyboardStatusActions = ({
  bool failed,
  VoidCallback refresh,
  Future<void> Function() enable,
  Future<void> Function() choose,
});

typedef KeyboardStatusContentBuilder = Widget Function(
  BuildContext context,
  KeyboardStatus? status,
  KeyboardStatusActions actions,
);

/// Keeps Android input-method status current across system settings round trips.
class KeyboardStatusLoader extends StatefulWidget {
  const KeyboardStatusLoader({
    super.key,
    required this.platform,
    required this.builder,
  });

  final KeyboardSettingsPlatform platform;
  final KeyboardStatusContentBuilder builder;

  @override
  State<KeyboardStatusLoader> createState() => _KeyboardStatusLoaderState();
}

class _KeyboardStatusLoaderState extends State<KeyboardStatusLoader>
    with WidgetsBindingObserver {
  KeyboardStatus? _status;
  bool _failed = false;
  bool _pending = false;
  bool _refreshQueued = false;
  bool _visible = false;
  bool _foreground = false;
  bool _viewFocused = true;
  int? _viewId;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final viewId = View.of(context).viewId;
    if (_viewId != viewId) {
      _viewId = viewId;
      _viewFocused = true;
    }
    _visible =
        ModalRoute.isCurrentOf(context) != false &&
        TickerMode.valuesOf(context).enabled;
    _syncForeground();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) => _syncForeground();

  @override
  void didChangeViewFocus(ViewFocusEvent event) {
    if (event.viewId != _viewId) return;
    _viewFocused = event.state == ViewFocusState.focused;
    _syncForeground();
  }

  void _syncForeground() {
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    final foreground =
        _visible &&
        _viewFocused &&
        (lifecycle == null || lifecycle == AppLifecycleState.resumed);
    if (_foreground == foreground) return;
    _foreground = foreground;
    if (foreground) _refresh();
  }

  void _refresh() {
    if (!mounted || !_foreground) return;
    if (_pending) {
      // Requests during a status read may refer to a more recent change.
      _refreshQueued = true;
      return;
    }
    _pending = true;
    _refreshQueued = false;
    unawaited(_readStatus());
  }

  Future<void> _readStatus() async {
    KeyboardStatus? status;
    try {
      status = await widget.platform.status();
    } catch (_) {
      // The setup view presents a retry without exposing channel errors.
    } finally {
      _pending = false;
    }
    if (!mounted) return;
    if (_refreshQueued) {
      _refresh();
      return;
    }
    setState(() {
      _status = status;
      _failed = status == null;
    });
  }

  Future<void> _enable() => widget.platform.openInputMethodSettings();

  Future<void> _choose() => widget.platform.showInputMethodPicker();

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _status, (
    failed: _failed,
    refresh: _refresh,
    enable: _enable,
    choose: _choose,
  ));
}
