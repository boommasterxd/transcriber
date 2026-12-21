import 'package:material_ui/material_ui.dart';

import '../../../../core/fade_edges.dart';
import '../../../desktop/window_frame.dart';
import '../../../widgets/app_scaffold.dart';

class ProcessingScreenFrame extends StatelessWidget {
  const ProcessingScreenFrame({
    super.key,
    required this.child,
    this.anchorTop = false,
  });

  final Widget child;
  final bool anchorTop;

  @override
  Widget build(BuildContext context) => AppScaffold(
    body: WindowCaption.above(
      SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) => FadingScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 22),
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: constraints.maxHeight),
              child: Align(
                alignment: anchorTop ? Alignment.topCenter : Alignment.center,
                child: Padding(
                  padding: EdgeInsets.only(
                    top: anchorTop ? constraints.maxHeight * .12 : 0,
                  ),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 480),
                    child: child,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
