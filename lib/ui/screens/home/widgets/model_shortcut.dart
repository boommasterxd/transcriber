import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_palette.dart';
import '../../../../state/settings_controller.dart';
import '../../../navigation_routes.dart';
import '../../../widgets/provider_logo.dart';
import '../../settings/api_keys_screen.dart';
import '../../settings/model_settings_screen.dart';

/// A shortcut to the exact setting that needs attention.
class ModelShortcut extends StatelessWidget {
  const ModelShortcut({super.key, required this.status});

  final HomeModelStatus status;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final color = status.warning ? palette.coralInk : palette.muted;
    return Tooltip(
      message: status.label,
      excludeFromSemantics: true,
      child: TextButton.icon(
        onPressed: () {
          FocusScope.of(context).unfocus();
          Navigator.of(context).push<void>(
            fadeSlideRoute(
              context,
              status.warning
                  ? const ApiKeysScreen()
                  : const ModelSettingsScreen(),
            ),
          );
        },
        style: TextButton.styleFrom(
          foregroundColor: color,
          minimumSize: const Size(48, 48),
          padding: const EdgeInsets.symmetric(horizontal: 6),
          alignment: AlignmentDirectional.centerStart,
        ),
        icon: switch (status.missingKeyProvider) {
          final provider? => ProviderLogo(provider: provider, size: 18),
          null => const Icon(Icons.tune_rounded, size: 18),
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
            const Icon(Icons.chevron_right_rounded, size: 17),
          ],
        ),
      ),
    );
  }
}
