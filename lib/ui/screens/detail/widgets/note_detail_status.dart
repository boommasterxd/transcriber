import 'package:material_ui/material_ui.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../widgets/load_failure.dart';
import '../../../widgets/motion.dart';

class NoteDetailStatus extends StatelessWidget {
  const NoteDetailStatus({
    super.key,
    required this.loading,
    required this.strings,
    required this.retry,
  });

  final bool loading;
  final AppStrings strings;
  final VoidCallback retry;

  @override
  Widget build(BuildContext context) => Center(
    child: loading
        ? BusyDots(label: strings.loading, width: 36)
        : SingleChildScrollView(
            child: LoadFailure(
              message: strings.noteLoadFailed,
              strings: strings,
              retry: retry,
            ),
          ),
  );
}
