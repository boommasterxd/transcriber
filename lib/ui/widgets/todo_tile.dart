import 'package:material_ui/material_ui.dart';

import '../../core/platform.dart';
import '../../core/theme/app_palette.dart';
import '../../core/theme/app_theme.dart';
import 'hover_group.dart';
import 'motion_icons.dart';
import 'preference_layout.dart';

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
  static double get inset => isDesktop ? 10 : 12;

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
    final radius = PreferenceLayout.radius;
    return Semantics(
      container: true,
      checked: widget.done,
      enabled: true,
      label: widget.text,
      onTap: widget.onToggle,
      child: AnimatedContainer(
        duration: AppTheme.motion(context),
        curve: AppMotion.fade,
        foregroundDecoration: BoxDecoration(
          border: _focused ? palette.focusBorder : null,
          borderRadius: radius,
        ),
        child: Material(
          type: MaterialType.transparency,
          child: HoverTarget(
            radius: radius,
            child: InkWell(
              hoverColor: HoverGroup.ink(context),
              onTap: widget.onToggle,
              onFocusChange: _onFocusChange,
              borderRadius: radius,
              excludeFromSemantics: true,
              child: ExcludeSemantics(child: _content(context)),
            ),
          ),
        ),
      ),
    );
  }

  Widget _content(BuildContext context) {
    final palette = context.palette;
    return Padding(
      padding: EdgeInsets.all(TodoTile.inset),
      child: Row(
        children: [
          SizedBox.square(
            dimension: AppTheme.noteMarkerSize,
            child: Center(child: _TodoMark(done: widget.done)),
          ),
          const SizedBox(width: AppTheme.rowGap),
          Expanded(
            child: Text(
              widget.text,
              style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                color: widget.done ? palette.muted : palette.body,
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
      decoration: palette.taskMarker(done),
      child: CheckStroke(
        checked: done,
        color: palette.onControlFill,
        size: isDesktop ? 13 : 16,
      ),
    );
  }
}
