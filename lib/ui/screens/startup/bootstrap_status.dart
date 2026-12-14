import 'dart:async';

import 'package:cupertino_ui/cupertino_ui.dart'
    show GlobalCupertinoLocalizations;
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:material_ui/material_ui.dart';

import '../../../core/fade_edges.dart';
import '../../../core/l10n/app_strings.dart';
import '../../../core/l10n/device_language.dart';
import '../../../core/theme/app_theme.dart';
import '../../../data/models/app_accent.dart';
import '../../widgets/app_scaffold.dart';
import '../../widgets/buttons.dart';
import '../../widgets/state_message.dart';
import '../share/widgets/share_preparation.dart';

/// Displays startup progress or recovery before persisted settings are available.
class BootstrapStatus extends StatelessWidget {
  const BootstrapStatus({
    super.key,
    required this.failed,
    required this.retry,
    this.close,
  });

  final bool failed;
  final VoidCallback retry;
  final Future<void> Function()? close;

  @override
  Widget build(BuildContext context) {
    final language = deviceLanguage;
    final strings = AppStrings.of(language);
    final dismiss = close;
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.build(Brightness.light, AppAccent.blue),
      darkTheme: AppTheme.build(Brightness.dark, AppAccent.blue),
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
        child: failed || dismiss == null
            ? _failure(strings, dismiss)
            : Scaffold(
                backgroundColor: Colors.transparent,
                body: SharePreparation(strings: strings, onCancel: dismiss),
              ),
      ),
    );
  }

  Widget _failure(AppStrings strings, VoidCallback? dismiss) => AppScaffold(
    body: SafeArea(
      child: Center(
        child: FadingScrollView(
          padding: const EdgeInsets.all(24),
          child: StateMessage(
            icon: Icons.restart_alt_rounded,
            title: strings.startupFailed,
            action: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                PillButton(
                  icon: Icons.refresh_rounded,
                  onTap: retry,
                  label: strings.retry,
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
  );
}
