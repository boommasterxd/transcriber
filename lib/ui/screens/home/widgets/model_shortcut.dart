import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_icons.dart';
import '../../../../core/theme/app_palette.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/hover_icon.dart';
import '../../../../state/settings_controller.dart';
import '../../../navigation_routes.dart';
import '../../../widgets/provider_logo.dart';
import '../../settings/api_keys_screen.dart';
import '../../settings/model_settings_screen.dart';

/// A shortcut to the exact setting that needs attention.
class ModelShortcut extends StatelessWidget {
  const ModelShortcut({
    super.key,
    required this.status,
    required this.leadingInset,
  });

  static const _iconSize = 18.0;
  // The round caps of the slider rails start at 2 in the 24-unit view box.
  static const _sliderInset = _iconSize * 2 / 24;

  final HomeModelStatus status;
  final double leadingInset;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: status.label,
      excludeFromSemantics: true,
      child: TextButton.icon(
        onPressed: () {
          FocusScope.of(context).unfocus();
          openSettingsRoute(
            context,
            initialPage: status.warning
                ? const ApiKeysScreen()
                : const ModelSettingsScreen(),
          );
        },
        style: context.palette.linkedStatus(
          start: leadingInset - (status.warning ? 0 : _sliderInset),
          warning: status.warning,
        ),
        icon: switch (status.missingKeyProvider) {
          final provider? => ProviderLogo(provider: provider, size: _iconSize),
          null => const MotionIcon(AppIcons.slidersHorizontal, size: _iconSize),
        },
        label: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: Text(
                status.label,
                maxLines: status.warning ? 2 : 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
            const SizedBox(width: 2),
            const MotionIcon(AppIcons.chevronRight, size: 17),
          ],
        ),
      ),
    );
  }
}
