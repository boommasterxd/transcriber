import 'package:material_ui/material_ui.dart';

import '../core/theme/app_theme.dart';
import '../state/recording_controller.dart';
import 'navigation_routes.dart';
import 'processing_navigation.dart';
import 'route_motion.dart';
import 'screens/detail/transcript_detail_screen.dart';
import 'screens/record/record_screen.dart';
import 'screens/record/record_transition.dart';
import 'widgets/recording_slide.dart';

export 'processing_navigation.dart' show ProcessingNavigationRequest;

typedef RecordHandoff = ({
  GlobalKey key,
  double progress,
  RecordingSlide? release,
});

/// Global navigator key so background events (share intents) can navigate.
final navigatorKey = GlobalKey<NavigatorState>();

/// Centralized navigation so screens don't depend on each other's constructors.
class AppNavigator {
  const AppNavigator._();

  static Future<void> openSettings(
    BuildContext context, {
    bool showUpdates = true,
  }) {
    return openSettingsRoute(context, showUpdates: showUpdates);
  }

  static Future<void> openRecord(
    BuildContext context,
    RecordOrigin origin, {
    RecordHandoff? fromHold,
    RecordingController? capture,
  }) {
    final launch = capture == null ? null : RecordingLaunch(capture);
    final route = _RecordRoute(context, origin, fromHold, launch);
    final popped = Navigator.of(context).push(route);
    if (launch == null || !route.isCurrent) return popped;
    launch.begin();
    return popped.whenComplete(launch.cancelIfUnclaimed);
  }

  static Future<void> openDetail(
    BuildContext context,
    String noteId,
    String title,
  ) => Navigator.of(context).push(
    fadeSlideRoute(
      context,
      TranscriptDetailScreen(noteId: noteId, initialTitle: title),
      readerPane: true,
    ),
  );

  /// Starts the processing [request]; the processing screen routes to the
  /// detail screen on success. When [replace] is true the current route is
  /// replaced (used by the record screen so it doesn't linger underneath and
  /// swallow the back-from-detail pop).
  static Future<void> startProcessing(
    BuildContext context,
    ProcessingNavigationRequest request, {
    bool replace = false,
  }) {
    return startProcessingRoute(context, request, replace: replace);
  }
}

/// A quick release continues from the preview's current frame. The route
/// still owns a full reverse animation when the recording is dismissed.
class _RecordRoute extends PageRouteBuilder<void> {
  _RecordRoute(
    BuildContext context,
    this.origin,
    this.hold,
    RecordingLaunch? launch,
  ) : super(
        opaque: !origin.split,
        transitionDuration: origin.duration(context),
        reverseTransitionDuration: AppTheme.motion(
          context,
          origin.split ? AppMotion.pageExit : AppMotion.sheetExit,
        ),
        pageBuilder: (_, animation, _) => RecordScreen(
          key: hold?.key,
          origin: origin,
          animation: animation,
          slide: hold?.release,
          launch: launch,
        ),
      );

  final RecordHandoff? hold;
  final RecordOrigin origin;

  @override
  AnimationController createAnimationController() {
    final controller = super.createAnimationController()
      ..value = hold?.progress ?? 0;
    origin.pane?.parent = controller;
    return controller;
  }

  @override
  void dispose() {
    if (origin.pane?.parent == controller) {
      origin.pane?.parent = kAlwaysDismissedAnimation;
    }
    super.dispose();
  }
}
