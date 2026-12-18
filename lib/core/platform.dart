import 'package:flutter/foundation.dart';

/// Desktop hosts use a global shortcut and a non-activating overlay.
bool get isDesktop => switch (defaultTargetPlatform) {
  TargetPlatform.linux || TargetPlatform.windows => true,
  _ => false,
};
