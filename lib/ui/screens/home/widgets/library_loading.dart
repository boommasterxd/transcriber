import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../widgets/content_loading.dart';

/// Keep the loading cue close to the library header, including under the IME.
class LibraryLoading extends StatelessWidget {
  const LibraryLoading({super.key, required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final visibleHeight =
        MediaQuery.heightOf(context) - MediaQuery.viewInsetsOf(context).bottom;
    return Align(
      alignment: Alignment.topCenter,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppTheme.gutter,
          20,
          AppTheme.gutter,
          12,
        ),
        child: ContentLoading(
          label: label,
          shape: visibleHeight < 440
              ? LoadingShape.libraryCompact
              : LoadingShape.library,
        ),
      ),
    );
  }
}
