import 'package:material_ui/material_ui.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/theme/app_icons.dart';
import '../../../../core/theme/app_palette.dart';
import '../../../../core/theme/hover_icon.dart';

/// The transcript remains readable, including in an unsaved preview.
class SummaryFailureNotice extends StatelessWidget {
  const SummaryFailureNotice({super.key, required this.strings});

  final AppStrings strings;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final type = Theme.of(context).textTheme;
    return Semantics(
      liveRegion: true,
      container: true,
      child: Container(
        padding: const EdgeInsets.all(15),
        decoration: BoxDecoration(
          color: p.surface,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            DecoratedBox(
              decoration: BoxDecoration(shape: BoxShape.circle, color: p.bg),
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: MotionIcon(AppIcons.info, color: p.coralInk, size: 19),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    strings.summaryFailedTitle,
                    style: type.titleSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(strings.summaryFailedBody, style: type.bodySmall),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
