import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/platform.dart';
import '../../../../core/theme/app_icons.dart';
import '../../../../core/theme/app_palette.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/hover_icon.dart';
import '../../../../core/toast.dart';
import '../../../../data/models/speech_preferences.dart';
import '../../../../state/settings_controller.dart';
import '../../../../state/speech_preferences_controller.dart';
import '../../../widgets/app_search_bar.dart';
import '../../../widgets/state_message.dart';
import '../../../widgets/motion_transition.dart';
import '../../../widgets/surfaces.dart';
import 'dictionary_actions.dart';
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
    _widths.removeWhere((word, _) => !widget.words.contains(word));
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
              builder: (_, tool, _) => MotionSize(
                child: MotionPane(
                  value: tool,
                  entryOffset: tool == _Tool.browse
                      ? const Offset(-12, 0)
                      : Offset(isDesktop ? 24 : 14, 0),
                  child: _header(s, tool),
                ),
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
                        onPressed: _closeTool,
                      ),
                    ),
                  )
                : null,
          ),
        ),
        if (matches.isNotEmpty)
          SurfaceCard.sliver(context, slivers: [_terms(context, matches)]),
      ],
    );
  }

  final _widths = <String, double>{};

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _widths.clear();
  }

  Widget _terms(BuildContext context, List<String> matches) {
    final style = Theme.of(context).textTheme.labelLarge;
    final scaler = MediaQuery.textScalerOf(context);
    final direction = Directionality.of(context);
    final locale = Localizations.maybeLocaleOf(context);
    final widths = [
      for (final word in matches)
        _widths.putIfAbsent(word, () {
          final painter = TextPainter(
            text: TextSpan(text: word, style: style),
            textDirection: direction,
            textScaler: scaler,
            locale: locale,
          );
          try {
            painter.layout();
            return painter.width + 15 + AppTheme.fieldActionExtent;
          } finally {
            painter.dispose();
          }
        }),
    ];
    double? previous;
    late Widget list;
    return SliverLayoutBuilder(
      builder: (_, constraints) {
        final width = constraints.crossAxisExtent;
        if (width != previous) {
          previous = width;
          list = _rows(matches, widths, width);
        }
        return list;
      },
    );
  }

  Widget _rows(List<String> words, List<double> widths, double width) {
    final rows = <List<String>>[];
    final indices = <Key, int>{};
    var remaining = 0.0;
    for (var i = 0; i < words.length; i++) {
      final word = words[i];
      final extent = word == _editing ? width : widths[i];
      if (rows.isEmpty || remaining < extent) {
        indices[ValueKey(word)] = rows.length;
        rows.add([]);
        remaining = width;
      }
      rows.last.add(word);
      remaining -= extent + 8;
    }
    return SliverList.builder(
      itemCount: rows.length,
      findChildIndexCallback: (key) => indices[key],
      itemBuilder: (_, i) => Padding(
        key: ValueKey(rows[i].first),
        padding: EdgeInsets.only(bottom: i == rows.length - 1 ? 0 : 8),
        child: Wrap(
          spacing: 8,
          runSpacing: 8,
          children: rows[i].map(_term).toList(),
        ),
      ),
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
      query: _query,
      onChanged: (query) => setState(() => _query = query),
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
    final p = context.palette;
    return Material(
      color: p.chip,
      shape: p.termShape,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onEdit,
        hoverColor: p.accentSoft,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(13, 7, 2, 7),
                child: Text(
                  word,
                  style: Theme.of(context).textTheme.labelLarge,
                ),
              ),
            ),
            IconButton(
              tooltip: '${s.wordRemove} · $word',
              onPressed: () => _remove(context, ref, s),
              style: p.removeTerm,
              icon: MotionIcon(AppIcons.x, size: isDesktop ? 15 : 18),
            ),
          ],
        ),
      ),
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
