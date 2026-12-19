import 'package:material_ui/material_ui.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_icons.dart';
import '../../core/theme/hover_icon.dart';
import '../../core/toast.dart';
import '../../services/desktop/desktop_host.dart';
import '../../services/share/text_document.dart';
import 'app_dialog.dart';
import 'dialog_heading.dart';
import 'preference_layout.dart';

enum _Export { copy, save }

Future<void> shareOnDesktop(
  BuildContext context,
  AppStrings strings,
  String text,
  String title,
) async {
  if (await DesktopHost.share(text, title) || !context.mounted) return;
  final choice = await showDialog<_Export>(
    context: context,
    animationStyle: materialDialogMotion(context),
    builder: (context) => DialogFrame(
      maxWidth: 360,
      children: [
        DialogHeading.icon(strings.actionShare, icon: AppIcons.share),
        const SizedBox(height: 12),
        PreferenceLayout(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              PreferenceTile(
                leading: const MotionIcon(AppIcons.copy),
                title: Text(strings.desktopCopy),
                onTap: () => Navigator.pop(context, _Export.copy),
              ),
              PreferenceTile(
                leading: const MotionIcon(AppIcons.download),
                title: Text(strings.desktopSave),
                onTap: () => Navigator.pop(context, _Export.save),
              ),
            ],
          ),
        ),
      ],
    ),
  );
  if (choice == _Export.save) {
    await TextDocument.note.save(
      text,
      strings.desktopText,
      strings.desktopSave,
    );
  } else if (choice == _Export.copy) {
    await DesktopHost.copy(text);
    if (context.mounted) {
      showAppToast(
        strings.shCopied,
        messenger: ScaffoldMessenger.maybeOf(context),
      );
    }
  }
}
