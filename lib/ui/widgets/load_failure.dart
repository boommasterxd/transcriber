import 'package:material_ui/material_ui.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_palette.dart';

/// Recovery for local reads. Retrying never resends audio to a provider.
class LoadFailure extends StatelessWidget {
  const LoadFailure({
    super.key,
    required this.message,
    required this.strings,
    required this.retry,
    this.compact = false,
  });

  final String message;
  final AppStrings strings;
  final VoidCallback retry;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final type = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 22),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 284),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (!compact) ...[
                DecoratedBox(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [p.accentSoft, p.surface],
                    ),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(18),
                    child: Icon(
                      Icons.folder_off_outlined,
                      size: 33,
                      color: p.accentDeep,
                    ),
                  ),
                ),
                const SizedBox(height: 17),
              ],
              Semantics(
                liveRegion: true,
                child: Text(
                  message,
                  textAlign: TextAlign.center,
                  style: compact ? type.bodyMedium : type.titleLarge,
                ),
              ),
              const SizedBox(height: 16),
              FilledButton.tonalIcon(
                style: FilledButton.styleFrom(
                  backgroundColor: p.accentSoft,
                  foregroundColor: p.accentDeep,
                  minimumSize: const Size(0, 48),
                ),
                onPressed: retry,
                icon: const Icon(Icons.refresh_rounded, size: 20),
                label: Text(strings.retry, textAlign: TextAlign.center),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
