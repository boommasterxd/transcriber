import 'package:material_ui/material_ui.dart';
import 'package:flutter/semantics.dart' show CustomSemanticsAction;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/fade_edges.dart';
import '../../../../core/l10n/app_strings.dart';
import '../../../../core/platform.dart';
import '../../../../core/theme/app_icons.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../data/catalog/remote_catalog.dart';
import '../../../../data/models/remote_provider.dart';
import '../../../../services/remote/remote_api_client.dart';
import '../../../../state/connections_controller.dart';
import '../../../../state/remote_models_provider.dart';
import '../../../../state/settings_controller.dart';
import '../../../widgets/state_message.dart';
import '../../../widgets/app_bottom_sheet.dart';
import '../../../widgets/buttons.dart';
import '../../../widgets/dialog_heading.dart';
import '../../../widgets/hover_group.dart';
import '../../../widgets/provider_logo.dart';
import '../../../widgets/segmented_control.dart';
import '../../../widgets/tab_slide.dart';
import 'model_task_header.dart';
import 'remote_model_options.dart';
import 'remote_stage.dart';

typedef RemoteModelChoice = ({
  RemoteProviderId provider,
  String modelId,
  int credentialRevision,
});

/// Returns a live, connected model choice when the user activates it.
Future<RemoteModelChoice?> showRemoteModelSheet(
  BuildContext context, {
  required RemoteStage stage,
  required RemoteModelSelection selection,
  required List<RemoteProviderId> allowedProviders,
  bool pill = false,
}) {
  final container = ProviderScope.containerOf(context, listen: false);
  final providers = _connectedProviders(
    allowedProviders,
    container.read(connectionsControllerProvider),
  );
  final provider = _activeProvider(selection.provider, providers);
  if (provider != null) refreshRemoteModelCatalog(container, provider);
  return showAppBottomSheet<RemoteModelChoice>(
    context,
    useSafeArea: true,
    builder: (_) => RemoteModelSheet(
      stage: stage,
      selection: selection,
      allowedProviders: allowedProviders,
      pill: pill,
    ),
  );
}

List<RemoteProviderId> _connectedProviders(
  List<RemoteProviderId> allowed,
  Map<RemoteProviderId, bool> connections,
) => allowed.where((provider) => connections[provider] ?? false).toList();

RemoteProviderId? _activeProvider(
  RemoteProviderId selection,
  List<RemoteProviderId> connected,
) => connected.contains(selection) ? selection : connected.firstOrNull;

class RemoteModelSheet extends ConsumerStatefulWidget {
  const RemoteModelSheet({
    super.key,
    required this.stage,
    required this.selection,
    required this.allowedProviders,
    this.pill = false,
  });

  final RemoteStage stage;
  final RemoteModelSelection selection;
  final List<RemoteProviderId> allowedProviders;
  final bool pill;

  @override
  ConsumerState<RemoteModelSheet> createState() => _RemoteModelSheetState();
}

class _RemoteModelSheetState extends ConsumerState<RemoteModelSheet> {
  static const _listInset = 16.0;
  static const _headerInset = AppTheme.gutter - _listInset;

  late RemoteProviderId _provider;
  bool _completed = false;
  final _scroll = ScrollController(keepScrollOffset: false);

  ProviderContainer get _container =>
      ProviderScope.containerOf(context, listen: false);
  bool get _transcription => widget.stage.forTranscription;
  RemoteModelsQuery get _query =>
      (provider: _provider, forTranscription: _transcription);

