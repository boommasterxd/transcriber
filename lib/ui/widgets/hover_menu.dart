import 'package:material_ui/material_ui.dart';

import '../../core/platform.dart';
import '../../core/theme/hover_icon.dart';
import 'hover_group.dart';

PopupMenuItem<T> menuAction<T>(
  T value,
  IconData icon,
  String label,
  Color color,
) => PopupMenuItem(
  value: value,
  height: isDesktop ? 38 : kMinInteractiveDimension,
  child: Row(
    children: [
      MotionIcon(icon, size: isDesktop ? 18 : 21, color: color),
      const SizedBox(width: 12),
      Flexible(
        child: Text(label, style: TextStyle(color: color)),
      ),
    ],
  ),
);

/// Keep the built-in popup route, focus traversal, item semantics and result.
/// Sharing one entry puts the highlight inside the route's scrollable area.
class HoverMenu<T> extends PopupMenuEntry<T> {
  const HoverMenu({required this.items, super.key});

  final List<PopupMenuEntry<T>> items;

  @override
  double get height => items.fold(0.0, (total, item) => total + item.height);

  @override
  bool represents(T? value) => items.any((item) => item.represents(value));

  @override
  State<HoverMenu<T>> createState() => _HoverMenuState<T>();
}

class _HoverMenuState<T> extends State<HoverMenu<T>> {
  @override
  Widget build(BuildContext context) => Theme(
    data: Theme.of(context).copyWith(hoverColor: Colors.transparent),
    child: HoverGroup(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final item in widget.items)
            if (item is PopupMenuItem<T>)
              HoverTarget(
                enabled: item.enabled,
                radius: BorderRadius.circular(10),
                inset: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                child: item,
              )
            else
              item,
        ],
      ),
    ),
  );
}
