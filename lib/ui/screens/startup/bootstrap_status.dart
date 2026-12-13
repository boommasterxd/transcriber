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
import '../share/widgets/share_preparation.dart';
import '../../widgets/motion_transition.dart';
import '../../widgets/state_message.dart';
import 'launch_mark.dart';

/// Mount the ready app immediately and dissolve the loading artwork above it.
class LaunchTransition extends StatelessWidget {
  const LaunchTransition({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => AnimatedSwitcher(
    duration: AppTheme.motion(context, 210),
    switchOutCurve: Curves.easeInOut,
    layoutBuilder: _layout,
    transitionBuilder: _transition,
    child: child,
  );

  static Widget _transition(Widget page, Animation<double> animation) =>
      page is BootstrapStatus
      ? FadeTransition(opacity: animation, child: page)
      : page;

  static Widget _layout(Widget? current, List<Widget> previous) => Stack(
    fit: StackFit.expand,
    alignment: Alignment.center,
    children: [
      // Keep the same keyed parent when the mark starts fading out. Moving
      // it into a new subtree would restart both the wave and the wordmark.
      for (final page in [?current, ...previous])
        ExcludeSemantics(
          key: page.key,
          excluding: page != current,
          child: IgnorePointer(ignoring: page != current, child: page),
        ),
    ],
  );
}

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
    if (!failed && close == null) return LaunchMark(strings: strings);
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
        child: !failed
            ? Scaffold(
                backgroundColor: Colors.transparent,
                body: SharePreparation(strings: strings, onCancel: close!),
              )
            : AppScaffold(
                body: SafeArea(
                  child: Center(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.all(24),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 400),
                        child: Builder(
                          builder: (context) => MotionPane(
                            enter: true,
                            value: failed,
                            child: _actions(context, strings),
                          ),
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
        const StateMark(Icons.restart_alt_rounded),
        const SizedBox(height: 18),
        Semantics(
          header: true,
          liveRegion: true,
          child: Text(
            strings.startupFailed,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.headlineMedium,
          ),
        ),
        const SizedBox(height: 24),
        PillButton(
          icon: Icons.refresh_rounded,
          onTap: retry,
          label: strings.retry,
        ),
        if (dismiss != null)
          TextButton(onPressed: dismiss, child: Text(strings.actionClose)),
      ],
    );
  }
}
