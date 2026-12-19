import 'package:material_ui/material_ui.dart';

import '../../../core/l10n/app_strings.dart';
import '../../../core/l10n/device_language.dart';
import '../../../core/theme/app_icons.dart';
import '../../../core/theme/app_theme.dart';
import '../../../services/desktop/window_host.dart';
import '../../../services/desktop/windows_setup.dart';
import '../../screens/onboarding/widgets/onboarding_layout.dart';
import '../../screens/onboarding/widgets/setup_rail.dart';
import '../../screens/onboarding/widgets/setup_transition.dart';
import '../../widgets/app_dialog.dart';
import '../../widgets/app_scaffold.dart';
import '../../widgets/app_window.dart';
import '../../widgets/buttons.dart';
import '../../widgets/page_dots.dart';
import '../window_frame.dart';
import 'installer_pages.dart';
import 'installer_progress.dart';

class InstallerApp extends StatefulWidget {
  const InstallerApp({super.key, required this.setup});

  final WindowsSetup setup;

  @override
  State<InstallerApp> createState() => _InstallerAppState();
}

enum _Stage { welcome, license, options, finish }

class _InstallerAppState extends State<InstallerApp> {
  late AppLanguage _language = deviceLanguage;
  late final _folder = TextEditingController(text: widget.setup.destination);
  _Stage _stage = _Stage.welcome;
  bool _shortcut = false;
  InstallPhase? _phase;
  bool _invalid = false;
  bool _failed = false;
  bool _launchFailed = false;
  bool get _busy => _phase != null && _phase != InstallPhase.complete;
  AppStrings get _strings => AppStrings.of(_language);

  @override
  void dispose() {
    _folder.dispose();
    super.dispose();
  }

  void _go(int index) {
    if (_busy || _stage == _Stage.finish) return;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _stage = _Stage.values[index];
      _invalid = false;
    });
  }

  Future<void> _browse() async {
    try {
      final result = await widget.setup.browse(_folder.text);
      if (!mounted || result == null || _busy) return;
      _folder.text = result;
      setState(() => _invalid = false);
    } on Exception {
      if (mounted) setState(() => _invalid = true);
    }
  }

  Future<void> _install() async {
    if (_phase != null) return;
    _setPhase(InstallPhase.checking);
    try {
      final installed = await widget.setup.install(
        _folder.text,
        _shortcut,
        onPhase: _setPhase,
      );
      if (!mounted) return;
      setState(() {
        _invalid = !installed;
        _phase = installed ? InstallPhase.complete : null;
        if (installed) _stage = _Stage.finish;
      });
    } on Exception {
      if (!mounted) return;
      setState(() {
        _failed = true;
        _phase = null;
        _stage = _Stage.finish;
      });
    }
  }

  void _setPhase(InstallPhase phase) {
    if (!mounted) return;
    setState(() {
      _invalid = false;
      _phase = phase;
    });
  }

  Future<void> _open() async {
    try {
      await widget.setup.requestLaunch();
      await WindowHost.close();
    } on Exception {
      if (mounted) setState(() => _launchFailed = true);
    }
  }

  @override
  Widget build(BuildContext context) => AppWindow(
    title: _strings.installerTitle,
    language: _language,
    home: AppScaffold(body: LayoutBuilder(builder: _layout)),
  );

  Widget _layout(BuildContext context, BoxConstraints size) {
    final s = _strings;
    final wide =
        size.maxWidth >= AppTheme.tabletMinWidth &&
        size.maxHeight >= 500 &&
        MediaQuery.textScalerOf(context).scale(16) <= 23;
    final language = SetupLanguageSwitch(
      strings: s,
      onChanged: (value) => setState(() => _language = value),
    );
    final rail = SetupRail(
      progress: (
        step: _stage.index,
        onReturn: _busy || _stage == _Stage.finish ? null : _go,
      ),
      labels: [
        s.installerWelcome,
        s.installerLicense,
        s.installerOptions,
        s.installerDone,
      ],
      strings: s,
      languageSwitch: language,
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 20),
    );
    return Column(
      children: [
        _caption(context, wide ? null : language),
        Expanded(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 960, maxHeight: 650),
              child: Row(
                children: [
                  if (wide) SizedBox(width: 290, child: rail),
                  Expanded(
                    child: Column(
                      children: [
                        Expanded(
                          child: SetupTransition.step(
                            step: _stage,
                            child: _page(context),
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
                          child: InstallerFooter(
                            phase: _phase,
                            strings: s,
                            actions: _actions,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _caption(BuildContext context, Widget? language) => SizedBox(
    height: AppTheme.captionHeight,
    child: Row(
      children: [
        if (language != null)
          Padding(padding: const EdgeInsets.only(left: 14), child: language),
        const Expanded(child: WindowCaption()),
        if (language != null && MediaQuery.widthOf(context) > 400)
          PageDots.setup(index: _stage.index, count: _Stage.values.length),
        SizedBox(width: WindowFrame.trailing(context)),
      ],
    ),
  );

  Widget _page(BuildContext context) => switch (_stage) {
    _Stage.welcome => InstallerWelcome(
      strings: _strings,
      version: widget.setup.version,
    ),
    _Stage.license => InstallerLicense(
      strings: _strings,
      text: widget.setup.license,
    ),
    _Stage.options => InstallerOptions(
      strings: _strings,
      folder: _folder,
      status: (existing: widget.setup.existing, invalid: _invalid, busy: _busy),
      shortcut: _shortcut,
      actions: (
        browse: _browse,
        changeShortcut: (value) => setState(() => _shortcut = value),
        edit: () {
          if (_invalid) setState(() => _invalid = false);
        },
      ),
    ),
    _Stage.finish => InstallerFinish(
      strings: _strings,
      failed: _failed,
      launchFailed: _launchFailed,
    ),
  };

  Widget _actions() {
    final s = _strings;
    if (_failed || _launchFailed) {
      return PillButton(label: s.actionClose, onTap: WindowHost.close);
    }
    if (_stage == _Stage.welcome) {
      return PillButton(
        label: s.obNext,
        trailingIcon: AppIcons.arrowRight,
        onTap: () => _go(1),
      );
    }
    final finished = _stage == _Stage.finish;
    final install = widget.setup.existing
        ? s.installerUpdate
        : s.installerInstall;
    return DecisionActions(
      actions: [
        (
          label: finished ? s.actionClose : s.actionBack,
          onPressed: finished ? WindowHost.close : () => _go(_stage.index - 1),
        ),
        if (finished)
          (label: s.desktopOpen, onPressed: _open)
        else if (_stage == _Stage.license)
          (label: s.installerAccept, onPressed: () => _go(2))
        else
          (label: install, onPressed: _install),
      ],
    );
  }
}
