import 'package:material_ui/material_ui.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_palette.dart';
import 'surfaces.dart';

/// The two bundled policies use chapters, subheadings, paragraphs and links.
/// Only links in these packaged documents are eligible to open externally.
class PolicyChapter {
  PolicyChapter(this.title, this.paragraphs);

  final String title;
  final List<String> paragraphs;

  String get anchor => title.toLowerCase().replaceAll(' ', '-');

  static List<PolicyChapter> parse(String text) {
    final chapters = <PolicyChapter>[];
    for (final section
        in text.replaceAll('\r\n', '\n').split('\n## ').skip(1)) {
      final blocks = section.trim().split(RegExp(r'\n\s*\n'));
      chapters.add(PolicyChapter(blocks.first, blocks.skip(1).toList()));
    }
    if (chapters.isEmpty) {
      throw const FormatException('Missing policy chapters');
    }
    return chapters;
  }
}

/// Keep the German compound intact at large text sizes, including its full
/// accessible name in narrow layouts.
class PolicyTitle extends StatelessWidget {
  const PolicyTitle({
    super.key,
    required this.strings,
    required this.style,
    this.inToolbar = false,
  });

  final AppStrings strings;
  final TextStyle style;
  final bool inToolbar;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, bounds) {
      final em = MediaQuery.textScalerOf(context).scale(style.fontSize!);
      final compact = strings.isDe && bounds.maxWidth < em * 10.3;
      final short = inToolbar ? strings.setPriv : strings.privacyPolicyNarrow;
      return Align(
        alignment: AlignmentDirectional.centerStart,
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            compact ? short : strings.privacyPolicy,
            style: style,
            semanticsLabel: strings.privacyPolicy,
          ),
        ),
      );
    },
  );
}

/// Keep paragraphs readable at large font sizes. Group the links immediately
/// below their subsection so each has a full keyboard and touch target.
class PolicyContent extends StatelessWidget {
  const PolicyContent({super.key, required this.chapter, required this.onLink});

  final PolicyChapter chapter;
  final ValueChanged<Uri> onLink;

  static final _link = RegExp(r'\[([^\]]+)\]\(([^)]+)\)');

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Padding(
        padding: const EdgeInsets.only(top: 8, bottom: 10),
        child: Semantics(
          container: true,
          header: true,
          headingLevel: 2,
          child: Text(
            chapter.title,
            style: Theme.of(context).textTheme.titleLarge,
          ),
        ),
      ),
      ..._paragraphs(context),
    ],
  );

  Iterable<Widget> _paragraphs(BuildContext context) sync* {
    final links = <Uri, String>{};
    for (final block in chapter.paragraphs) {
      final nested = block.startsWith('#### ');
      if (nested || block.startsWith('### ')) {
        yield* _references(links);
        links.clear();
        if (nested) {
          yield Padding(
            padding: const EdgeInsets.only(left: 12, top: 6, bottom: 8),
            child: Semantics(
              container: true,
              header: true,
              headingLevel: 4,
              child: Text(
                block.substring(5),
                style: Theme.of(context).textTheme.titleSmall,
              ),
            ),
          );
        } else {
          yield SectionLabel(
            headingLevel: 3,
            block.substring(4),
            padding: const EdgeInsets.symmetric(vertical: 12),
          );
        }
        continue;
      }
      final text = block.replaceAllMapped(_link, (match) {
        final uri = Uri.parse(match[2]!);
        final label = match[1]!;
        links[uri] = label;
        return label;
      });
      if (block.replaceAll(_link, '').replaceAll('·', '').trim().isEmpty) {
        yield* _references(links);
        links.clear();
        continue;
      }
      yield Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: Semantics(
          container: true,
          child: Text(
            text,
            style: Theme.of(context).textTheme.bodyLarge
                ?.copyWith(fontFamilyFallback: const ['Noto Sans Symbols']),
          ),
        ),
      );
    }
    yield* _references(links);
  }

  Iterable<Widget> _references(Map<Uri, String> links) sync* {
    for (final entry in links.entries) {
      yield PolicyLinkButton(
        uri: entry.key,
        title: entry.value,
        onLink: onLink,
      );
    }
  }
}

class PolicyLinkButton extends StatelessWidget {
  const PolicyLinkButton({
    super.key,
    required this.uri,
    required this.title,
    required this.onLink,
  });

  final Uri uri;
  final String title;
  final ValueChanged<Uri> onLink;

  @override
  Widget build(BuildContext context) {
    final icon = switch (uri.scheme) {
      'https' => Icons.open_in_new_rounded,
      'mailto' => Icons.mail_outline_rounded,
      _ => Icons.article_outlined,
    };
    return MergeSemantics(
      child: Semantics(
        link: true,
        linkUrl: uri.hasScheme ? uri : null,
        child: TextButton(
          isSemanticButton: false,
          style: TextButton.styleFrom(
            foregroundColor: context.palette.accentDeep,
            minimumSize: const Size(48, 48),
            alignment: AlignmentDirectional.centerStart,
          ),
          onPressed: () => onLink(uri),
          child: Row(
            spacing: 10,
            children: [
              Icon(icon, size: 18),
              Expanded(child: Text(title)),
            ],
          ),
        ),
      ),
    );
  }
}
