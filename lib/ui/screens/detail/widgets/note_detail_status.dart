import 'package:material_ui/material_ui.dart';

import '../../../../core/fade_edges.dart';
import '../../../../core/l10n/app_strings.dart';
import '../../../../core/theme/app_theme.dart';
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
    if (loading) {
      return Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 744),
          child: FadingScrollView(
            primary: false,
            padding: const EdgeInsets.all(AppTheme.gutter),
            child: ContentLoading(
              label: strings.loading,
              shape: LoadingShape.reader,
            ),
          ),
        ),
      );
    }
    final reload = retry;
    return Center(
      child: FadingScrollView(
        primary: false,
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
