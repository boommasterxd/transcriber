import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_palette.dart';

/// One short status and, when there is a way forward, one action.
class StateMessage extends StatelessWidget {
  const StateMessage({
    super.key,
    required this.icon,
    required this.title,
    this.detail,
    this.action,
  });

  final IconData icon;
  final String title;
  final String? detail;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final type = Theme.of(context).textTheme;
    final short = MediaQuery.sizeOf(context).height < 440;
    if (short && detail == null) return _compact(context);
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 360),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (!short) ...[StateMark(icon), const SizedBox(height: 15)],
              Semantics(
                liveRegion: true,
                container: true,
                child: Column(
                  children: [
                    Text(
                      title,
                      textAlign: TextAlign.center,
                      style: type.titleMedium,
                    ),
                    if (detail case final text?) ...[
                      const SizedBox(height: 6),
                      Text(
                        text,
                        textAlign: TextAlign.center,
                        style: type.bodyMedium?.copyWith(
                          color: context.palette.muted,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (action != null) ...[const SizedBox(height: 16), action!],
            ],
          ),
        ),
      ),
    );
  }

  Widget _compact(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      child: Wrap(
        alignment: WrapAlignment.center,
        crossAxisAlignment: WrapCrossAlignment.center,
        runSpacing: 6,
        spacing: 18,
        children: [
          Semantics(
            liveRegion: true,
            child: Text(
              title,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
          ?action,
        ],
      ),
    ),
  );
}

/// A translucent tile resting on a tinted sheet of paper.
class StateMark extends StatelessWidget {
  const StateMark(this.icon, {super.key});

  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    const edge = BorderRadius.all(Radius.circular(19));
    return ExcludeSemantics(
      child: SizedBox.square(
        dimension: 70,
        child: Stack(
          alignment: Alignment.center,
          children: [
            Transform.translate(
              offset: const Offset(-4, -3),
              child: Transform.rotate(
                angle: -.21,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: p.accentSoft,
                    borderRadius: edge,
                  ),
                  child: const SizedBox.square(dimension: 57),
                ),
              ),
            ),
            Transform.translate(
              offset: const Offset(4, 4),
              child: Container(
                height: 57,
                width: 57,
                decoration: BoxDecoration(
                  borderRadius: edge,
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [p.bg.withValues(alpha: .92), p.accentSoft],
                  ),
                  border: Border.all(color: p.accent.withValues(alpha: .19)),
                  boxShadow: [
                    BoxShadow(
                      color: p.accent.withValues(alpha: .08),
                      blurRadius: 16,
                      offset: const Offset(0, 5),
                    ),
                  ],
                ),
                child: Icon(icon, size: 29, color: p.accentDeep),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class StateAction extends StatelessWidget {
  const StateAction({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon = Icons.refresh_rounded,
  });

  final String label;
  final VoidCallback onPressed;
  final IconData icon;

  @override
  Widget build(BuildContext context) => FilledButton.tonalIcon(
    style: FilledButton.styleFrom(
      foregroundColor: context.palette.accentDeep,
      backgroundColor: context.palette.accentSoft,
    ),
    onPressed: onPressed,
    icon: Icon(icon, size: 19),
    label: Text(label, textAlign: TextAlign.center),
  );
}

/// Keep a recoverable problem next to the control it concerns.
class InlineNotice extends StatelessWidget {
  const InlineNotice(this.message, {super.key, this.info = false, this.icon});

  final String message;
  final bool info;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Semantics(
      container: true,
      liveRegion: true,
      child: Row(
        children: [
          CircleAvatar(
            radius: 16,
            backgroundColor: info ? p.accentSoft : p.coralSoft,
            child: Icon(
              icon ??
                  (info
                      ? Icons.info_outline_rounded
                      : Icons.error_outline_rounded),
              color: info ? p.accentDeep : p.coralInk,
              size: 19,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: Theme.of(context).textTheme.bodyMedium
                  ?.copyWith(color: p.body, height: 1.4),
            ),
          ),
        ],
      ),
    );
  }
}
