import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/theme/app_palette.dart';
import '../../../../core/toast.dart';
import '../../../../data/catalog/remote_catalog.dart';
import '../../../../data/models/speech_preferences.dart';
import '../../../../state/settings_controller.dart';
import '../../../../state/speech_preferences_controller.dart';
import '../../../widgets/state_message.dart';
import '../../../widgets/motion_list.dart';
import '../../../widgets/motion_transition.dart';
import '../../../widgets/provider_logo.dart';
import '../../home/widgets/home_search_bar.dart';
import 'word_editor.dart';

/// Only rows in the viewport need editors or gesture handlers.
class DictionarySettings extends ConsumerStatefulWidget {
  const DictionarySettings({super.key, required this.words});
  final List<String> words;

  @override
  ConsumerState<DictionarySettings> createState() => _DictionarySettingsState();
}

class _DictionarySettingsState extends ConsumerState<DictionarySettings> {
  String _query = '';
  String? _editing;
  bool _searching = false;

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
        SliverToBoxAdapter(child: MotionSize(child: _header(s))),
        SliverToBoxAdapter(
          child: MotionReveal(
            child: matches.isEmpty
                ? Padding(
                    padding: EdgeInsets.only(top: _searching ? 6 : 28),
                    child: !_searching
                        ? StateMessage(
                            icon: Icons.menu_book_rounded,
                            title: s.wordEmpty,
                          )
                        : StateMessage(
                            icon: Icons.search_off_rounded,
                            title: s.noResults,
                            action: StateAction(
                              label: s.clearFilter,
                              icon: Icons.backspace_outlined,
                              onPressed: _toggleSearch,
                            ),
                          ),
                  )
                : null,
          ),
        ),
        MotionList<String>(
          items: matches,
          identify: (word) => word,
          builder: (i) => _WordRow(
            key: ValueKey(matches[i]),
            word: matches[i],
            first: i == 0,
            last: i == matches.length - 1,
            editing: _editing == matches[i],
            onEdit: (word) => setState(() => _editing = word),
          ),
        ),
      ],
    );
  }

  void _toggleSearch() {
    FocusScope.of(context).unfocus();
    setState(() {
      _searching = !_searching;
      _query = '';
      _editing = null;
    });
  }

  Widget _header(AppStrings s) {
    final p = context.palette;
    final t = Theme.of(context).textTheme;
    final count = widget.words.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Visibility(
          visible: !_searching,
          maintainState: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (count < SpeechPreferences.maxWords)
                const WordEditor()
              else
                Text(s.wordFull),
              const _ProviderNotice(),
              if (count > 0) const SizedBox(height: 14),
            ],
          ),
        ),
        if (count > 0 || _searching) ...[
          Row(
            children: [
              const SizedBox(width: 5),
              Expanded(
                child: MotionPane(
                  value: _searching,
                  child: _searching
                      ? HomeSearchBar(
                          hint: s.wordSearch,
                          query: _query,
                          autofocus: true,
                          onChanged: (q) => setState(() => _query = q),
                        )
                      : Text.rich(
                          TextSpan(
                            text: s.wordsSaved,
                            children: [
                              WidgetSpan(
                                alignment: PlaceholderAlignment.baseline,
                                baseline: TextBaseline.alphabetic,
                                child: Padding(
                                  padding: const EdgeInsets.only(left: 9),
                                  child: Text(
                                    '$count / ${SpeechPreferences.maxWords}',
                                    style: t.labelMedium?.copyWith(
                                      color: p.muted,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          style: t.titleMedium,
                        ),
                ),
              ),
              IconButton(
                tooltip: _searching ? s.cancel : s.wordSearch,
                icon: MotionSwap(
                  value: _searching,
                  child: Icon(
                    _searching ? Icons.close_rounded : Icons.search_rounded,
                  ),
                ),
                onPressed: _toggleSearch,
              ),
            ],
          ),
          const SizedBox(height: 6),
        ],
      ],
    );
  }
}

class _ProviderNotice extends ConsumerWidget {
  const _ProviderNotice();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(stringsProvider);
    final settings = ref.watch(settingsControllerProvider);
    final provider = settings.asrProvider;
    final name = RemoteCatalog.provider(provider).name;
    final model = settings.asrModelId(provider);
    final notice = model.contains('diarize')
        ? s.wordUnsupported
        : model == 'whisper-1'
        ? s.wordLimited
        : s.wordNotice(name);
    return Padding(
      padding: const EdgeInsets.fromLTRB(6, 12, 4, 0),
      child: Row(
        children: [
          ProviderLogo(provider: provider, size: 16),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              notice,
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: context.palette.muted),
            ),
          ),
        ],
      ),
    );
  }
}

class _WordRow extends ConsumerWidget {
  const _WordRow({
    required super.key,
    required this.word,
    required this.first,
    required this.last,
    required this.editing,
    required this.onEdit,
  });
  final String word;
  final bool first;
  final bool last;
  final bool editing;
  final ValueChanged<String?> onEdit;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(stringsProvider);
    const corner = Radius.circular(22);
    return Material(
      color: context.palette.surface,
      clipBehavior: Clip.antiAlias,
      borderRadius: BorderRadius.vertical(
        top: first ? corner : Radius.zero,
        bottom: last ? corner : Radius.zero,
      ),
      child: Column(
        children: [
          if (!first) const Divider(height: 1, indent: 18, endIndent: 18),
          MotionSize(
            child: MotionPane(
              value: editing,
              child: editing
                  ? WordEditor(previous: word, onDone: () => onEdit(null))
                  : ListTile(
                      contentPadding: const EdgeInsetsDirectional.only(
                        start: 18,
                        end: 6,
                      ),
                      title: Text(word),
                      onTap: () => onEdit(word),
                      trailing: IconButton(
                        tooltip: '${s.wordRemove} · $word',
                        onPressed: () => _remove(context, ref, s),
                        color: context.palette.muted,
                        icon: const Icon(
                          Icons.remove_circle_outline_rounded,
                          size: 21,
                        ),
                      ),
                    ),
            ),
          ),
        ],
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
