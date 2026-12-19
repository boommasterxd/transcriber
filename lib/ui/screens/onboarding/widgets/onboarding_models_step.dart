import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../state/speech_preferences_controller.dart';
import '../../settings/model_settings_screen.dart';
import '../../settings/widgets/text_format_choice.dart';

/// Chooses models for the providers connected in the preceding step.
class OnboardingModelsStep extends ConsumerWidget {
  const OnboardingModelsStep({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final format = ref.watch(
      speechPreferencesProvider.select((state) => state.asData?.value.format),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ...modelSections(),
        if (format != null) ...[
          SizedBox(height: AppTheme.cardGap),
          TextFormatChoice(value: format),
        ],
      ],
    );
  }
}
