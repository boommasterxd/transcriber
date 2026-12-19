import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/platform.dart';
import '../../../../core/theme/app_icons.dart';
import '../../../../core/theme/app_palette.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/hover_icon.dart';
import '../../../../data/catalog/remote_catalog.dart';
import '../../../../services/audio/live_recording.dart';
import '../../../../state/connections_controller.dart';
import '../../../../state/settings_controller.dart';
import '../../../../state/speech_preferences_controller.dart';
import '../../../widgets/glass.dart';
import '../../../widgets/hover_group.dart';
import '../../../widgets/motion.dart';
import '../../../widgets/motion_transition.dart';
import '../../../widgets/pressable_scale.dart';
import '../../../widgets/surfaces.dart';
import '../../../widgets/voice_ribbon.dart';
import 'hold_record_button.dart';

/// Primary actions stay in reach while the transcript list moves underneath.
class CaptureDock extends StatelessWidget {
  const CaptureDock({
    super.key,
    required this.strings,
    required this.onPickFile,
  });

  final AppStrings strings;
  final Future<void> Function() onPickFile;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final compact =
          constraints.maxWidth < (isDesktop ? 268 : 342) ||
          MediaQuery.textScalerOf(context).scale(16) > 18;
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _DeliveryLabel(strings),
          GlassSurface(
            floating: true,
            padding: EdgeInsets.all(AppTheme.dockPadding),
            child: HoverGroup(
              child: Row(
                children: [
                  _ImportButton(
                    strings: strings,
                    compact: compact,
                    onTap: onPickFile,
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: HoldRecordButton(strings: strings, dock: context),
                  ),
                ],
              ),
            ),
          ),
        ],
      );
    },
  );

  static double clearance(BuildContext context) {
    final scaler = MediaQuery.textScalerOf(context);
    if (!isDesktop) return 96 + scaler.scale(18) * 3;
    final label =
        scaler.scale(AppTheme.actionFontSize) * 1.5 +
        AppTheme.actionPadding.vertical;
    final button = label < AppTheme.actionHeight
        ? AppTheme.actionHeight
        : label;
    // Leave room for the floating dock, a gap and the list's edge fade.
    return AppTheme.dockInset +
        2 * AppTheme.dockPadding +
        button +
        20 +
        28 +
        scaler.scale(18);
  }
}

class _DeliveryLabel extends ConsumerWidget {
  const _DeliveryLabel(this.strings);

  final AppStrings strings;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsControllerProvider);
    final provider = settings.asrProvider;
    if (ref.watch(connectionsControllerProvider)[provider] != true) {
      return const SizedBox.shrink();
    }
    final speech = ref.watch(speechPreferencesProvider).asData?.value;
    final label = strings.recordingDelivery(
      RemoteCatalog.provider(provider).name,
      live: speech == null ? null : LiveRecording.supported(settings, speech),
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Text(
        label,
        textAlign: TextAlign.center,
        style: Theme.of(context).textTheme.bodySmall,
      ),
    );
  }
}

class _ImportButton extends StatefulWidget {
  const _ImportButton({
    required this.strings,
    required this.onTap,
    required this.compact,
  });

  final AppStrings strings;
  final Future<void> Function() onTap;
  final bool compact;

  @override
  State<_ImportButton> createState() => _ImportButtonState();
}

class _ImportButtonState extends State<_ImportButton> {
  bool _busy = false;

  Future<void> _pick() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await widget.onTap();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = widget.strings;
    final compact = widget.compact;
    final content = PressableScale(
      liveRegion: _busy,
      action: (
        label: _busy ? strings.loading : strings.importAudio,
        onActivate: _busy ? null : _pick,
        focusBorderRadius: BorderRadius.circular(28),
        selected: null,
        inMutuallyExclusiveGroup: false,
      ),
      child: Container(
        padding: EdgeInsets.symmetric(
          horizontal: compact ? 0 : AppTheme.actionInset,
        ),
        constraints: BoxConstraints(
          minHeight: AppTheme.actionHeight,
          minWidth: AppTheme.actionHeight,
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            SizedBox.square(
              dimension: isDesktop ? 18 : 23,
              child: MotionSwap(
                value: _busy,
                child: _busy
                    ? const Center(child: BusyDots(width: 23))
                    : MotionIcon(
                        AppIcons.upload,
                        size: isDesktop ? 18 : 23,
                        color: context.palette.ink,
                      ),
              ),
            ),
            if (!compact) ...[
              const SizedBox(width: 6),
              Text(
                strings.importAudio,
                style: Theme.of(context).textTheme.titleMedium
                    ?.copyWith(fontSize: AppTheme.actionFontSize),
              ),
            ],
          ],
        ),
      ),
    );
    return compact
        ? Tooltip(
            message: _busy ? strings.loading : strings.pickTitle,
            excludeFromSemantics: true,
            child: content,
          )
        : content;
  }
}

class HomeEmptyState extends StatelessWidget {
  const HomeEmptyState({super.key, required this.title});
  final String title;

  @override
  Widget build(BuildContext context) {
    final short = MediaQuery.heightOf(context) < 440;
    final type = Theme.of(context).textTheme;
    final message = Semantics(
      liveRegion: true,
      child: Text(
        title,
        textAlign: TextAlign.center,
        style: short ? type.titleMedium : type.titleLarge,
      ),
    );
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: short
              ? message
              : SurfaceCard(
                  highlighted: true,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const VoiceRibbon(height: 84),
                      const SizedBox(height: AppTheme.rowGap),
                      message,
                    ],
                  ),
                ),
        ),
      ),
    );
  }
}
