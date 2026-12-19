import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/platform.dart';
import '../../../../core/theme/app_icons.dart';
import '../../../../core/theme/app_palette.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/toast.dart';
import '../../../../data/catalog/remote_catalog.dart';
import '../../../../data/models/remote_provider.dart';
import '../../../../state/connections_controller.dart';
import '../../../../state/settings_controller.dart';
import '../../../widgets/motion_transition.dart';
import '../../../widgets/provider_logo.dart';
import '../../../widgets/preference_layout.dart';
import 'provider_credential_form.dart';
import 'provider_key_help_dialog.dart';

/// API-key connection controls for a single cloud provider.
class ProviderConnectCard extends ConsumerStatefulWidget {
  const ProviderConnectCard({
    super.key,
    required this.provider,
    this.expanded,
    this.onExpansionChanged,
  });

  final RemoteProviderId provider;
  final bool? expanded;
  final ValueChanged<bool>? onExpansionChanged;

  @override
  ConsumerState<ProviderConnectCard> createState() =>
      _ProviderConnectCardState();
}

class _ProviderConnectCardState extends ConsumerState<ProviderConnectCard> {
  TextEditingController? _keyController;
  String? _loadedKey;
  CredentialTask? _pending;
  Timer? _testFeedback;
  bool _failed = false;
  bool _expanded = false;
  int _keyLoadGeneration = 0;

  bool get _isExpanded => widget.expanded ?? _expanded;

  @override
  void initState() {
    super.initState();
    if (_isExpanded) _openEditor();
  }

