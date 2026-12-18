import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'app_theme.dart';

/// Use the same typefaces as the Android layout without relying on system
/// fonts or a network request. These assets are only bundled for desktop.
Future<void> loadDesktopFonts() async {
  WidgetsFlutterBinding.ensureInitialized();
  const directory = 'assets/fonts/roboto';
  LicenseRegistry.addLicense(() async* {
    final text = await rootBundle.loadString('$directory/LICENSE.txt');
    yield LicenseEntryWithLineBreaks(const ['Roboto'], text);
  });
  final family = FontLoader(AppTheme.fontFamily);
  for (final name in const ['regular', 'medium', 'bold', 'black']) {
    family.addFont(rootBundle.load('$directory/$name.ttf'));
  }
  await family.load();
}
