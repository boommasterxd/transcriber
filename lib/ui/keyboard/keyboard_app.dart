import 'dart:async';

import 'package:cupertino_ui/cupertino_ui.dart'
    show GlobalCupertinoLocalizations;
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:material_ui/material_ui.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/app_theme_mode.dart';
import '../../data/models/app_settings.dart';
import '../../services/dictation/dictation_platform.dart';
import '../../state/dictation_controller.dart';
import 'keyboard_screen.dart';
import 'pill_surface.dart';

class KeyboardApp extends StatefulWidget {
  const KeyboardApp({
    super.key,
    required this.controller,
    required this.storage,
    required this.settingsPlatform,
    required this.initialSettings,
    this.pill = false,
  });

  final DictationController controller;
  final ({Future<AppSettings> Function() load, Future<void> Function() close})
  storage;
  final AppSettings initialSettings;
  final bool pill;
  final KeyboardSettingsPlatform settingsPlatform;

  @override
  State<KeyboardApp> createState() => _KeyboardAppState();
}

class _KeyboardAppState extends State<KeyboardApp> with WidgetsBindingObserver {
  late AppSettings _settings = widget.initialSettings;
  DictationController get _controller => widget.controller;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_initializeController());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _reloadSettings();
  }

  Future<void> _reloadSettings() async {
    try {
      final settings = await widget.storage.load();
      if (!mounted) return;
      if (settings.language != _settings.language ||
          settings.themeMode != _settings.themeMode ||
          settings.accent != _settings.accent) {
        setState(() => _settings = settings);
      }
      _controller.updateIdleModel(settings);
    } catch (_) {
      // Preserve the last usable keyboard theme and language on storage errors.
    }
  }

  Future<void> _initializeController() async {
    try {
      await _controller.initialize(initialSettings: _settings);
    } catch (_) {
      // The Flutter surface must remain mounted while Android restores the IME.
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _controller.dispose();
    unawaited(widget.storage.close());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    locale: Locale(_settings.language.code),
    supportedLocales: const [Locale('de'), Locale('en')],
    localizationsDelegates: const [
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    themeAnimationDuration: AppTheme.motion(context, AppMotion.expand),
    themeAnimationCurve: AppMotion.fade,
    theme: AppTheme.forView(context, Brightness.light, _settings.accent),
    darkTheme: AppTheme.forView(context, Brightness.dark, _settings.accent),
    themeMode: _settings.themeMode.flutterThemeMode,
    builder: (context, child) => widget.pill
        ? child!
        : _KeyboardAppearance(
            platform: widget.settingsPlatform,
            child: child ?? const SizedBox.shrink(),
          ),
    home: widget.pill
        ? PillSurface(
            controller: _controller,
            strings: AppStrings.of(_settings.language),
            openAppSettings: widget.settingsPlatform.openAppSettings,
          )
        : KeyboardScreen(
            controller: _controller,
            strings: AppStrings.of(_settings.language),
            openAppSettings: widget.settingsPlatform.openAppSettings,
          ),
  );
}

class _KeyboardAppearance extends StatefulWidget {
  const _KeyboardAppearance({required this.platform, required this.child});

  final KeyboardSettingsPlatform platform;
  final Widget child;

  @override
  State<_KeyboardAppearance> createState() => _KeyboardAppearanceState();
}

class _KeyboardAppearanceState extends State<_KeyboardAppearance> {
  Brightness? _lastBrightness;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _synchronize(Theme.of(context).brightness);
  }

  @override
  void didUpdateWidget(covariant _KeyboardAppearance oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.platform == widget.platform) return;
    _lastBrightness = null;
    _synchronize(Theme.of(context).brightness);
  }

  void _synchronize(Brightness brightness) {
    if (_lastBrightness == brightness) return;
    _lastBrightness = brightness;
    unawaited(_setLightNavigationBar(brightness == Brightness.light));
  }

  Future<void> _setLightNavigationBar(bool lightBackground) async {
    try {
      await widget.platform.setLightNavigationBar(lightBackground);
    } on Exception {
      // Keep the keyboard available if an older native host lacks this method.
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
