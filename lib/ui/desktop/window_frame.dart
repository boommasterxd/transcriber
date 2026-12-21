import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/platform.dart';
import '../../core/theme/app_accent.dart';
import '../../core/theme/app_icons.dart';
import '../../core/theme/app_palette.dart';
import '../../core/theme/app_theme.dart';
import '../../services/desktop/window_host.dart';
import '../widgets/toolbar.dart';
import 'desktop_routes.dart';

/// Reserve only the trailing end of each page's existing toolbar. Keep one
/// stationary set of buttons through route, pane and dialog transitions.
class WindowFrame extends StatefulWidget {
  const WindowFrame._(this.child);

  final Widget child;

  static double edge(BuildContext context) {
    if (!isDesktop) return 18;
    return MediaQuery.widthOf(context) < 428 ? 8 : AppTheme.desktopInset;
  }

  static double top(BuildContext context, {double mobile = 8}) =>
      isDesktop ? edge(context) : mobile;

  static double trailing(BuildContext context) {
    if (!isDesktop) return 0;
    const buttons = AppTheme.desktopControl * 3 + 2;
    return edge(context) + buttons + AppTheme.toolbarGap * 2;
  }

  static Widget wrap(Widget child) => isDesktop ? WindowFrame._(child) : child;

  @override
  State<WindowFrame> createState() => _WindowFrameState();
}

class _WindowFrameState extends State<WindowFrame> {
  bool _squareCorners = false;

  void _changed(bool square) {
    if (mounted && _squareCorners != square) {
      setState(() => _squareCorners = square);
    }
  }

  late final _buttons = OverlayEntry(
    builder: (context) => Positioned(
      right: WindowFrame.edge(context),
      top: WindowFrame.edge(context),
      child: _WindowButtons(onSquareCorners: _changed),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final frame = Stack(
      fit: StackFit.expand,
      children: [
        CallbackShortcuts(
          bindings: {
            const SingleActivator(
              LogicalKeyboardKey.keyQ,
              control: true,
              includeRepeats: false,
            ): () =>
                desktopRoutes.requestQuit?.call(),
          },
          child: widget.child,
        ),
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          height: WindowFrame.edge(context),
          child: const WindowCaption(),
        ),
        // The navigator owns page overlays. Tooltips for the frame must also
        // work before it has a current route and above a modal barrier.
        Overlay(initialEntries: [_buttons]),
      ],
    );
    // Windows 11 clips the client and shadow together via DWM.
    final rounded =
        !_squareCorners && Theme.of(context).platform == TargetPlatform.linux;
    return ClipRRect(
      borderRadius: BorderRadius.circular(rounded ? 18 : 0),
      clipBehavior: rounded ? Clip.antiAlias : Clip.none,
      child: frame,
    );
  }
}

/// Only non-interactive space and headings start a native move. Text fields,
/// scroll views and buttons keep their own gesture recognizers.
class WindowCaption extends StatelessWidget {
  const WindowCaption({super.key, this.child});

  final Widget? child;

  /// A centered page with no toolbar, e.g. processing or an empty reader.
  /// Keep the content mounted when a narrow layout supplies its own caption.
  static Widget above(Widget content, {bool showCaption = true}) => !isDesktop
      ? content
      : Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (showCaption)
              const SizedBox(
                height: AppTheme.captionHeight,
                child: WindowCaption(),
              ),
            Expanded(child: content),
          ],
        );

  @override
  Widget build(BuildContext context) {
    if (!isDesktop) return child ?? const SizedBox.shrink();
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      excludeFromSemantics: true,
      onPanStart: (_) => unawaited(WindowHost.drag()),
      onDoubleTap: WindowHost.toggle,
      onSecondaryTapDown: (_) => unawaited(WindowHost.menu()),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: AppTheme.desktopControl),
        child: child == null
            ? null
            : Align(alignment: AlignmentDirectional.centerStart, child: child),
      ),
    );
  }
}

class _WindowButtons extends StatefulWidget {
  const _WindowButtons({required this.onSquareCorners});

  final ValueChanged<bool> onSquareCorners;

  @override
  State<_WindowButtons> createState() => _WindowButtonsState();
}

typedef _FrameStyle = ({double edge, int background, int outline});

class _WindowButtonsState extends State<_WindowButtons> {
  bool _maximized = false;
  _FrameStyle? _style;
  late final VoidCallback _stopListening;

  @override
  void initState() {
    super.initState();
    _stopListening = WindowHost.listen(_changed, widget.onSquareCorners);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Send the final neutral tones only once per theme change, even while
    // Flutter is interpolating the transition between light and dark.
    final palette = AppPalette.from(
      Theme.brightnessOf(context),
      AppAccent.blue,
      highContrast: MediaQuery.highContrastOf(context),
    );
    final style = (
      edge: WindowFrame.edge(context),
      background: palette.bg.toARGB32(),
      outline: palette.controlOutline.color.toARGB32(),
    );
    if (_style == style) return;
    _style = style;
    unawaited(_configure(style));
  }

  Future<void> _configure(_FrameStyle style) async {
    final value = await WindowHost.configure(
      edge: style.edge,
      size: AppTheme.desktopControl,
      background: style.background,
      outline: style.outline,
    );
    if (mounted && _style == style && value != null) _changed(value);
  }

  void _changed(bool value) {
    if (!mounted || _maximized == value) return;
    setState(() => _maximized = value);
  }

  @override
  void dispose() {
    _stopListening();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(
      AppLanguage.fromCode(Localizations.localeOf(context).languageCode),
    );
    final palette = context.palette;
    return ToolbarGroup([
      ToolbarAction(
        AppIcons.minus,
        strings.windowMinimize,
        WindowHost.minimize,
        hoverColor: palette.mintInk,
      ),
      const ToolbarDivider(),
      ToolbarAction(
        _maximized ? AppIcons.copy : AppIcons.square,
        _maximized ? strings.windowRestore : strings.windowMaximize,
        WindowHost.toggle,
        hoverColor: palette.amberInk,
      ),
      const ToolbarDivider(),
      ToolbarAction(
        AppIcons.x,
        strings.windowClose,
        WindowHost.close,
        hoverColor: palette.coralInk,
      ),
    ]);
  }
}
