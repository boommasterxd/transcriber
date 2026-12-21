import 'package:material_ui/material_ui.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_palette.dart';
import '../../core/theme/app_theme.dart';
import 'privacy_policy_paragraph.dart';

/// The bundled policies use a title, headings, paragraphs and inline links.
class PolicyDocument {
  const PolicyDocument._(this.title, this.blocks);

  final String title;
  final List<String> blocks;

  static PolicyDocument parse(String text) {
    final blocks = text
        .replaceAll('\r\n', '\n')
        .trim()
        .split(RegExp(r'\n\s*\n'));
    if (blocks.length < 2 ||
        !blocks.first.startsWith('# ') ||
        !blocks[1].startsWith('## ')) {
      throw const FormatException('Missing policy title or text');
    }
    return PolicyDocument._(blocks.first.substring(2), blocks.sublist(1));
  }
}

/// Keep the German compound intact at large text sizes, including its full
/// accessible name in narrow layouts.
class PolicyTitle extends StatelessWidget {
  const PolicyTitle({
    super.key,
    required this.strings,
    required this.style,
    this.documentTitle,
  });

  final AppStrings strings;
  final TextStyle style;
  final String? documentTitle;

  static const _compoundWidth = 10.3;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, bounds) {
      final scaler = MediaQuery.textScalerOf(context);
      bool fits(TextStyle type) =>
          bounds.maxWidth >= scaler.scale(type.fontSize!) * _compoundWidth;
      final title = documentTitle;
      if (title != null && MediaQuery.heightOf(context) >= 400) {
        final type = fits(style)
            ? style
            : Theme.of(context).textTheme.titleLarge!;
        if (fits(type)) {
          return Text(
            title,
            style: type,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          );
        }
      }
      final compact = strings.isDe && !fits(style);
      final short = title == null
          ? strings.privacyPolicyNarrow
          : strings.setPriv;
      return Align(
        alignment: AlignmentDirectional.centerStart,
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            compact ? short : strings.privacyPolicy,
            style: style,
            semanticsLabel: title ?? strings.privacyPolicy,
          ),
        ),
      );
    },
  );
}

/// Keep the bundled text in one reading order, including for selection and
/// keyboard navigation. A reference moves focus to the existing heading.
class PolicyContent extends StatefulWidget {
  const PolicyContent({
    super.key,
    required this.document,
    required this.onLink,
  });

  final PolicyDocument document;
  final ValueChanged<Uri> onLink;

  @override
  State<PolicyContent> createState() => _PolicyContentState();
}

class _PolicyContentState extends State<PolicyContent> {
  final _selection = FocusNode(skipTraversal: true);
  final _targets = <String, FocusNode>{};
  static final _heading = RegExp(r'^(#{2,4}) (.+)$');

  @override
  void dispose() {
    _selection.dispose();
    for (final node in _targets.values) {
      node.dispose();
    }
    super.dispose();
  }

  void _follow(Uri uri) {
    final target = uri.hasScheme ? null : _targets[uri.fragment];
    final location = target?.context;
    if (target == null || location == null) {
      widget.onLink(uri);
      return;
    }
    target.requestFocus();
    Scrollable.ensureVisible(
      location,
      alignment: .06,
      duration: AppTheme.motion(context, AppMotion.pageExit),
      curve: AppMotion.travel,
    );
  }

  @override
  Widget build(BuildContext context) => SelectionArea(
    focusNode: _selection,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (index, block) in widget.document.blocks.indexed)
          _block(context, block, index),
      ],
    ),
  );

  Widget _block(BuildContext context, String block, int index) {
    final heading = _heading.firstMatch(block);
    if (heading == null) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: PolicyParagraph(text: block, onLink: _follow),
      );
    }
    final level = heading[1]!.length;
    final title = heading[2]!;
    final type = Theme.of(context).textTheme;
    final style = switch (level) {
      2 => type.titleLarge,
      3 => type.titleMedium!.copyWith(color: context.palette.accentDeep),
      _ => type.bodyLarge!.copyWith(
        fontWeight: FontWeight.w700,
        color: context.palette.ink,
      ),
    };
    Widget label = Semantics(
      container: true,
      header: true,
      headingLevel: level,
      child: Text(title, style: style),
    );
    final anchor = Uri(fragment: title.toLowerCase().replaceAll(' ', '-'))
        .fragment;
    label = Focus(
      focusNode: _targets.putIfAbsent(
        anchor,
        () => FocusNode(skipTraversal: true),
      ),
      child: label,
    );
    return Padding(
      padding: EdgeInsets.only(
        top: index == 0
            ? 0
            : switch (level) {
                2 => 16,
                3 => 10,
                _ => 4,
              },
        bottom: level == 4 ? 5 : 10,
      ),
      child: label,
    );
  }
}
