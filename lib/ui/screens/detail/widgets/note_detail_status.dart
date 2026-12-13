import 'package:material_ui/material_ui.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../widgets/content_loading.dart';
import '../../../widgets/load_failure.dart';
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
    final reload = retry;
    if (loading) {
      return Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 744),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: ContentLoading(
              label: strings.loading,
              shape: LoadingShape.reader,
            ),
          ),
        ),
      );
    }
    return Center(
      child: SingleChildScrollView(
        child: reload == null
            ? StateMessage(
                icon: Icons.description_outlined,
                title: strings.noteGone,
              )
            : LoadFailure(
                message: strings.noteLoadFailed,
                icon: Icons.description_outlined,
                strings: strings,
                retry: reload,
              ),
      ),
    );
  }
}
