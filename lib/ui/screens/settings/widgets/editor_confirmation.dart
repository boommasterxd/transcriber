import 'package:material_ui/material_ui.dart';

import '../../../../core/fade_edges.dart';
import '../../../../core/l10n/app_strings.dart';
import '../../../../core/platform.dart';
import '../../../../core/theme/app_icons.dart';
import '../../../../core/theme/app_palette.dart';
import '../../../../data/catalog/model_name.dart';
import '../../../../data/catalog/remote_catalog.dart';
import '../../../../data/models/speech_preferences.dart';
import '../../../widgets/app_bottom_sheet.dart';
import '../../../widgets/buttons.dart';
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
    final title = Semantics(
      header: true,
      child: Text(s.cleanupTitle, style: t.headlineSmall),
    );
    return AppBottomSheetFrame(
      desktopHeader: DialogHeading(title),
      child: FadingScrollView(
        color: isDesktop ? DialogTheme.of(context).backgroundColor : null,
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (!isDesktop) ...[title, const SizedBox(height: 18)],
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
                Icon(AppIcons.clock, size: 18, color: p.accentDeep),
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
                padding: const EdgeInsets.all(16),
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
                      child: Icon(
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
            PillButton(
              label: changing ? s.shSave : s.cleanupConfirm,
              onTap: () => Navigator.pop(context, true),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(s.cancel),
            ),
          ],
        ),
      ),
    );
  }
}
