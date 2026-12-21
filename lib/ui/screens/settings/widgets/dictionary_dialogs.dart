import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/fade_edges.dart';
import '../../../../core/l10n/app_strings.dart';
import '../../../../core/theme/app_icons.dart';
import '../../../../core/theme/app_palette.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/hover_icon.dart';
import '../../../../data/catalog/remote_catalog.dart';
import '../../../../services/share/dictionary_file.dart';
import '../../../../services/share/text_document.dart';
import '../../../../state/settings_controller.dart';
import '../../../widgets/app_bottom_sheet.dart';
import '../../../widgets/app_dialog.dart';
import '../../../widgets/dialog_heading.dart';
import '../../../widgets/motion_transition.dart';
import '../../../widgets/preference_layout.dart';
import '../../../widgets/provider_logo.dart';
import 'dictionary_motion.dart';
import 'dictionary_rows.dart';
import 'dictionary_term.dart';

Future<void> showDictionaryHelp(BuildContext context, AppStrings s) =>
    showAppBottomSheet<void>(
      context,
      useSafeArea: true,
      maxWidth: 460,
      builder: (context) => _DictionarySheet(
        title: s.dictionaryHelp,
        icon: AppIcons.circleQuestionMark,
        children: [
          const _ProviderNotice(),
          const SizedBox(height: 8),
          Text(s.wordImport, style: Theme.of(context).textTheme.titleMedium),
          Text(s.wordFileHint),
          Text(
            s.wordFileExample,
            style: Theme.of(context).textTheme.bodyMedium
                ?.copyWith(color: context.palette.accentDeep),
          ),
          Text(s.wordFileLimits),
        ],
      ),
    );

Future<TextDocument?> chooseDictionaryFormat(
  BuildContext context,
  AppStrings s,
  List<String> words,
) {
  final csv = DictionaryFile.supportsCsv(words);
  return showAppBottomSheet<TextDocument>(
    context,
    useSafeArea: true,
    maxWidth: 440,
    builder: (context) => _DictionarySheet(
      title: s.dictionaryExport,
      icon: AppIcons.download,
      children: [
        _exportFormats(s, csv),
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text(
            s.wordPlainCopy(words.length),
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: context.palette.muted),
          ),
        ),
      ],
    ),
  );
}

Widget _exportFormats(AppStrings s, bool csv) {
  return PreferenceLayout(
    child: ListTileTheme.merge(
      visualDensity: VisualDensity.standard,
      contentPadding: const EdgeInsetsDirectional.only(end: 12),
      minVerticalPadding: 12,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _ExportOption(
            icon: AppIcons.fileText,
            format: 'TXT',
            description: s.wordLines,
            document: TextDocument.dictionary,
          ),
          const Divider(
            indent: AppTheme.dialogMarkExtent + 12,
            endIndent: 12,
            height: 1,
          ),
          _ExportOption(
            icon: AppIcons.fileSpreadsheet,
            format: 'CSV',
            description: csv ? s.wordCommas : s.wordCsvUnavailable,
            document: csv ? TextDocument.dictionaryCsv : null,
          ),
        ],
      ),
    ),
  );
}

class _ExportOption extends StatelessWidget {
  const _ExportOption({
    required this.icon,
    required this.format,
    required this.description,
    required this.document,
  });

  final IconData icon;
  final String format;
  final String description;
  final TextDocument? document;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final type = Theme.of(context).textTheme;
    final enabled = document != null;
    return MergeSemantics(
      child: PreferenceTile(
        onTap: enabled ? () => Navigator.pop(context, document) : null,
        leading: SizedBox.square(
          dimension: AppTheme.dialogMarkExtent,
          child: MotionIcon(
            icon,
            size: 24,
            color: enabled ? p.accentDeep : p.muted,
          ),
        ),
        title: Text(
          format,
          style: type.titleMedium?.copyWith(color: enabled ? p.ink : p.muted),
        ),
        subtitle: Text(description, style: type.bodySmall),
        trailing: enabled
            ? MotionIcon(AppIcons.chevronRight, size: 18, color: p.muted)
            : null,
      ),
    );
  }
}

Future<List<String>?> confirmDictionaryImport(
  BuildContext context,
  AppStrings s,
  List<String> words,
  int duplicates,
) {
  final selected = words.toList();
  return showDialog<List<String>>(
    context: context,
    animationStyle: AppTheme.overlayMotion(context),
    builder: (_) => StatefulBuilder(
      builder: (context, update) {
        void close([List<String>? result]) {
          if (ModalRoute.isCurrentOf(context) == true) {
            Navigator.pop(context, result);
          }
        }

        return DialogFrame(
          maxWidth: 420,
          children: [
            MotionSize(
              child: DialogHeading(
                Semantics(
                  liveRegion: true,
                  child: Text(s.wordAddCount(selected.length)),
                ),
                symbol: const MotionIcon(AppIcons.upload),
              ),
            ),
            const SizedBox(height: 14),
            if (duplicates > 0) ...[
              Text(
                s.wordDuplicates(duplicates),
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 10),
            ],
            _ImportTerms(
              words: selected,
              s: s,
              remove: (word) => update(() => selected.remove(word)),
            ),
            const SizedBox(height: 22),
            DecisionActions(
              actions: [
                (label: s.cancel, onPressed: () => close()),
                (
                  label: s.wordImport,
                  onPressed: selected.isEmpty
                      ? null
                      : () => close(List.unmodifiable(selected)),
                ),
              ],
            ),
          ],
        );
      },
    ),
  );
}

class _ImportTerms extends StatelessWidget {
  const _ImportTerms({
    required this.words,
    required this.s,
    required this.remove,
  });
  final List<String> words;
  final AppStrings s;
  final ValueChanged<String> remove;

  @override
  Widget build(BuildContext context) => MotionSize(
    child: ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * .32,
      ),
      child: DictionaryMotion(
        words: List.unmodifiable(words),
        animateInitial: true,
        term: (word) => DictionaryTerm(
          key: ValueKey(word),
          word: word,
          s: s,
          onRemove: () => remove(word),
        ),
        layout: (terms, term) => FadeEdges(
          child: CustomScrollView(
            primary: false,
            shrinkWrap: true,
            slivers: [
              SliverPadding(
                padding: const EdgeInsetsDirectional.only(end: 10),
                sliver: DictionaryRows(words: terms, term: term),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _DictionarySheet extends StatelessWidget {
  const _DictionarySheet({
    required this.title,
    required this.icon,
    required this.children,
  });
  final String title;
  final IconData icon;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return AppBottomSheetFrame.scrolling(
      heading: DialogHeading.icon(title, icon: icon),
      gap: 10,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 10,
        children: children,
      ),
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
    final model = settings.asrModelId(provider);
    final notice = model.contains('diarize')
        ? s.wordUnsupported
        : model == 'whisper-1'
        ? s.wordLimited
        : s.wordNotice(RemoteCatalog.provider(provider).name);
    return Row(
      children: [
        ProviderLogo(provider: provider, size: 22),
        const SizedBox(width: 10),
        Expanded(child: Text(notice)),
      ],
    );
  }
}
