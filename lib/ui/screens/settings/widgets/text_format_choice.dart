import 'dart:math' as math;

import 'package:flutter/rendering.dart' show RenderAbstractViewport;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_icons.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/toast.dart';
import '../../../../data/models/speech_preferences.dart';
import '../../../../services/transcription/transcript_formatter.dart';
import '../../../../state/settings_controller.dart';
import '../../../../state/speech_preferences_controller.dart';
import '../../../widgets/surfaces.dart';
import 'speech_choice.dart';

/// One output style for recordings, files and dictation, independent of cleanup.
class TextFormatChoice extends ConsumerStatefulWidget {
  const TextFormatChoice({super.key, required this.value});

  final TranscriptFormat value;

  @override
  ConsumerState<TextFormatChoice> createState() => _TextFormatChoiceState();
}

class _TextFormatChoiceState extends ConsumerState<TextFormatChoice> {
  TranscriptFormat? _pending;

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(stringsProvider);
    final value = widget.value;
    final description = switch (value) {
      TranscriptFormat.standard => s.formatStandardBody,
      TranscriptFormat.structured => s.formatStructuredBody,
      TranscriptFormat.markdown => s.formatMarkdownBody,
    };
    return SurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 16,
        children: [
          SpeechChoice(
            title: s.textFormat,
            icon: AppIcons.notebookText,
            labels: [s.formatStandard, s.formatStructured, s.formatMarkdown],
            selectedIndex: value.index,
            onChanged: _select,
          ),
          SpeechExample(
            before: s.formatSample,
            after: value == TranscriptFormat.standard
                ? null
                : TranscriptFormatter(value).apply(s.formatSample),
            description: description,
            onResized: _revealAfterLayout,
          ),
        ],
      ),
    );
  }

  Future<void> _select(int index) async {
    final next = TranscriptFormat.values[index];
    if (widget.value == next) return;
    final saved = await ref
        .read(speechPreferencesProvider.notifier)
        .setFormat(next);
    if (!mounted) return;
    if (!saved) {
      showAppToast(
        ref.read(stringsProvider).wordSaveError,
        isError: true,
        messenger: ScaffoldMessenger.maybeOf(context),
      );
      return;
    }
    _pending = next == TranscriptFormat.standard ? null : next;
    if (MediaQuery.disableAnimationsOf(context)) _revealAfterLayout();
  }

  // The example can make a previously short page scrollable.
  void _revealAfterLayout() {
    if (_pending == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _pending != widget.value) return;
      _pending = null;
      _showExample();
    });
  }

  // Leave room for the edge fades and keep the selector in view at large sizes.
  void _showExample() {
    if (ModalRoute.isCurrentOf(context) == false) return;
    final position = Scrollable.maybeOf(context, axis: Axis.vertical)?.position;
    if (position == null || position.isScrollingNotifier.value) return;
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return;
    final viewport = RenderAbstractViewport.maybeOf(box);
    if (viewport == null) return;
    final top = viewport.getOffsetToReveal(box, 0).offset;
    final bottom =
        top + box.size.height + AppTheme.rowGap - position.viewportDimension;
    final offset = math.min(
      math.min(bottom, top - 20),
      position.maxScrollExtent,
    );
    if (offset <= position.pixels) return;
    if (MediaQuery.disableAnimationsOf(context)) {
      position.jumpTo(offset);
    } else {
      position.animateTo(
        offset,
        duration: AppMotion.glide,
        curve: AppMotion.travel,
      );
    }
  }
}
