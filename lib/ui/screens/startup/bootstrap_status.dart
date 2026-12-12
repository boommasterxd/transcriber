import 'dart:async';

import 'package:cupertino_ui/cupertino_ui.dart'
    show GlobalCupertinoLocalizations;
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:material_ui/material_ui.dart';

import '../../../core/l10n/app_strings.dart';
import '../../../core/theme/app_theme.dart';
import '../../../data/models/app_accent.dart';
import '../../widgets/app_scaffold.dart';
import '../../widgets/buttons.dart';
import '../../widgets/motion.dart';
import '../../widgets/voice_ribbon.dart';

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
    final language = AppLanguage.fromCode(
      WidgetsBinding.instance.platformDispatcher.locale.languageCode,
    );
    final strings = AppStrings.of(language);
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
        canPop: close == null,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) unawaited(close?.call());
        },
        child: AppScaffold(
          body: SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 400),
                  child: Builder(
                    builder: (context) => _actions(context, strings),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _actions(BuildContext context, AppStrings strings) {
    final dismiss = close;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        VoiceRibbon(moving: !failed),
        const SizedBox(height: 18),
        Semantics(
          header: true,
          liveRegion: failed,
          child: Text(
            failed ? strings.errorTitle : strings.appName,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.headlineMedium,
          ),
        ),
        const SizedBox(height: 24),
        if (failed)
          PillButton(
            icon: Icons.refresh_rounded,
            onTap: retry,
            label: strings.retry,
          )
        else
          BusyDots(label: strings.loading, width: 36),
        if (dismiss != null)
          TextButton(onPressed: dismiss, child: Text(strings.actionClose)),
      ],
    );
  }
}
