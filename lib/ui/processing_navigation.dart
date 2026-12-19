import 'package:material_ui/material_ui.dart';

import 'route_motion.dart';
import 'screens/processing/processing_screen.dart';

export 'screens/processing/processing_screen.dart'
    show ProcessingNavigationRequest;

/// Replaces the recording route so a completed note returns directly home.
Future<void> startProcessingRoute(
  BuildContext context,
  ProcessingNavigationRequest request, {
  bool replace = false,
}) {
  final route = fadeSlideRoute<void>(
    context,
    ProcessingScreen(request: request),
    readerPane: true,
    settings: RouteSettings(arguments: request.audio),
  );
  final nav = Navigator.of(context);
  return replace ? nav.pushReplacement(route) : nav.push(route);
}
