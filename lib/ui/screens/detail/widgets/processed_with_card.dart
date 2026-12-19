import 'package:material_ui/material_ui.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/theme/app_icons.dart';
import '../../../../core/theme/app_palette.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/hover_icon.dart';
import '../../../../data/catalog/model_name.dart';
import '../../../../data/catalog/remote_catalog.dart';
import '../../../../data/models/remote_provider.dart';
import '../../../../data/models/transcript_note.dart';
import '../../../widgets/hover_group.dart';
import '../../../widgets/model_label.dart';
import '../../../widgets/motion_transition.dart';
import '../../../widgets/provider_logo.dart';
import '../../../widgets/preference_layout.dart';
import '../../../widgets/surfaces.dart';

/// "Processed with" card: one row per stage (transcription + summary), each
/// showing provider, model, and historical processing origin.
class ProcessedWithCard extends StatefulWidget {
  const ProcessedWithCard({
    super.key,
    required this.note,
    required this.strings,
  });

  final TranscriptNote note;
  final AppStrings strings;

  @override
  State<ProcessedWithCard> createState() => _ProcessedWithCardState();
}

class _ProcessedWithCardState extends State<ProcessedWithCard> {
  final _controller = ExpansibleController();
  static final _turns = Tween<double>(
    begin: 0,
    end: .5,
  ).chain(CurveTween(curve: AppMotion.travel));
  // Both rows start to fade in once the opening clears their text.
  static final _contentFade = CurveTween(
    curve: const Interval(.58, 1, curve: AppMotion.fade),
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Expansible(
    controller: _controller,
    maintainState: false,
    animationStyle: AppTheme.expansionMotion(context),
    headerBuilder: _header,
    bodyBuilder: _body,
    // The surface follows the revealed height, outside the rectangular clip.
    expansibleBuilder: (_, header, body, animation) => Column(
      mainAxisSize: MainAxisSize.min,
      spacing:
          AppTheme.toolbarGap * AppMotion.travel.transform(animation.value),
      children: [
        header,
        SurfaceCard(
          padding: EdgeInsets.symmetric(horizontal: AppTheme.cardInset),
          clip: true,
          child: body,
        ),
      ],
    ),
  );

  Widget _header(BuildContext context, Animation<double> animation) {
    final muted = context.palette.muted;
    final labels = MaterialLocalizations.of(context);
    return Semantics(
      expanded: _controller.isExpanded,
      onTapHint: _controller.isExpanded
          ? labels.expansionTileExpandedTapHint
          : labels.expansionTileCollapsedTapHint,
      child: Material(
        type: MaterialType.transparency,
        child: HoverTarget(
          radius: BorderRadius.circular(AppTheme.radiusPill),
          child: ListTile(
            hoverColor: HoverGroup.ink(context),
            shape: const StadiumBorder(),
            minTileHeight: PreferenceLayout.rowHeight,
            minLeadingWidth: 0,
            horizontalTitleGap: 10,
            contentPadding: const EdgeInsets.symmetric(horizontal: 12),
            onTap: _controller.toggle,
            leading: MotionIcon(
              AppIcons.slidersHorizontal,
              size: 18,
              color: muted,
            ),
            title: Text(
              widget.strings.processedWith,
              style: Theme.of(context).textTheme.titleSmall,
            ),
            trailing: RotationTransition(
              turns: animation.drive(_turns),
              child: const PreferenceIcon(AppIcons.chevronDown),
            ),
          ),
        ),
      ),
    );
  }

  Widget _body(BuildContext context, Animation<double> animation) {
    final opacity = animation.drive(_contentFade);
    return MotionInteractionGate(
      opacity: opacity,
      child: FadeTransition(opacity: opacity, child: _details(context)),
    );
  }

  Widget _details(BuildContext context) {
    final note = widget.note;
    return Column(
      children: [
        _StageRow(
          label: widget.strings.shStep1,
          isLocal: note.asrIsLocal,
          name: note.asrName,
          providerLabel: note.asrSub,
        ),
        const Divider(height: 1),
        _StageRow(
          label: widget.strings.shStep2,
          isLocal: note.summaryIsLocal,
          name: note.llmName,
          providerLabel: note.llmSub,
        ),
      ],
    );
  }
}

class _StageRow extends StatelessWidget {
  const _StageRow({
    required this.label,
    required this.isLocal,
    required this.name,
    required this.providerLabel,
  });

  final String label;
  final bool isLocal;
  final String name;
  final String providerLabel;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.symmetric(vertical: PreferenceLayout.vertical),
      child: Row(
        children: [
          _StageIcon(isLocal: isLocal, providerLabel: providerLabel),
          const SizedBox(width: AppTheme.rowGap),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: Theme.of(context).textTheme.bodySmall),
                const SizedBox(height: 4),
                ModelLabel(
                  [
                    providerLabel,
                    isLocal ? name : modelName(name),
                  ].where((s) => s.isNotEmpty).join(' · '),
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _StageIcon extends StatelessWidget {
  const _StageIcon({required this.isLocal, required this.providerLabel});

  final bool isLocal;
  final String providerLabel;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final provider = isLocal ? null : _providerForLabel(providerLabel);
    if (provider != null) return ProviderLogo(provider: provider, size: 24);
    return MotionIcon(
      isLocal ? AppIcons.shield : AppIcons.cloud,
      size: 24,
      color: isLocal ? palette.mintInk : palette.accentDeep,
    );
  }

  static RemoteProviderId? _providerForLabel(String label) {
    final normalized = label.trim().toLowerCase();
    if (normalized == 'gemini') return RemoteProviderId.google;
    for (final provider in RemoteCatalog.providers) {
      if (normalized == provider.id.id ||
          normalized == provider.name.toLowerCase()) {
        return provider.id;
      }
    }
    return null;
  }
}
