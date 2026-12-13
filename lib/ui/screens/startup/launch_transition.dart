import 'package:flutter/widgets.dart';

import '../../../core/theme/app_theme.dart';
import 'launch_mark.dart';

/// Mounts the main surface immediately and fades the startup artwork above it.
class LaunchTransition extends StatelessWidget {
  const LaunchTransition({super.key, required this.animate, this.child});

  final bool animate;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final page = child;
    final mark = page == null ? const LaunchMark() : null;
    final motion = AppTheme.motion(context, 210);
    return Stack(
      fit: StackFit.expand,
      alignment: Alignment.center,
      children: [
        ?page,
        IgnorePointer(
          ignoring: page != null,
          child: ExcludeSemantics(
            excluding: page != null,
            child: animate && motion != Duration.zero
                ? AnimatedSwitcher(
                    duration: motion,
                    switchOutCurve: Curves.easeInOut,
                    child: mark,
                  )
                : mark,
          ),
        ),
      ],
    );
  }
}