  @override
  void initState() {
    super.initState();
    _provider = widget.selection.provider;
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _resetScroll() {
    if (_scroll.hasClients && _scroll.offset != 0) _scroll.jumpTo(0);
  }

  void _selectProvider(RemoteProviderId provider) {
    if (_completed || provider == _provider || !_canLoad(provider)) return;
    _resetScroll();
    refreshRemoteModelCatalog(_container, provider);
    setState(() => _provider = provider);
  }

  void _selectModel(
    RemoteModelsQuery query,
    AsyncValue<List<RemoteModelInfo>> displayed,
    String modelId,
  ) {
    if (_completed || query != _query || !_canLoad(query.provider)) return;
    if (refreshRemoteModelCatalog(_container, query.provider)) return;
    final catalog = ref.read(remoteModelsProvider(query));
    if (catalog.isLoading ||
        catalog.hasError ||
        !identical(catalog.asData?.value, displayed.asData?.value)) {
      return;
    }
    final revision = ref
        .read(connectionsControllerProvider.notifier)
        .catalogRevision(query.provider);
    _completed = true;
    Navigator.of(context).pop((
      provider: query.provider,
      modelId: modelId,
      credentialRevision: revision,
    ));
  }

  bool _canLoad(RemoteProviderId provider) =>
      widget.allowedProviders.contains(provider) &&
      (ref.read(connectionsControllerProvider)[provider] ?? false);

  Future<void> _refreshModels() async {
    final query = _query;
    if (_completed ||
        !_canLoad(query.provider) ||
        !refreshRemoteModelCatalog(_container, query.provider, force: true)) {
      return;
    }
    try {
      await ref.read(remoteModelsProvider(query).future);
    } catch (_) {
      // Catalog errors are rendered through the existing sanitized error state.
    }
  }

  Widget _catalogBody(
    AppStrings strings,
    List<RemoteProviderId> providers,
    AsyncValue<List<RemoteModelInfo>>? catalog,
    RemoteModelsQuery query,
  ) {
    return CallbackShortcuts(
      bindings: {const SingleActivator(LogicalKeyboardKey.f5): _refreshModels},
      child: Semantics(
        customSemanticsActions: {
          if (catalog != null)
            CustomSemanticsAction(label: strings.refreshModels): _refreshModels,
        },
        child: FocusScope(
          autofocus: true,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _catalogHeader(strings, catalog),
              Flexible(
                fit: _compact(providers, catalog)
                    ? FlexFit.loose
                    : FlexFit.tight,
                child: FadeEdges(
                  child: HoverGroup(
                    child: _catalogScrollView(
                      strings,
                      providers,
                      catalog,
                      query,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _catalogHeader(
    AppStrings strings,
    AsyncValue<List<RemoteModelInfo>>? catalog,
  ) {
    final task = modelTask(widget.stage, strings);
    return Padding(
      padding: const EdgeInsets.fromLTRB(_headerInset, 0, _headerInset, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DialogHeading.icon(
            task.title,
            icon: task.icon,
            action: _refreshButton(strings, catalog),
          ),
          if (catalog?.hasError == true && catalog!.value?.isNotEmpty == true)
            InlineNotice(strings.modelLoadFailed),
        ],
      ),
    );
  }

  Widget? _refreshButton(
    AppStrings strings,
    AsyncValue<List<RemoteModelInfo>>? catalog,
  ) {
    if (catalog == null) return null;
    return IconCircleButton(
      icon: AppIcons.refreshCw,
      semanticLabel: strings.refreshModels,
      busyLabel: catalog.isLoading && catalog.value?.isNotEmpty == true
          ? strings.modelsLoading
          : null,
      onTap: _refreshModels,
    );
  }

  // Keep the selector anchored while switching between short and long lists.
  bool _compact(
    List<RemoteProviderId> providers,
    AsyncValue<List<RemoteModelInfo>>? catalog,
  ) => isDesktop && providers.length <= 1 && (catalog?.value?.length ?? 0) <= 5;

  Widget _catalogScrollView(
    AppStrings strings,
    List<RemoteProviderId> providers,
    AsyncValue<List<RemoteModelInfo>>? catalog,
    RemoteModelsQuery query,
  ) => CustomScrollView(
    controller: _scroll,
    shrinkWrap: _compact(providers, catalog),
    slivers: [
      if (providers.isNotEmpty)
        SliverPadding(
          padding: const EdgeInsets.only(bottom: 14),
          sliver: SliverToBoxAdapter(
            child: _ProviderChoices(
              providers: providers,
              selected: _provider,
              onSelect: _selectProvider,
            ),
          ),
        ),
      if (catalog == null)
        SliverToBoxAdapter(
          child: StateMessage(
            icon: AppIcons.keyRound,
            title: strings.connectFirst,
          ),
        )
      else
        SliverClipRect(
          sliver: TabSlide.sliver(
            index: providers.length > 1
                ? providers.indexOf(query.provider)
                : null,
            child: RemoteModelOptions(
              key: ValueKey(query),
              query: query,
              catalog: catalog,
              selection: (
                pill: widget.pill,
                id: _provider == widget.selection.provider
                    ? widget.selection.modelId
                    : null,
              ),
              onSelect: (modelId) => _selectModel(query, catalog, modelId),
              strings: strings,
            ),
          ),
        ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final strings = ref.watch(stringsProvider);
    final connections = ref.watch(connectionsControllerProvider);
    ref.listen(connectionsControllerProvider, (_, next) {
      final providers = _connectedProviders(widget.allowedProviders, next);
      final provider = _activeProvider(_provider, providers);
      if (provider != null && provider != _provider) {
        _resetScroll();
        refreshRemoteModelCatalog(_container, provider);
      }
    });
    final providers = _connectedProviders(widget.allowedProviders, connections);
    final provider = _activeProvider(_provider, providers);
    if (provider != null) _provider = provider;
    final query = _query;
    final catalog = provider == null
        ? null
        : ref.watch(remoteModelsProvider(query));
    return AppBottomSheetFrame(
      contentHeight: _compact(providers, catalog) ? null : 480,
      contentPadding: const EdgeInsets.fromLTRB(_listInset, 0, _listInset, 14),
      child: _catalogBody(strings, providers, catalog, query),
    );
  }
}

class _ProviderChoices extends StatelessWidget {
  const _ProviderChoices({
    required this.providers,
    required this.selected,
    required this.onSelect,
  });

  final List<RemoteProviderId> providers;
  final RemoteProviderId selected;
  final ValueChanged<RemoteProviderId> onSelect;

  @override
  Widget build(BuildContext context) {
    if (providers.length == 1) {
      return Padding(
        padding: const EdgeInsetsDirectional.only(start: 6),
        child: Row(
          children: [
            ProviderLogo(provider: selected, size: 20),
            const SizedBox(width: 8),
            Expanded(child: Text(RemoteCatalog.provider(selected).name)),
          ],
        ),
      );
    }
    return AnimatedSegmentedControl(
      selectedIndex: providers.indexOf(selected),
      onChanged: (index) => onSelect(providers[index]),
      options: [
        for (final provider in providers)
          SegmentOption(
            RemoteCatalog.provider(provider).name,
            key: ValueKey('provider-${provider.id}'),
            icon: ProviderLogo(provider: provider, size: 18),
          ),
      ],
    );
  }
}
