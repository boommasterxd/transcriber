import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/theme/app_icons.dart';
import '../../../../core/theme/app_palette.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/hover_icon.dart';
import '../../../../core/toast.dart';
import '../../../../data/models/speech_preferences.dart';
import '../../../../services/share/dictionary_file.dart';
import '../../../../services/share/text_document.dart';
import '../../../../state/settings_controller.dart';
import '../../../../state/speech_preferences_controller.dart';
import '../../../widgets/hover_group.dart';
import '../../../widgets/hover_menu.dart';
import '../../../widgets/state_message.dart';
import '../../../widgets/toolbar.dart';
import 'dictionary_dialogs.dart';

enum _Action { load, save, help }

class DictionaryActions extends ConsumerStatefulWidget {
  const DictionaryActions({
    super.key,
    required this.words,
    required this.onAdd,
    required this.onSearch,
  });
  final List<String> words;
  final VoidCallback onAdd;
  final VoidCallback onSearch;

  @override
  ConsumerState<DictionaryActions> createState() => _DictionaryActionsState();
}

class _DictionaryActionsState extends ConsumerState<DictionaryActions> {
  bool _busy = false;

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(stringsProvider);
    final empty = widget.words.isEmpty;
    final full = widget.words.length >= SpeechPreferences.maxWords;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _header(
          s,
          ToolbarGroup([
            if (!full) ...[
              ToolbarAction(
                AppIcons.plus,
                s.wordAdd,
                _busy ? null : widget.onAdd,
              ),
              const ToolbarDivider(),
            ],
            if (empty)
              ToolbarAction(
                AppIcons.circleQuestionMark,
                s.dictionaryHelp,
                () => showDictionaryHelp(context, s),
              )
            else ...[
              ToolbarAction(
                AppIcons.search,
                s.wordSearch,
                _busy ? null : widget.onSearch,
              ),
              const ToolbarDivider(),
              HoverTarget.pill(
                enabled: !_busy,
                child: SizedBox.fromSize(
                  size: AppTheme.controlSize,
                  child: _menu(s),
                ),
              ),
            ],
          ]),
          actionCount: empty || full ? 2 : 3,
        ),
        if (full) ...[const SizedBox(height: 10), Text(s.wordFull)],
        if (empty) ...[
          const SizedBox(height: 24),
          StateMessage(
            icon: AppIcons.bookOpen,
            title: s.wordEmpty,
            action: StateAction(
              label: s.wordFileImport,
              icon: AppIcons.upload,
              onPressed: () => _run(s, _import),
            ),
          ),
        ],
      ],
    );
  }

  Widget _header(AppStrings s, Widget tools, {required int actionCount}) {
    final title = Padding(
      padding: EdgeInsetsDirectional.only(start: AppTheme.cardInset),
      child: _summary(s),
    );
    return LayoutBuilder(
      builder: (context, bounds) {
        // Keep enough room for the longest heading word and the counter.
        final titleWidth = MediaQuery.textScalerOf(context).scale(17) * 5;
        final toolbarWidth =
            actionCount * AppTheme.controlExtent + actionCount - 1;
        final available = bounds.maxWidth - AppTheme.cardInset - toolbarWidth;
        if (available < titleWidth + 8) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 8,
            children: [
              title,
              Align(alignment: AlignmentDirectional.centerEnd, child: tools),
            ],
          );
        }
        return Row(
          spacing: 8,
          children: [
            Expanded(child: title),
            tools,
          ],
        );
      },
    );
  }

  Widget _menu(AppStrings s) {
    final palette = context.palette;
    return PopupMenuButton<_Action>(
      tooltip: s.dictionaryMenu,
      enabled: !_busy,
      icon: const MotionIcon(AppIcons.ellipsis),
      iconColor: Theme.of(context).colorScheme.onSurfaceVariant,
      iconSize: AppTheme.toolbarIconSize,
      padding: EdgeInsets.zero,
      style: AppButtons.groupedIcon,
      position: PopupMenuPosition.under,
      offset: const Offset(0, 10),
      popUpAnimationStyle: AppTheme.overlayMotion(context),
      requestFocus: true,
      clipBehavior: Clip.antiAlias,
      onSelected: (action) => switch (action) {
        _Action.load => _run(s, _import),
        _Action.save => _run(s, _export),
        _Action.help => showDictionaryHelp(context, s),
      },
      itemBuilder: (_) => [
        HoverMenu<_Action>(
          items: [
            if (widget.words.length < SpeechPreferences.maxWords)
              menuAction(
                _Action.load,
                AppIcons.upload,
                s.wordFileImport,
                palette.ink,
              ),
            menuAction(
              _Action.save,
              AppIcons.download,
              s.wordFileExport,
              palette.ink,
            ),
            const PopupMenuDivider(height: 9),
            menuAction(
              _Action.help,
              AppIcons.circleQuestionMark,
              s.dictionaryHelp,
              palette.ink,
            ),
          ],
        ),
      ],
    );
  }

  Widget _summary(AppStrings s) {
    final type = Theme.of(context).textTheme;
    return Wrap(
      spacing: 9,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Semantics(
          header: true,
          child: Text(s.wordsSaved, style: type.titleMedium),
        ),
        Text(
          '${widget.words.length} / ${SpeechPreferences.maxWords}',
          style: type.labelMedium?.copyWith(color: context.palette.muted),
        ),
      ],
    );
  }

  Future<void> _run(
    AppStrings s,
    Future<void> Function(AppStrings) action,
  ) async {
    if (_busy) return;
    FocusScope.of(context).unfocus();
    setState(() => _busy = true);
    try {
      await action(s);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _notice(String message, {bool error = false}) {
    if (!mounted) return;
    showAppToast(
      message,
      isError: error,
      messenger: ScaffoldMessenger.of(context),
    );
  }

  Future<void> _import(AppStrings s) async {
    try {
      final bytes = await openDictionaryFile(s.wordFileTypes);
      if (!mounted || bytes == null) return;
      final current = ref.read(speechPreferencesProvider).requireValue;
      final (:added, :duplicates) = DictionaryFile.preview(bytes, current);
      if (added.isEmpty) return _notice(s.wordFileKnown);
      final accepted = await confirmDictionaryImport(
        context,
        s,
        added,
        duplicates,
      );
      if (!mounted || accepted == null || accepted.isEmpty) return;
      final saved = await ref
          .read(speechPreferencesProvider.notifier)
          .changeWord(next: accepted.join('\n'));
      _notice(
        saved ? s.wordsImported(accepted.length) : s.wordSaveError,
        error: !saved,
      );
    } on DictionaryFileError catch (error) {
      _notice(switch (error) {
        DictionaryFileError.empty => s.wordFileEmpty,
        DictionaryFileError.full => s.wordCapacity,
        DictionaryFileError.invalidTerm => s.wordInvalid,
        DictionaryFileError.tooLarge => s.wordFileTooLarge,
        DictionaryFileError.unreadable => s.wordReadFailed,
      }, error: error != DictionaryFileError.empty);
    } on Exception {
      _notice(s.wordReadFailed, error: true);
    }
  }

  Future<void> _export(AppStrings s) async {
    final words = widget.words;
    final format = await chooseDictionaryFormat(context, s, words);
    if (!mounted || format == null) return;
    final csv = format == TextDocument.dictionaryCsv;
    try {
      final text = DictionaryFile.encode(words, csv: csv);
      final saved = await format.save(
        text,
        csv ? 'CSV' : s.desktopText,
        s.dictionaryExport,
      );
      if (saved) _notice(s.wordFileSaved);
    } on Exception {
      _notice(s.exportFailed, error: true);
    }
  }
}
