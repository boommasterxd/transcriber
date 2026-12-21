import 'package:material_ui/material_ui.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/platform.dart';
import '../../../../core/theme/app_icons.dart';
import '../../../../core/theme/app_palette.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/hover_icon.dart';

class DictionaryTerm extends StatelessWidget {
  const DictionaryTerm({
    super.key,
    required this.word,
    required this.s,
    required this.onRemove,
    this.onEdit,
  });

  final String word;
  final AppStrings s;
  final VoidCallback onRemove;
  final VoidCallback? onEdit;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Material(
      color: p.card,
      shape: p.termShape,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onEdit,
        hoverColor: p.accentSoft,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(13, 7, 2, 7),
                child: Text(
                  word,
                  style: Theme.of(context).textTheme.labelLarge,
                ),
              ),
            ),
            IconButton(
              tooltip: '${s.wordRemove} · $word',
              onPressed: onRemove,
              style: p.removeTerm,
              icon: MotionIcon(AppIcons.x, size: isDesktop ? 15 : 18),
            ),
          ],
        ),
      ),
    );
  }
}
