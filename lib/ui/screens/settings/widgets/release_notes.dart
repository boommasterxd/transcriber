import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../core/fade_edges.dart';
import '../../../../core/platform.dart';
import '../../../../core/theme/app_icons.dart';
import '../../../../core/theme/app_palette.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/hover_icon.dart';
import '../../../../core/toast.dart';
import '../../../../data/models/app_release.dart';
import '../../../../state/settings_controller.dart';
import '../../../widgets/state_message.dart';
import '../../../widgets/app_bottom_sheet.dart';
import '../../../widgets/dialog_heading.dart';
import '../../../widgets/surfaces.dart';

Future<void> openReleasePage(Uri page, String failure) async {
  try {
    if (await launchUrl(page, mode: LaunchMode.externalApplication)) return;
  } on Object {
    // The device may not have a browser.
  }
  showAppToast(failure, isError: true);
}

Future<void> showReleaseNotes(BuildContext context, AppRelease release) =>
    showAppBottomSheet<void>(
      context,
      useSafeArea: true,
      builder: (context) => _ReleaseNotes(release),
    );

class _ReleaseNotes extends ConsumerWidget {
  const _ReleaseNotes(this.release);
  final AppRelease release;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(stringsProvider);
    final type = Theme.of(context).textTheme;
    final date = MaterialLocalizations.of(context)
        .formatShortDate(release.published.toLocal());
    final entries = _entries(release.notes).take(100).toList();
    final title = DialogHeading.icon(s.updateNotes, icon: AppIcons.sparkles);
    return AppBottomSheetFrame(
      header: isDesktop ? title : null,
      child: FadeEdges(
        child: ListView(
          shrinkWrap: true,
          padding: AppTheme.sheetContentPadding(top: 16, bottom: 20),
          children: [
            if (!isDesktop) ...[title, const SizedBox(height: 12)],
            Text(
              '${s.updateProgress(release.version)} · $date',
              style: type.bodyMedium?.copyWith(color: context.palette.muted),
            ),
            const SizedBox(height: 18),
            if (entries.isEmpty)
              StateMessage(icon: AppIcons.fileText, title: s.updateNotesEmpty)
            else
              ...entries,
            const SizedBox(height: 14),
            const Divider(height: 1),
            const SizedBox(height: 8),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton.icon(
                onPressed: () =>
                    openReleasePage(release.page, s.updateLinkFailed),
                icon: const MotionIcon(AppIcons.externalLink, size: 18),
                label: Text(s.updateGithub),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Keep GitHub's sections and titles without generated PR attribution.
/// Only the repository's fixed release URL can open.
Iterable<Widget> _entries(String notes) sync* {
  final heading = RegExp(r'^#{1,6}\s+');
  final list = RegExp(r'^(?:[-*+]|\d+[.)])\s+');
  final repository = RegExp.escape(AppRelease.repository);
  final attribution = RegExp(
    r'\s+by @[\w-]+(?:\[bot\])? in (?:'
    '$repository/pull/'
    r'|#)\d+$',
  );
  final markdownLink = RegExp(r'\[([^\]\n]{1,256})\]\(https?://[^)\s]+\)');
  final visibleNotes = notes.replaceAll(
    RegExp(r'<!--.*?-->', dotAll: true),
    '',
  );
  for (final line in const LineSplitter().convert(visibleNotes)) {
    final raw = line.trim();
    final title = heading.hasMatch(raw);
    final bullet = list.hasMatch(raw);
    final text = raw
        .replaceFirst(heading, '')
        .replaceFirst(list, '')
        .replaceAllMapped(markdownLink, (m) => m[1]!)
        .replaceAll('**', '')
        .replaceAll('\x60', '')
        .replaceFirst(attribution, '')
        .trim();
    if (text.isEmpty || text.startsWith('Full Changelog:')) continue;
    // The localized sheet title already introduces the release.
    if (title && {"What's Changed", 'What’s Changed'}.contains(text)) continue;
    yield title
        ? SectionLabel(
            text,
            padding: const EdgeInsets.only(top: 8, bottom: 10),
            headingLevel: 2,
          )
        : _Entry(text, bullet);
  }
}

class _Entry extends StatelessWidget {
  const _Entry(this.text, this.bullet);
  final String text;
  final bool bullet;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.bodyLarge;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Semantics(
        container: true,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (bullet) ...[
              ExcludeSemantics(
                child: Text(
                  '•',
                  style: style?.copyWith(color: context.palette.action),
                ),
              ),
              const SizedBox(width: 10),
            ],
            Expanded(child: Text(text, style: style)),
          ],
        ),
      ),
    );
  }
}
