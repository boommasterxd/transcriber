import 'package:material_ui/material_ui.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/theme/app_palette.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../widgets/glass.dart';
import '../../../widgets/motion.dart';
import '../../../widgets/motion_transition.dart';
import '../../../widgets/pressable_scale.dart';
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
          constraints.maxWidth < 342 ||
          MediaQuery.textScalerOf(context).scale(16) > 18;
      return GlassSurface(
        floating: true,
        padding: const EdgeInsets.all(6),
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
      );
    },
  );

  static double clearance(BuildContext context) =>
      88 + MediaQuery.textScalerOf(context).scale(18) * 2;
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
    final content = Padding(
      padding: EdgeInsets.symmetric(horizontal: compact ? 4 : 12),
      child: PressableScale(
        liveRegion: _busy,
        action: (
          label: _busy ? strings.loading : strings.importAudio,
          onActivate: _busy ? null : _pick,
          focusBorderRadius: BorderRadius.circular(28),
          selected: null,
          inMutuallyExclusiveGroup: false,
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            minHeight: AppTheme.actionHeight,
            minWidth: AppTheme.actionHeight,
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              SizedBox.square(
                dimension: 23,
                child: MotionSwap(
                  value: _busy,
                  child: _busy
                      ? const Center(child: BusyDots(width: 23))
                      : Icon(
                          Icons.file_upload_outlined,
                          size: 23,
                          color: context.palette.ink,
                        ),
                ),
              ),
              if (!compact) ...[
                const SizedBox(width: 6),
                Text(
                  strings.importAudio,
                  style: Theme.of(context).textTheme.titleMedium
                      ?.copyWith(fontSize: 16),
                ),
              ],
            ],
          ),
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
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (!short) ...[
                const VoiceRibbon(height: 106),
                const SizedBox(height: 12),
              ],
              Semantics(
                liveRegion: true,
                child: Text(
                  title,
                  textAlign: TextAlign.center,
                  style: short ? type.titleMedium : type.titleLarge,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
