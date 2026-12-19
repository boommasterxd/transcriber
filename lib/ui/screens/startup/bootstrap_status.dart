import 'dart:async';

import 'package:cupertino_ui/cupertino_ui.dart'
    show GlobalCupertinoLocalizations;
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:material_ui/material_ui.dart';

import '../../../core/fade_edges.dart';
import '../../../core/l10n/app_strings.dart';
import '../../../core/l10n/device_language.dart';
import '../../../core/theme/app_icons.dart';
import '../../../core/theme/app_theme.dart';
import '../../../data/models/app_accent.dart';
import '../../desktop/window_frame.dart';
import '../../widgets/app_scaffold.dart';
import '../../widgets/buttons.dart';
import '../../widgets/state_message.dart';
import '../share/widgets/share_preparation.dart';
import 'launch_mark.dart';

/// Displays startup progress or recovery before persisted settings are available.
class BootstrapStatus extends StatelessWidget {
  const BootstrapStatus({
    super.key,
    required this.failed,
    required this.retry,
    this.keyringUnavailable = false,
    this.resetFailed = false,
    this.close,
  });

  final bool failed;
  final bool keyringUnavailable;
  final bool resetFailed;
  final VoidCallback retry;
  final Future<void> Function()? close;

  @override
  Widget build(BuildContext context) {
    final language = deviceLanguage;
    final strings = AppStrings.of(language);
    final dismiss = close;
    return MaterialApp(
      builder: (context, child) => WindowFrame.wrap(child!),
      debugShowCheckedModeBanner: false,
      theme: AppTheme.forView(context, Brightness.light, AppAccent.blue),
      darkTheme: AppTheme.forView(context, Brightness.dark, AppAccent.blue),
      locale: Locale(language.code),
      supportedLocales: const [Locale('de'), Locale('en')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: PopScope<void>(
        canPop: dismiss == null,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) unawaited(dismiss?.call());
        },
        child: _content(strings, dismiss),
      ),
    );
  }

  Widget _content(AppStrings strings, VoidCallback? dismiss) {
    if (failed) return _failure(strings, dismiss);
    if (dismiss != null) {
      return Scaffold(
        backgroundColor: Colors.transparent,
        body: SharePreparation(strings: strings, onCancel: dismiss),
      );
    }
    return const Stack(
      fit: StackFit.expand,
      children: [
        LaunchMark(),
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          height: AppTheme.captionHeight,
          child: WindowCaption(),
        ),
      ],
    );
  }

  Widget _failure(AppStrings strings, VoidCallback? dismiss) => AppScaffold(
    body: WindowCaption.above(
      SafeArea(
        child: Center(
          child: FadingScrollView(
            contentWidth: double.infinity,
            padding: const EdgeInsets.all(24),
            child: StateMessage(
              icon: AppIcons.rotateCcw,
              title: resetFailed ? strings.resetFailed : strings.startupFailed,
              detail: resetFailed
                  ? strings.resetRestart
                  : keyringUnavailable
                  ? strings.desktopKeyring
                  : null,
              action: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  PillButton(
                    icon: resetFailed ? AppIcons.x : AppIcons.refreshCw,
                    onTap: retry,
                    label: resetFailed ? strings.actionClose : strings.retry,
                  ),
                  if (dismiss != null)
                    TextButton(
                      onPressed: dismiss,
                      child: Text(strings.actionClose),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
