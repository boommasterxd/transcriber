import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';

/// Desktop hosts use a global shortcut and a non-activating overlay.
bool get isDesktop {
  // Let AOT drop desktop branches while keeping platform overrides in tests.
  if (kReleaseMode) return Platform.isLinux || Platform.isWindows;
  return switch (defaultTargetPlatform) {
    TargetPlatform.linux || TargetPlatform.windows => true,
    _ => false,
  };
}
