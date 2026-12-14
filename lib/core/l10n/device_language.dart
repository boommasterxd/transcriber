import 'package:flutter/widgets.dart';

import '../../data/models/app_language.dart';

/// Only the primary device language determines the initial interface language.
AppLanguage get deviceLanguage => AppLanguage.fromCode(
  WidgetsBinding.instance.platformDispatcher.locale.languageCode,
);
