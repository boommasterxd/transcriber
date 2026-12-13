import 'package:material_ui/material_ui.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../widgets/load_failure.dart';
import '../../../widgets/motion.dart';
import '../../../widgets/state_message.dart';

class NoteDetailStatus extends StatelessWidget {
  const NoteDetailStatus({
    super.key,
    required this.loading,
    required this.strings,
    required this.retry,
  });

  final bool loading;
  final AppStrings strings;
  final VoidCallback? retry;

  @override
  Widget build(BuildContext context) {
    if (loading) {
      return Center(child: BusyDots(label: strings.loading, width: 36));
    }
    final reload = retry;
    return Center(
      child: SingleChildScrollView(
        child: reload == null
            ? StateMessage(
                icon: Icons.description_outlined,
                title: strings.noteGone,
              )
            : LoadFailure(
                message: strings.noteLoadFailed,
                strings: strings,
                retry: reload,
              ),
      ),
    );
  }
}