  @override
  void didUpdateWidget(covariant ProviderConnectCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.provider != widget.provider) {
      _closeEditor(discardDraft: true);
      _pending = null;
      _failed = false;
      if (_isExpanded) _openEditor();
    } else if ((oldWidget.expanded ?? _expanded) != _isExpanded) {
      _syncEditor();
    }
  }

  @override
  void dispose() {
    _keyLoadGeneration++;
    _testFeedback?.cancel();
    _keyController?.dispose();
    super.dispose();
  }

  void _syncEditor() {
    if (_isExpanded) {
      _openEditor();
    } else {
      _closeEditor();
    }
  }

  void _openEditor() {
    final controller = _keyController ??= TextEditingController();
    if (controller.text.isEmpty &&
        ref.read(connectionsControllerProvider)[widget.provider] == true) {
      unawaited(_loadStoredKey(controller));
    }
  }

  void _closeEditor({bool discardDraft = false}) {
    _clearTestFeedback();
    _keyLoadGeneration++;
    final controller = _keyController;
    if (controller != null &&
        (discardDraft ||
            controller.text.isEmpty ||
            controller.text == _loadedKey)) {
      _keyController = null;
      // The collapsing field can still use its controller until it unmounts.
      WidgetsBinding.instance.addPostFrameCallback((_) => controller.dispose());
    }
    _loadedKey = null;
  }

  Future<void> _loadStoredKey(TextEditingController controller) async {
    final provider = widget.provider;
    final generation = ++_keyLoadGeneration;
    try {
      final key = await ref
          .read(connectionsControllerProvider.notifier)
          .apiKey(provider);
      if (!mounted || generation != _keyLoadGeneration) return;
      if (controller.text.isNotEmpty) return;
      _loadedKey = key;
      controller.text = key;
    } catch (_) {
      if (!mounted || generation != _keyLoadGeneration) return;
      setState(() => _failed = true);
    }
  }

  Future<void> _connect() async {
    final controller = _keyController;
    if (controller == null) return;
    final candidate = controller.text;
    await _run(CredentialTask.connect, () async {
      await ref
          .read(connectionsControllerProvider.notifier)
          .connect(widget.provider, candidate);
      if (!mounted || !identical(_keyController, controller)) return;
      if (controller.text != candidate) return;
      _loadedKey = candidate;
      if (!_isExpanded) {
        _closeEditor();
      } else if (widget.onExpansionChanged != null) {
        FocusScope.of(context).unfocus();
        widget.onExpansionChanged!(false);
      }
    });
  }

  void _clearTestFeedback() {
    _testFeedback?.cancel();
    _testFeedback = null;
  }

  Future<void> _test() => _run(CredentialTask.test, () async {
    final provider = widget.provider;
    final connections = ref.read(connectionsControllerProvider.notifier);
    final revision = connections.catalogRevision(provider);
    final generation = _keyLoadGeneration;
    await connections.test(provider);
    if (!mounted || generation != _keyLoadGeneration || !_isExpanded) return;
    if (revision != connections.catalogRevision(provider)) return;
    _testFeedback = Timer(const Duration(milliseconds: 1600), () {
      setState(_clearTestFeedback);
    });
  });

  Future<void> _disconnect() => _run(CredentialTask.disconnect, () async {
    final provider = widget.provider;
    await ref.read(connectionsControllerProvider.notifier).disconnect(provider);
  });

  Future<void> _run(CredentialTask task, Future<void> Function() action) async {
    if (_pending != null) return;
    final provider = widget.provider;
    setState(() {
      _pending = task;
      _clearTestFeedback();
      _failed = false;
    });
    try {
      await action();
    } catch (_) {
      if (!mounted || provider != widget.provider) return;
      setState(() => _failed = true);
    } finally {
      if (mounted && provider == widget.provider) {
        setState(() => _pending = null);
      }
    }
  }

  Future<void> _openKeyPage() async {
    try {
      if (await launchUrl(
        Uri.parse(RemoteCatalog.keyUrlFor(widget.provider)),
        mode: LaunchMode.externalApplication,
      )) {
        return;
      }
    } on Exception {
      // Use the same recovery message if Android cannot launch a browser.
    }
    if (!mounted) return;
    showAppToast(
      ref.read(stringsProvider).keyPageError,
      isError: true,
      messenger: ScaffoldMessenger.of(context),
    );
  }

  Future<void> _showKeyHelp() async {
    final open = await showDialog<bool>(
      context: context,
      animationStyle: AppTheme.overlayMotion(context),
      builder: (_) => ProviderKeyHelpDialog(provider: widget.provider),
    );
    if (mounted && open == true) await _openKeyPage();
  }

  void _toggleExpanded() {
    final expanded = !_isExpanded;
    if (widget.expanded == null) {
      setState(() {
        _expanded = expanded;
        _syncEditor();
      });
    }
    widget.onExpansionChanged?.call(expanded);
  }

  @override
  Widget build(BuildContext context) {
    final connected =
        ref.watch(connectionsControllerProvider)[widget.provider] ?? false;
    final strings = ref.watch(stringsProvider);
    final expanded = _isExpanded;
    ref.listen<bool>(
      connectionsControllerProvider.select(
        (connections) => connections[widget.provider] ?? false,
      ),
      (previous, next) {
        if (!next) {
          _clearTestFeedback();
          _keyLoadGeneration++;
          _loadedKey = null;
          _keyController?.clear();
        } else if (previous != next && _isExpanded) {
          _openEditor();
        }
      },
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _connectionRow(connected, expanded, strings),
        // Keep a local scope when the editor disappears so an unrelated
        // previously focused input cannot reopen its keyboard.
        FocusScope(child: _credentialArea(connected, expanded)),
      ],
    );
  }

  Widget _credentialArea(bool connected, bool expanded) {
    final child = expanded
        ? Padding(
            padding: PreferenceLayout.padding.copyWith(top: 4),
            child: ProviderCredentialForm(
              provider: widget.provider,
              controller: _keyController!,
              status: CredentialFormStatus(
                pending: _pending,
                connected: connected,
                testPassed: _testFeedback != null,
                failed: _failed,
              ),
              actions: CredentialFormActions(
                connect: _connect,
                onEdited: _testFeedback == null
                    ? null
                    : () => setState(_clearTestFeedback),
                showHelp: _showKeyHelp,
                test: connected ? _test : null,
                disconnect: connected ? _disconnect : null,
              ),
            ),
          )
        : const SizedBox(width: double.infinity);
    return MotionSize(child: child);
  }

  Widget _connectionRow(bool connected, bool expanded, AppStrings strings) {
    final palette = context.palette;
    final checking = _pending == CredentialTask.connect;
    final status = checking
        ? strings.providerChecking
        : _failed
        ? strings.providerConnectionFailed
        : connected
        ? strings.connected
        : strings.addKey;
    return Semantics(
      expanded: expanded,
      liveRegion: checking || _failed,
      child: PreferenceTile(
        onTap: _toggleExpanded,
        leading: ProviderLogo(
          provider: widget.provider,
          size: isDesktop ? 26 : 32,
        ),
        title: Text(
          RemoteCatalog.provider(widget.provider).name,
          style: Theme.of(context).textTheme.titleMedium,
        ),
        subtitle: MotionSwap(
          value: status,
          alignment: AlignmentDirectional.centerStart,
          child: Text(
            status,
            style: TextStyle(
              fontSize: 13,
              color: _failed
                  ? palette.coralInk
                  : connected
                  ? palette.mintInk
                  : palette.muted,
            ),
          ),
        ),
        trailing: MotionSwap(
          value: (expanded, connected),
          child: PreferenceIcon(
            expanded
                ? AppIcons.chevronUp
                : connected
                ? AppIcons.check
                : AppIcons.plus,
            color: connected ? palette.mintInk : palette.action,
          ),
        ),
      ),
    );
  }
}
