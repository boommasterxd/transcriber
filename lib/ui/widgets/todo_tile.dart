import 'package:material_ui/material_ui.dart';

import '../../core/platform.dart';
import '../../core/theme/app_palette.dart';
import '../../core/theme/app_theme.dart';
import 'motion_icons.dart';

/// A whole-row target that exposes its checked state to screen readers.
class TodoTile extends StatefulWidget {
  const TodoTile({
    super.key,
    required this.text,
    required this.done,
    required this.onToggle,
  });

  final String text;
  final bool done;
  final VoidCallback onToggle;

  @override
  State<TodoTile> createState() => _TodoTileState();
}

class _TodoTileState extends State<TodoTile>
    with AutomaticKeepAliveClientMixin {
  bool _focused = false;

  @override
  bool get wantKeepAlive => _focused;

  void _onFocusChange(bool focused) {
    setState(() => _focused = focused);
    updateKeepAlive();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final palette = context.palette;
    final radius = BorderRadius.circular(16);
    return Semantics(
      container: true,
      checked: widget.done,
      enabled: true,
      label: widget.text,
      onTap: widget.onToggle,
      child: AnimatedContainer(
        duration: AppTheme.motion(context),
        curve: AppMotion.fade,
        decoration: BoxDecoration(
          color: widget.done ? palette.accentSoft : palette.surface,
          borderRadius: radius,
        ),
        foregroundDecoration: BoxDecoration(
          border: _focused ? Border.all(color: palette.action, width: 2) : null,
          borderRadius: radius,
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: widget.onToggle,
            onFocusChange: _onFocusChange,
            borderRadius: radius,
            excludeFromSemantics: true,
            child: ExcludeSemantics(child: _content(context)),
          ),
        ),
      ),
    );
  }

  Widget _content(BuildContext context) {
    final palette = context.palette;
    return Padding(
      padding: isDesktop
          ? const EdgeInsets.symmetric(horizontal: 12, vertical: 10)
          : const EdgeInsets.all(14),
      child: Row(
        children: [
          _TodoMark(done: widget.done),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              widget.text,
              style: TextStyle(
                fontSize: 15.5,
                fontWeight: FontWeight.w500,
                color: palette.body,
                decoration: widget.done ? TextDecoration.lineThrough : null,
                decorationColor: palette.muted,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _TodoMark extends StatelessWidget {
  const _TodoMark({required this.done});

  final bool done;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final size = AppTheme.toolbarIconSize;
    return AnimatedContainer(
      duration: AppTheme.motion(context),
      curve: AppMotion.fade,
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: palette.action.withValues(alpha: done ? 1 : 0),
        shape: BoxShape.circle,
        border: Border.all(
          color: done ? palette.action : palette.muted,
          width: AppTheme.toggleOutlineWidth(size),
        ),
      ),
      child: CheckStroke(
        checked: done,
        color: palette.onAction,
        size: isDesktop ? 13 : 16,
      ),
    );
  }
}
