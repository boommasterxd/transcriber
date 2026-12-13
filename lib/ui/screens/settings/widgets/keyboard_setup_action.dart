import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_palette.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../widgets/motion.dart';
import '../../../widgets/motion_transition.dart';

typedef SetupAction = ({
  String title,
  IconData icon,
  VoidCallback? invoke,
  Widget instructions,
});

/// Only the next unfinished step can launch Android. Completed steps remain
/// visible so a return from Settings never leaves the user guessing.
class KeyboardSetupAction extends StatelessWidget {
  const KeyboardSetupAction({
    super.key,
    required this.number,
    required this.label,
    required this.done,
    this.action,
    this.trailing,
  });

  final int number;
  final String label;
  final bool done;
  final SetupAction? action;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final type = Theme.of(context).textTheme;
    final current = action;
    return AnimatedPadding(
      duration: AppTheme.motion(context, 210),
      curve: Curves.easeOutCubic,
      padding: EdgeInsets.symmetric(
        horizontal: 18,
        vertical: current == null ? 4 : 15,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AnimatedContainer(
            duration: AppTheme.motion(context, 210),
            curve: Curves.easeOutCubic,
            constraints: BoxConstraints(
              minHeight: current == null ? kMinInteractiveDimension : 24,
            ),
            child: _heading(context),
          ),
          MotionReveal(
            child: current == null
                ? null
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const SizedBox(height: 10),
                      DefaultTextStyle(
                        style: type.bodyMedium!.copyWith(
                          color: palette.body,
                          height: 1.4,
                        ),
                        child: current.instructions,
                      ),
                      const SizedBox(height: 14),
                      FilledButton.icon(
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(48, 48),
                        ),
                        onPressed: current.invoke,
                        icon: MotionSwap(
                          value: current.invoke == null,
                          child: current.invoke == null
                              ? const BusyDots(width: 20)
                              : Icon(current.icon, size: 19),
                        ),
                        label: Text(current.title, textAlign: TextAlign.center),
                      ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  Widget _heading(BuildContext context) {
    final palette = context.palette;
    final type = Theme.of(context).textTheme;
    return Row(
      children: [
        _marker(context),
        const SizedBox(width: 12),
        Expanded(
          child: Semantics(
            liveRegion: true,
            header: !done && action != null,
            child: MotionSize(
              child: MotionSwap(
                alignment: AlignmentDirectional.centerStart,
                value: label,
                child: Text(
                  label,
                  style: type.titleMedium?.copyWith(
                    color: done || action != null ? palette.ink : palette.muted,
                  ),
                ),
              ),
            ),
          ),
        ),
        ?trailing,
      ],
    );
  }

  Widget _marker(BuildContext context) {
    final palette = context.palette;
    final type = Theme.of(context).textTheme;
    return MotionSwap(
      value: done,
      child: done
          ? Icon(Icons.check_circle_rounded, color: palette.mintInk, size: 24)
          : CircleAvatar(
              radius: 12,
              backgroundColor: action == null ? palette.chip : palette.action,
              child: Text(
                '$number',
                textScaler: TextScaler.noScaling,
                style: type.labelLarge?.copyWith(
                  color: action == null ? palette.muted : palette.onAction,
                ),
              ),
            ),
    );
  }
}
