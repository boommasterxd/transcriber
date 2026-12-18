import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/fade_edges.dart';
import '../../core/l10n/app_strings.dart';
import '../../core/platform.dart';
import '../../core/theme/app_icons.dart';
import '../../core/theme/app_palette.dart';
import '../../core/theme/app_theme.dart';
import 'app_bottom_sheet.dart';
import 'buttons.dart';
import 'content_loading.dart';
import 'load_failure.dart';
import 'motion_transition.dart';
import 'privacy_policy_content.dart';
import 'state_message.dart';

class PrivacyPolicySheet extends StatefulWidget {
  const PrivacyPolicySheet({super.key, required this.strings});

  final AppStrings strings;

  @override
  State<PrivacyPolicySheet> createState() => _PrivacyPolicySheetState();
}

class _PrivacyPolicySheetState extends State<PrivacyPolicySheet> {
  late Future<PolicyDocument> _document = _load();
  bool _linkFailed = false;

  AppStrings get strings => widget.strings;
  String get _path =>
      strings.isDe ? 'docs/privacy-policy.md' : 'docs/privacy-policy-en.md';

  Future<PolicyDocument> _load() async =>
      PolicyDocument.parse(await rootBundle.loadString(_path));

  void _retry() {
    rootBundle.evict(_path);
    setState(() {
      _linkFailed = false;
      _document = _load();
    });
  }

  Future<void> _openLink(Uri uri) async {
    if (_linkFailed) setState(() => _linkFailed = false);
    if (uri.scheme == 'https' || uri.scheme == 'mailto') {
      try {
        if (await launchUrl(uri, mode: LaunchMode.externalApplication)) return;
      } on PlatformException {
        // Keep the text and the link available for another attempt.
      } on MissingPluginException {
        // No platform handler is available.
      }
    }
    if (mounted) setState(() => _linkFailed = true);
  }

  KeyEventResult _moveToEdge(FocusNode _, KeyEvent event) {
    final key = event.logicalKey;
    if (event is! KeyDownEvent ||
        (key != LogicalKeyboardKey.home && key != LogicalKeyboardKey.end)) {
      return KeyEventResult.ignored;
    }
    final scroll = PrimaryScrollController.of(context);
    if (!scroll.hasClients) return KeyEventResult.ignored;
    final position = scroll.position;
    position.jumpTo(
      key == LogicalKeyboardKey.home
          ? position.minScrollExtent
          : position.maxScrollExtent,
    );
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) => AppBottomSheetFrame(
    expand: true,
    child: Material(
      type: MaterialType.transparency,
      // Scrolling can move paragraphs above the pinned close button. Keep
      // Tab order tied to the document, independent of screen coordinates.
      child: FocusTraversalGroup(
        policy: WidgetOrderTraversalPolicy(),
        child: Focus(
          autofocus: true,
          skipTraversal: true,
          includeSemantics: false,
          onKeyEvent: _moveToEdge,
          child: FutureBuilder<PolicyDocument>(
            future: _document,
            builder: _layout,
          ),
        ),
      ),
    ),
  );

  Widget _layout(
    BuildContext context,
    AsyncSnapshot<PolicyDocument> snapshot,
  ) => Column(
    children: [
      _header(context, snapshot.data?.title),
      MotionReveal(
        child: !_linkFailed
            ? null
            : Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppTheme.gutter,
                  vertical: 8,
                ),
                child: InlineNotice(strings.openLinkFailed),
              ),
      ),
      Expanded(child: _reader(snapshot)),
    ],
  );

  Widget _header(BuildContext context, String? title) => Padding(
    padding: const EdgeInsets.fromLTRB(AppTheme.gutter, 6, 14, 8),
    child: Row(
      spacing: 10,
      children: [
        Expanded(
          child: Semantics(
            container: true,
            header: true,
            headingLevel: 1,
            child: PolicyTitle(
              strings: strings,
              style: Theme.of(context).textTheme.headlineMedium!,
              documentTitle: title ?? strings.privacyPolicy,
            ),
          ),
        ),
        IconCircleButton(
          icon: AppIcons.x,
          semanticLabel: strings.dismiss,
          onTap: () => Navigator.pop(context),
        ),
      ],
    ),
  );

  Widget _reader(AsyncSnapshot<PolicyDocument> snapshot) {
    final document = snapshot.data;
    const inset = AppTheme.gutter;
    final viewport = FadingScrollView(
      color: isDesktop ? DialogTheme.of(context).backgroundColor : null,
      // Reaching Retry can require scrolling in a short window.
      key: ValueKey(document),
      primary: true,
      padding: const EdgeInsets.fromLTRB(inset, 12, inset, 24),
      child: snapshot.connectionState != ConnectionState.done
          ? ContentLoading(label: strings.loading, shape: LoadingShape.reader)
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (document != null)
                  PolicyContent(document: document, onLink: _openLink)
                else
                  LoadFailure(
                    message: strings.openPrivacyPolicyFailed,
                    strings: strings,
                    icon: AppIcons.shield,
                    retry: _retry,
                  ),
                _githubLink(),
              ],
            ),
    );
    // Desktop scroll behavior already supplies its own scrollbar.
    return isDesktop ? viewport : Scrollbar(interactive: true, child: viewport);
  }

  Widget _githubLink() {
    final uri = Uri.https(
      'github.com',
      '/boommasterxd/transcriber/blob/main/$_path',
    );
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: MergeSemantics(
        child: Semantics(
          link: true,
          linkUrl: uri,
          child: TextButton(
            isSemanticButton: false,
            style: TextButton.styleFrom(
              foregroundColor: context.palette.accentDeep,
            ),
            onPressed: () => _openLink(uri),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              spacing: 8,
              children: [
                const Icon(AppIcons.externalLink, size: 18),
                Flexible(child: Text(strings.openOnGithub)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
