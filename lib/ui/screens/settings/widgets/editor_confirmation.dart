import 'package:material_ui/material_ui.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/theme/app_icons.dart';
import '../../../../core/theme/app_palette.dart';
import '../../../../core/theme/hover_icon.dart';
import '../../../../data/catalog/model_name.dart';
import '../../../../data/catalog/remote_catalog.dart';
import '../../../../data/models/speech_preferences.dart';
import '../../../widgets/app_bottom_sheet.dart';
import '../../../widgets/app_dialog.dart';
import '../../../widgets/dialog_heading.dart';
import '../../../widgets/model_label.dart';
import '../../../widgets/provider_logo.dart';
import '../../../widgets/surfaces.dart';

Future<bool> confirmEditor(
  BuildContext context,
  AppStrings s,
  CleanupEditor editor, {
  required bool dictation,
  bool changing = false,
}) async =>
    await showAppBottomSheet<bool>(
      context,
      useSafeArea: true,
      builder: (_) => _AdvancedSheet(s, editor, dictation, changing),
    ) ??
    false;

class _AdvancedSheet extends StatelessWidget {
  const _AdvancedSheet(this.s, this.editor, this.dictation, this.changing);
  final AppStrings s;
  final CleanupEditor editor;
  final bool dictation;
  final bool changing;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final t = Theme.of(context).textTheme;
    return AppBottomSheetFrame.scrolling(
      heading: DialogHeading.icon(s.cleanupTitle, icon: AppIcons.spellCheck),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              ProviderLogo(provider: editor.provider, size: 22),
              const SizedBox(width: 10),
              Expanded(
                child: ModelLabel(
                  '${RemoteCatalog.provider(editor.provider).name} · ${modelName(editor.modelId)}',
                  style: t.titleSmall,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(dictation ? s.cleanupCostLive : s.cleanupCost),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              MotionIcon(AppIcons.clock, size: 18, color: p.accentDeep),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  dictation ? s.cleanupDelayLive : s.cleanupDelay,
                  style: t.bodyMedium,
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          if (!changing)
            SurfaceCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    s.cleanupExample,
                    style: t.labelLarge?.copyWith(color: p.accentDeep),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    s.cleanupBefore,
                    style: t.bodyMedium?.copyWith(color: p.muted),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: MotionIcon(
                      AppIcons.arrowDown,
                      size: 17,
                      color: p.action,
                    ),
                  ),
                  Text(s.cleanupAfter, style: t.titleMedium),
                ],
              ),
            ),
          const SizedBox(height: 20),
          DecisionActions.confirm(
            context,
            labels: (
              cancel: s.cancel,
              confirm: changing ? s.shSave : s.cleanupConfirm,
            ),
          ),
        ],
      ),
    );
  }
}
