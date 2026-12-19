import 'package:material_ui/material_ui.dart';

import '../../core/fade_edges.dart';
import '../../core/platform.dart';
import '../../core/theme/app_palette.dart';
import '../../core/theme/app_theme.dart';

/// One opaque canvas per page. The transparent share host stays outside it.
class AppScaffold extends StatelessWidget {
  const AppScaffold({super.key, required this.body, this.appBar});

  final Widget body;
  final PreferredSizeWidget? appBar;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: appBar,
    body: SizedBox.expand(
      child: canvasFades(
        context,
        child: DecoratedBox(
          decoration: context.palette.canvas.decoration,
          child: body,
        ),
      ),
    ),
  );
}

/// Paint on the route's Material so the gradient stays behind focus and ink.
class AppModalSurface extends StatelessWidget {
  const AppModalSurface({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => canvasFades(
    context,
    modal: true,
    child: Ink(decoration: context.palette.canvas.decoration, child: child),
  );
}

/// Keep the same widget tree when a window crosses the tablet breakpoint.
Widget canvasFades(
  BuildContext context, {
  required Widget child,
  bool modal = false,
}) {
  final palette = context.palette;
  final sample =
      modal ||
      isDesktop ||
      MediaQuery.widthOf(context) >= AppTheme.tabletMinWidth;
  return FadeBackground(
    colorAt: sample && !palette.highContrast ? palette.canvas.colorAt : null,
    child: child,
  );
}
