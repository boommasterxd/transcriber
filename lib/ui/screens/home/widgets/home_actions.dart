import 'package:material_ui/material_ui.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/theme/app_palette.dart';
import '../../../navigation.dart';
import '../../../widgets/buttons.dart';
import '../../../widgets/glass.dart';
import '../../../widgets/voice_ribbon.dart';

/// Primary actions stay in reach while the transcript list moves underneath.
class CaptureDock extends StatelessWidget {
  const CaptureDock({
    super.key,
    required this.strings,
    required this.onPickFile,
  });

  final AppStrings strings;
  final VoidCallback onPickFile;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final compact =
          constraints.maxWidth < 342 ||
          MediaQuery.textScalerOf(context).scale(16) > 18;
      return GlassSurface(
        floating: true,
        padding: const EdgeInsets.all(6),
        child: Row(
          children: [
            _ImportButton(
              strings: strings,
              compact: compact,
              onTap: onPickFile,
            ),
            const SizedBox(width: 4),
            Expanded(
              child: PillButton(
                icon: Icons.mic_rounded,
                label: strings.tabRecord,
                onTap: () => AppNavigator.openRecord(context),
              ),
            ),
          ],
        ),
      );
    },
  );

  static double clearance(BuildContext context) =>
      88 + MediaQuery.textScalerOf(context).scale(18) * 2;
}

class _ImportButton extends StatelessWidget {
  const _ImportButton({
    required this.strings,
    required this.onTap,
    required this.compact,
  });

  final AppStrings strings;
  final VoidCallback onTap;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final icon = Icon(
      Icons.file_upload_outlined,
      size: 23,
      color: context.palette.ink,
    );
    final content = Padding(
      padding: EdgeInsets.symmetric(horizontal: compact ? 4 : 12),
      child: PressableScale(
        action: (
          label: strings.pickTitle,
          onActivate: onTap,
          focusBorderRadius: BorderRadius.circular(28),
          selected: null,
          inMutuallyExclusiveGroup: false,
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 54, minWidth: 52),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              icon,
              if (!compact) ...[
                const SizedBox(width: 6),
                Text(
                  strings.importAudio,
                  style: Theme.of(context).textTheme.titleMedium
                      ?.copyWith(fontSize: 16),
                ),
              ],
            ],
          ),
        ),
      ),
    );
    return compact
        ? Tooltip(
            message: strings.pickTitle,
            excludeFromSemantics: true,
            child: content,
          )
        : content;
  }
}

class HomeEmptyState extends StatelessWidget {
  const HomeEmptyState({
    super.key,
    required this.title,
    this.searching = false,
  });
  final String title;
  final bool searching;

  @override
  Widget build(BuildContext context) => Center(
    child: SingleChildScrollView(
      padding: const EdgeInsets.symmetric(vertical: 20),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (searching)
              Icon(
                Icons.search_off_rounded,
                color: context.palette.muted,
                size: 48,
              )
            else
              const VoiceRibbon(height: 106),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
              child: Text(
                title,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.titleLarge,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
