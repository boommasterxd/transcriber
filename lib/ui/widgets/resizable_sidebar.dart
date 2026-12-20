import 'dart:math' as math;

import 'package:flutter/gestures.dart' show DragStartBehavior;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/platform.dart';
import '../../core/theme/app_palette.dart';
import '../../core/theme/app_theme.dart';
import '../../state/settings_controller.dart';

// Keep the preferred width when rotating or temporarily narrowing a window.
// Resetting clears the override so the original responsive sizing resumes.
class _Width extends Notifier<double?> {
  @override
  double? build() => null;

  void set(double? value) => state = value;
}

enum Sidebar {
  library,
  settings;

  static final _values = {
    for (final kind in values)
      kind: NotifierProvider<_Width, double?>(_Width.new),
  };
  NotifierProvider<_Width, double?> get _width => _values[this]!;

  double resolve(BuildContext context, WidgetRef ref, double space) =>
      _layout(context, ref, space).width;

  ({double width, double Function(double) clamp}) _layout(
    BuildContext context,
    WidgetRef ref,
    double space,
  ) {
    final (minimum, normal) = _defaults(context, space);
    // Keep at least 360 logical pixels for the reader, plus the divider.
    final maximum = math.max(normal, math.min(space * .55, space - 361));
    double clamp(double value) => value.clamp(minimum, maximum);
    return (width: clamp(ref.watch(_width) ?? normal), clamp: clamp);
  }

  (double, double) _defaults(BuildContext context, double space) {
    if (this == library) {
      return (isDesktop ? 280 : 300, AppTheme.libraryWidth(space));
    }
    if (!isDesktop) return (260, (space * .34).clamp(300, 372));
    final title = 76 + MediaQuery.textScalerOf(context).scale(112);
    return (
      title.clamp(232, 308),
      (space * .265).clamp(title.clamp(256, 308), 308),
    );
  }
}

class ResizableSidebar extends ConsumerWidget {
  const ResizableSidebar({
    required this.kind,
    required this.split,
    required this.sidebar,
    required this.content,
    super.key,
  });

  final Sidebar kind;
  final bool split;
  final Widget sidebar;
  final Widget content;

  @override
  Widget build(BuildContext context, WidgetRef ref) => LayoutBuilder(
    builder: (context, bounds) {
      final space = bounds.maxWidth;
      final layout = split ? kind._layout(context, ref, space) : null;
      final width = layout?.width ?? space;

      return Stack(
        fit: StackFit.expand,
        children: [
          Row(
            children: [
              if (split || kind == Sidebar.library)
                SizedBox(width: width, child: sidebar),
              if (split) const VerticalDivider(width: 1),
              if (split || kind == Sidebar.settings) Expanded(child: content),
            ],
          ),
          if (layout != null)
            Positioned(
              // Keep the library's scrollbar accessible beside the divider.
              left: width - (isDesktop ? 2 : 16),
              width: isDesktop ? 12 : 33,
              top: 0,
              bottom: 0,
              child: _Handle(
                width: width,
                resize: (value) => ref
                    .read(kind._width.notifier)
                    .set(value == null ? null : layout.clamp(value)),
                clamp: layout.clamp,
                label: ref.watch(stringsProvider).sidebarWidth,
              ),
            ),
        ],
      );
    },
  );
}

class _Handle extends StatefulWidget {
  const _Handle({
    required this.width,
    required this.resize,
    required this.clamp,
    required this.label,
  });

  final double width;
  final ValueChanged<double?> resize;
  final double Function(double) clamp;
  final String label;

  @override
  State<_Handle> createState() => _HandleState();
}

class _HandleState extends State<_Handle> {
  bool _hover = false;
  bool _focus = false;
  double? _origin;

  void _start(Offset position) =>
      setState(() => _origin = position.dx - widget.width);

  void _move(Offset position) {
    if (_origin != null) widget.resize(position.dx - _origin!);
  }

  void _end() {
    if (_origin != null) setState(() => _origin = null);
  }

  void _reset() => widget.resize(null);
  void _increase() => widget.resize(widget.width + 16);
  void _decrease() => widget.resize(widget.width - 16);

  KeyEventResult _key(FocusNode _, KeyEvent event) {
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    switch (event.logicalKey) {
      case LogicalKeyboardKey.arrowLeft:
        _decrease();
      case LogicalKeyboardKey.arrowRight:
        _increase();
      case LogicalKeyboardKey.enter:
        _reset();
      default:
        return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) => Semantics(
    label: widget.label,
    value: '${widget.width.round()} px',
    increasedValue: '${widget.clamp(widget.width + 16).round()} px',
    decreasedValue: '${widget.clamp(widget.width - 16).round()} px',
    onIncrease: _increase,
    onDecrease: _decrease,
    onTap: _reset,
    child: Focus(
      onFocusChange: (value) => setState(() => _focus = value),
      onKeyEvent: _key,
      child: MouseRegion(
        cursor: SystemMouseCursors.resizeLeftRight,
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        // Resizing is independent of the current search or editor.
        child: TextFieldTapRegion(child: _gestures(context)),
      ),
    ),
  );

  Widget _gestures(BuildContext context) {
    final active = _origin != null;
    final color = context.palette.action;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      excludeFromSemantics: true,
      dragStartBehavior: DragStartBehavior.down,
      onHorizontalDragStart: (d) => _start(d.globalPosition),
      onHorizontalDragUpdate: (d) => _move(d.globalPosition),
      onHorizontalDragEnd: (_) => _end(),
      onHorizontalDragCancel: _end,
      onLongPressStart: (d) => _start(d.globalPosition),
      onLongPressMoveUpdate: (d) => _move(d.globalPosition),
      onLongPressEnd: (_) => _end(),
      onDoubleTap: _reset,
      child: Align(
        alignment: isDesktop ? Alignment.centerLeft : Alignment.center,
        child: Padding(
          padding: EdgeInsets.only(left: isDesktop ? 1 : 0),
          child: ColoredBox(
            color: active
                ? color
                : color.withValues(alpha: _hover || _focus ? .55 : 0),
            child: const SizedBox(width: 3, height: double.infinity),
          ),
        ),
      ),
    );
  }
}
