import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:material_ui/material_ui.dart';

/// Descendants respond to the whole action, including its padding. A nested
/// button (e.g. Remove inside an editable row) owns its own hover state.
class HoverIntent extends InheritedWidget {
  const HoverIntent({required this.hovered, required super.child, super.key});

  final ValueListenable<bool> hovered;

  static ValueListenable<bool>? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<HoverIntent>()?.hovered;

  static Widget button(
    BuildContext context,
    Set<WidgetState> states,
    Widget? child,
  ) => HoverIntent(
    hovered:
        states.contains(WidgetState.hovered) &&
            !states.contains(WidgetState.disabled)
        ? const AlwaysStoppedAnimation(true)
        : const AlwaysStoppedAnimation(false),
    child: child ?? const SizedBox.shrink(),
  );

  @override
  bool updateShouldNotify(HoverIntent oldWidget) =>
      hovered != oldWidget.hovered;
}

/// Listen outside build so a pointer crossing an icon doesn't invalidate the
/// enclosing LayoutBuilder, label measurement or lazily laid out list.
mixin HoverListener<T extends StatefulWidget> on State<T> {
  ValueListenable<bool>? _parent;
  bool get hasHoverOwner => _parent != null;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final parent = HoverIntent.of(context);
    if (parent == _parent) return;
    _parent?.removeListener(_notifyHover);
    _parent = parent;
    _parent?.addListener(_notifyHover);
    _notifyHover();
  }

  void _notifyHover() => onHoverChanged(_parent?.value ?? false);

  void onHoverChanged(bool inside);

  @override
  void dispose() {
    _parent?.removeListener(_notifyHover);
    super.dispose();
  }
}
