import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/theme/app_icons.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/toast.dart';
import '../../../../data/models/speech_preferences.dart';
import '../../../../state/settings_controller.dart';
import '../../../../state/speech_preferences_controller.dart';
import '../../../widgets/app_search_bar.dart';
import '../../../widgets/state_message.dart';
import '../../../widgets/motion_transition.dart';
import 'dictionary_actions.dart';
import 'dictionary_motion.dart';
import 'dictionary_rows.dart';
import 'dictionary_term.dart';
import 'word_editor.dart';

enum _Tool { browse, add, search }

/// Terms flow at their natural width. Only the active edit needs a controller.
class DictionarySettings extends ConsumerStatefulWidget {
  const DictionarySettings({super.key, required this.words});
  final List<String> words;

  @override
  ConsumerState<DictionarySettings> createState() => _DictionarySettingsState();
}

class _DictionarySettingsState extends ConsumerState<DictionarySettings> {
  String _query = '';
  String? _editing;
  final _tool = ValueNotifier(_Tool.browse);

  @override
  void didUpdateWidget(DictionarySettings oldWidget) {
    super.didUpdateWidget(oldWidget);
    if ((_tool.value == _Tool.add &&
            widget.words.length >= SpeechPreferences.maxWords) ||
        (_tool.value == _Tool.search && widget.words.isEmpty)) {
      _tool.value = _Tool.browse;
      _query = '';
    }
    if (_editing != null && !widget.words.contains(_editing)) _editing = null;
  }

  @override
  void dispose() {
    _tool.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(stringsProvider);
    final words = widget.words;
    final filter = _query.trim().toLowerCase();
    final matches = filter.isEmpty
        ? words
        : words.where((word) => word.toLowerCase().contains(filter)).toList();
    return SliverMainAxisGroup(
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.only(bottom: AppTheme.rowGap),
            child: ValueListenableBuilder(
              valueListenable: _tool,
              builder: (_, tool, _) => MotionSwap.resizing(
                value: tool,
                crossFade: true,
                child: FocusScope(child: _header(s, tool)),
              ),
            ),
          ),
        ),
        SliverToBoxAdapter(
          child: MotionReveal(
            child: filter.isNotEmpty && matches.isEmpty
                ? Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: StateMessage(
                      icon: AppIcons.searchX,
                      title: s.noResults,
                      action: StateAction(
                        label: s.clearFilter,
                        icon: AppIcons.delete,
                        onPressed: () => _searchFor(''),
                      ),
                    ),
                  )
                : null,
          ),
        ),
        DictionaryMotion(
          words: matches,
          filter: filter,
          term: _term,
          layout: (terms, term) => DictionaryRows(
            words: terms,
            term: term,
            sourceWords: words,
            editing: _editing,
          ),
        ),
      ],
    );
  }

  Widget _term(String word) => _editing == word
      ? WordEditor(
          key: ValueKey(word),
          previous: word,
          onDone: () => setState(() => _editing = null),
        )
      : _Term(
          key: ValueKey(word),
          word: word,
          onEdit: () {
            if (_tool.value == _Tool.add) _closeTool();
            setState(() => _editing = word);
          },
        );

  void _closeTool() => _showTool(_Tool.browse);

  void _searchFor(String query) {
    // The outgoing search field can still deliver a debounced edit.
    if (_tool.value != _Tool.search) return;
    setState(() => _query = query);
  }

  void _showTool(_Tool tool) {
    FocusScope.of(context).unfocus();
    _tool.value = tool;
    if (_query.isNotEmpty || _editing != null) {
      setState(() {
        _query = '';
        _editing = null;
      });
    }
  }

  Widget _header(AppStrings s, _Tool tool) {
    if (tool == _Tool.browse) {
      return DictionaryActions(
        words: widget.words,
        onAdd: () => _showTool(_Tool.add),
        onSearch: () => _showTool(_Tool.search),
      );
    }
    return tool == _Tool.search ? _search(s) : WordEditor(onDone: _closeTool);
  }

  Widget _search(AppStrings s) => CallbackShortcuts(
    bindings: {const SingleActivator(LogicalKeyboardKey.escape): _closeTool},
    child: AppSearchBar(
      hint: s.wordSearch,
      search: (query: _query, onChanged: _searchFor),
      onToggle: _closeTool,
    ),
  );
}

class _Term extends ConsumerWidget {
  const _Term({required super.key, required this.word, required this.onEdit});
  final String word;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(stringsProvider);
    return DictionaryTerm(
      word: word,
      s: s,
      onEdit: onEdit,
      onRemove: () => _remove(context, ref, s),
    );
  }

  Future<void> _remove(
    BuildContext context,
    WidgetRef ref,
    AppStrings s,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    final writer = ref.read(speechPreferencesProvider.notifier);
    final removed = await writer.changeWord(previous: word);
    if (!messenger.mounted) return;
    if (!removed) {
      showAppToast(s.wordSaveError, isError: true, messenger: messenger);
      return;
    }
    messenger.hideCurrentSnackBar();
    messenger.showNotice(
      SnackBar(
        content: Text(s.wordRemoved),
        behavior: SnackBarBehavior.floating,
        action: SnackBarAction(
          label: s.undo,
          onPressed: () => writer.changeWord(next: word),
        ),
      ),
      kind: NoticeKind.removed,
    );
  }
}
