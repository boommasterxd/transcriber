import 'package:material_ui/material_ui.dart';

import '../../../core/fade_edges.dart';
import '../../../core/l10n/app_strings.dart';
import '../../../core/theme/app_icons.dart';
import '../../../core/theme/app_palette.dart';
import '../../../core/theme/app_theme.dart';
import '../../widgets/app_switch.dart';
import '../../widgets/pill_input.dart';
import '../../widgets/preference_layout.dart';
import '../../widgets/surfaces.dart';

class InstallerWelcome extends StatelessWidget {
  const InstallerWelcome({
    super.key,
    required this.strings,
    required this.version,
  });

  final AppStrings strings;
  final String version;

  @override
  Widget build(BuildContext context) {
    final type = Theme.of(context).textTheme;
    return _Page(
      intro: [
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: Image.asset(
            'assets/images/launcher/blue.png',
            width: 76,
            height: 76,
            excludeFromSemantics: true,
          ),
        ),
        const SizedBox(height: 18),
        _Heading(strings.installerTitle),
        const SizedBox(height: 6),
        Text('Windows · ${strings.appVersion} $version', style: type.bodySmall),
        const SizedBox(height: 24),
        Text(strings.installerIntro, style: type.bodyLarge),
        const SizedBox(height: 24),
      ],
      panel: SurfaceCard(
        highlighted: true,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(AppIcons.keyRound, color: context.palette.action, size: 19),
            const SizedBox(width: 12),
            Expanded(child: Text(strings.installerKey, style: type.bodyMedium)),
          ],
        ),
      ),
    );
  }
}

class InstallerLicense extends StatelessWidget {
  const InstallerLicense({
    super.key,
    required this.strings,
    required this.text,
  });
  final AppStrings strings;
  final String text;

  // Keep the license paragraphs, but let the window determine line length.
  String get _paragraphs => text
      .trim()
      .replaceAll('\r\n', '\n')
      .split('\n\n')
      .map((paragraph) => paragraph.replaceAll('\n', ' '))
      .join('\n\n');

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(24, 12, 24, 4),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Heading(strings.installerLicense),
        const SizedBox(height: 16),
        Expanded(
          child: SurfaceCard(
            clip: true,
            padding: EdgeInsets.zero,
            child: SingleChildScrollView(
              primary: true,
              padding: const EdgeInsets.all(20),
              child: SelectableText(
                _paragraphs,
                style: Theme.of(context).textTheme.bodyMedium,
              ),
            ),
          ),
        ),
      ],
    ),
  );
}

class InstallerOptions extends StatelessWidget {
  const InstallerOptions({
    super.key,
    required this.strings,
    required this.folder,
    required this.status,
    required this.shortcut,
    required this.actions,
  });

  final AppStrings strings;
  final TextEditingController folder;
  final ({bool existing, bool invalid, bool busy}) status;
  final bool shortcut;
  final ({
    VoidCallback browse,
    ValueChanged<bool> changeShortcut,
    VoidCallback edit,
  })
  actions;

  @override
  Widget build(BuildContext context) => _Page(
    intro: [
      _Heading(strings.installerLocation),
      const SizedBox(height: 12),
      Text(status.existing ? strings.installerExisting : strings.installerUser),
      const SizedBox(height: 20),
    ],
    panel: status.existing
        ? SurfaceCard(child: SelectableText(folder.text))
        : PreferenceLayout.card(
            child: Column(
              children: [
                Padding(
                  padding: PreferenceLayout.padding.copyWith(
                    bottom: AppTheme.rowGap,
                  ),
                  child: _destination(context),
                ),
                AppSwitchTile(
                  title: Text(strings.installerShortcut),
                  value: shortcut,
                  onChanged: status.busy ? null : actions.changeShortcut,
                ),
              ],
            ),
          ),
  );

  Widget _destination(BuildContext context) => Semantics(
    label: strings.installerLocation,
    child: TextField(
      controller: folder,
      enabled: !status.busy,
      onChanged: (_) => actions.edit(),
      autocorrect: false,
      enableSuggestions: false,
      textAlignVertical: AppFields.alignment,
      style: AppFields.text(context),
      decoration:
          pillInput(
            context,
            hint: strings.installerLocation,
            trailing: fieldAction(
              tooltip: strings.installerBrowse,
              onPressed: status.busy ? null : actions.browse,
              icon: AppIcons.folder,
            ),
          ).copyWith(
            errorMaxLines: 6,
            errorText: status.invalid ? strings.installerLocationError : null,
          ),
    ),
  );
}

class InstallerFinish extends StatelessWidget {
  const InstallerFinish({
    super.key,
    required this.strings,
    required this.failed,
    required this.launchFailed,
  });
  final AppStrings strings;
  final bool failed;
  final bool launchFailed;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: CircleAvatar(
            radius: 32,
            backgroundColor: failed ? p.coralSoft : p.mintSoft,
            child: Icon(
              failed ? AppIcons.circleAlert : AppIcons.check,
              size: 32,
              color: failed ? p.coralInk : p.mintInk,
            ),
          ),
        ),
        const SizedBox(height: 22),
        _Heading(failed ? strings.errorTitle : strings.installerSuccess),
        const SizedBox(height: 12),
        Text(
          failed
              ? strings.installerFailure
              : launchFailed
              ? strings.installerLaunchError
              : strings.installerPin,
        ),
      ],
    );
    return _Page(
      panel: failed || launchFailed
          ? Padding(padding: EdgeInsets.all(AppTheme.cardInset), child: content)
          : SurfaceCard(child: content),
    );
  }
}

class _Heading extends StatelessWidget {
  const _Heading(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Semantics(
    header: true,
    liveRegion: true,
    child: Text(text, style: Theme.of(context).textTheme.headlineLarge),
  );
}

class _Page extends StatelessWidget {
  const _Page({this.intro = const [], required this.panel});
  final List<Widget> intro;
  final Widget panel;

  static const _gutter = AppTheme.groupGap;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, bounds) => FadingScrollView(
      primary: false,
      padding: const EdgeInsets.symmetric(vertical: _gutter),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          minHeight: (bounds.maxHeight - 2 * _gutter).clamp(0, double.infinity),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (intro.isNotEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: _gutter),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: intro,
                ),
              ),
            // Align the panel's content with the page heading.
            Padding(
              padding: EdgeInsets.symmetric(
                horizontal: _gutter - AppTheme.cardInset,
              ),
              child: panel,
            ),
          ],
        ),
      ),
    ),
  );
}
