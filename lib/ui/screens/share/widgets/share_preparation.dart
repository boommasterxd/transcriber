import 'package:material_ui/material_ui.dart';

import '../../../../core/fade_edges.dart';
import '../../../../core/l10n/app_strings.dart';
import '../../../../core/theme/app_icons.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/hover_icon.dart';
import '../../../widgets/app_bottom_sheet.dart';
import '../../../widgets/app_dialog.dart';
import '../../../widgets/dialog_heading.dart';
import '../../../widgets/glass.dart';
import '../../../widgets/voice_ribbon.dart';

/// Show feedback on a slow share handoff while leaving fast imports quiet.
class SharePreparation extends StatelessWidget {
  const SharePreparation({
    super.key,
    required this.strings,
    required this.onCancel,
  });

  final AppStrings strings;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) => SafeArea(
    minimum: const EdgeInsets.all(AppTheme.dockInset),
    child: Align(
      alignment: Alignment.bottomCenter,
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: AppTheme.motion(context, AppMotion.sheet),
        curve: const Interval(.38, 1, curve: AppMotion.enter),
        builder: (_, value, child) => value == 0
            ? const SizedBox.shrink()
            : Transform.translate(
                offset: Offset(0, 6 * (1 - value)),
                child: Opacity(opacity: value, child: child),
              ),
        child: _panel(context),
      ),
    ),
  );

  Widget _panel(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(maxWidth: 420),
    child: FadingScrollView(
      child: GlassSurface(
        radius: AppTheme.radiusSheet,
        padding: const EdgeInsets.fromLTRB(17, 7, 7, 7),
        child: Row(
          children: [
            const SizedBox(
              width: 58,
              child: VoiceRibbon(height: 37, moving: true),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Semantics(
                liveRegion: true,
                child: Text(
                  strings.audioPreparing,
                  style: Theme.of(context).textTheme.titleSmall,
                ),
              ),
            ),
            IconButton(
              onPressed: onCancel,
              icon: const MotionIcon(AppIcons.x),
              tooltip: strings.cancel,
            ),
          ],
        ),
      ),
    ),
  );
}

Future<void> showAudioImportFailure(BuildContext context, AppStrings strings) =>
    showAppBottomSheet<void>(
      context,
      useSafeArea: true,
      maxWidth: 420,
      builder: (context) => AppBottomSheetFrame(
        child: FadingScrollView(
          padding: AppTheme.modalSides.copyWith(bottom: 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 16,
            children: [
              DialogHeading.icon(
                strings.audioUnavailable,
                icon: AppIcons.fileAudio,
              ),
              Text(strings.audioImportFailed),
              DecisionActions(
                actions: [
                  (
                    label: strings.actionClose,
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
