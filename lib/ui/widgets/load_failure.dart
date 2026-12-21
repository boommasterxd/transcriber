import 'package:material_ui/material_ui.dart';

import '../../core/l10n/app_strings.dart';
import 'state_message.dart';
import '../../core/theme/app_icons.dart';

/// Recovery for local reads. Retrying never resends audio to a provider.
class LoadFailure extends StatelessWidget {
  const LoadFailure({
    super.key,
    required this.message,
    required this.strings,
    required this.retry,
    this.icon = AppIcons.folderX,
    this.compact = false,
  });

  final String message;
  final AppStrings strings;
  final VoidCallback retry;
  final IconData icon;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final action = StateAction(label: strings.retry, onPressed: retry);
    if (!compact) {
      return StateMessage(icon: icon, title: message, action: action);
    }
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [InlineNotice(message), const SizedBox(height: 10), action],
      ),
    );
  }
}
