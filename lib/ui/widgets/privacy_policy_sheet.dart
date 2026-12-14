import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/fade_edges.dart';
import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import 'motion_transition.dart';
import 'app_bottom_sheet.dart';
import 'content_loading.dart';
import 'load_failure.dart';
import 'state_message.dart';
import 'privacy_policy_content.dart';
import 'surfaces.dart';

class PrivacyPolicySheet extends StatefulWidget {
  const PrivacyPolicySheet({super.key, required this.strings});

  final AppStrings strings;

  @override
  State<PrivacyPolicySheet> createState() => _PrivacyPolicySheetState();
}

class _PrivacyPolicySheetState extends State<PrivacyPolicySheet> {
  final _history = <PolicyChapter>[];
  late Future<List<PolicyChapter>> _document;
  bool _linkFailed = false;

  AppStrings get strings => widget.strings;
  String get _path =>
      strings.isDe ? 'docs/privacy-policy.md' : 'docs/privacy-policy-en.md';

  @override
  void initState() {
    super.initState();
    _document = _load();
  }

  Future<List<PolicyChapter>> _load({bool retry = false}) async {
    if (retry) rootBundle.evict(_path);
    return PolicyChapter.parse(await rootBundle.loadString(_path));
  }

  void _back() => setState(() {
    _linkFailed = false;
    _history.removeLast();
  });

  void _read(PolicyChapter chapter) => setState(() {
    _linkFailed = false;
    _history.add(chapter);
  });

  Future<void> _openLink(Uri uri) async {
    if (_linkFailed) setState(() => _linkFailed = false);
    if (!uri.hasScheme && uri.hasFragment) {
      final chapters = await _document;
      final match = chapters.where((item) => item.anchor == uri.fragment);
      if (!mounted) return;
      if (match.isNotEmpty) {
        _read(match.first);
        return;
      }
    } else if (uri.scheme == 'https' || uri.scheme == 'mailto') {
      try {
        if (await launchUrl(uri, mode: LaunchMode.externalApplication)) return;
      } on PlatformException {
        // Keep the text and the link available for another attempt.
      }
    }
    if (mounted) setState(() => _linkFailed = true);
  }

  @override
  Widget build(BuildContext context) => PopScope<void>(
    canPop: _history.isEmpty,
    onPopInvokedWithResult: (popped, _) {
      if (!popped && _history.isNotEmpty) _back();
    },
    child: AppBottomSheetFrame(
      expand: true,
      child: Material(
        type: MaterialType.transparency,
        child: Column(
          children: [
            _header(context),
            MotionReveal(
              child: !_linkFailed
                  ? null
                  : Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 20,
                        vertical: 8,
                      ),
                      child: InlineNotice(strings.openLinkFailed),
                    ),
            ),
            Expanded(
              child: FutureBuilder<List<PolicyChapter>>(
                future: _document,
                builder: _reader,
              ),
            ),
          ],
        ),
      ),
    ),
  );

  Widget _header(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(
      AppTheme.gutter,
      14,
      AppTheme.gutter,
      10,
    ),
    child: Semantics(
      header: true,
      child: PolicyTitle(
        strings: strings,
        style: Theme.of(context).textTheme.titleLarge!,
        inToolbar: true,
      ),
    ),
  );

  Widget _reader(
    BuildContext context,
    AsyncSnapshot<List<PolicyChapter>> snapshot,
  ) {
    final chapters = snapshot.data;
    if (chapters == null && !snapshot.hasError) {
      return FadingScrollView(
        padding: const EdgeInsets.all(AppTheme.gutter),
        child: ContentLoading(
          label: strings.loading,
          shape: LoadingShape.reader,
        ),
      );
    }
    final chapter = _history.lastOrNull;
    return MotionPane(
      value: (chapter, snapshot.hasError),
      child: FadeEdges(
        child: ListView(
          key: PageStorageKey(chapter?.title ?? strings.privacyPolicy),
          padding: const EdgeInsets.fromLTRB(
            AppTheme.gutter,
            0,
            AppTheme.gutter,
            20,
          ),
          children: [
            if (chapters != null && chapters.isNotEmpty) ...[
              PolicyContent(
                chapter: chapter ?? chapters.first,
                onLink: _openLink,
              ),
              if (chapter == null) _contents(chapters.skip(1)),
            ] else ...[
              LoadFailure(
                message: strings.openPrivacyPolicyFailed,
                strings: strings,
                icon: Icons.shield_outlined,
                retry: () => setState(() => _document = _load(retry: true)),
              ),
            ],
            if (chapter == null)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: PolicyLinkButton(
                  uri: Uri.https(
                    'github.com',
                    '/boommasterxd/transcriber/blob/main/$_path',
                  ),
                  title: strings.openOnGithub,
                  onLink: _openLink,
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _contents(Iterable<PolicyChapter> chapters) => SurfaceCard(
    clip: true,
    child: Material(
      type: MaterialType.transparency,
      child: Column(
        children: ListTile.divideTiles(
          context: context,
          tiles: chapters.map(
            (chapter) => ListTile(
              title: Text(chapter.title),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => _read(chapter),
            ),
          ),
        ).toList(),
      ),
    ),
  );
}
