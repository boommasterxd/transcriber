import 'package:material_ui/material_ui.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/theme/app_palette.dart';
import '../../../../data/catalog/model_name.dart';
import '../../../../data/catalog/remote_catalog.dart';
import '../../../../data/models/remote_provider.dart';
import '../../../../data/models/transcript_note.dart';
import '../../../widgets/model_label.dart';
import '../../../widgets/provider_logo.dart';
import '../../../widgets/surfaces.dart';

/// "Processed with" card: one row per stage (transcription + summary), each
/// showing provider, model, and historical processing origin.
class ProcessedWithCard extends StatelessWidget {
  const ProcessedWithCard({
    super.key,
    required this.note,
    required this.strings,
  });

  final TranscriptNote note;
  final AppStrings strings;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return SurfaceCard(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      radius: 20,
      child: Column(
        children: [
          _StageRow(
            label: strings.shStep1,
            isLocal: note.asrIsLocal,
            name: note.asrName,
            providerLabel: note.asrSub,
          ),
          Divider(height: 1, color: palette.line),
          _StageRow(
            label: strings.shStep2,
            isLocal: note.summaryIsLocal,
            name: note.llmName,
            providerLabel: note.llmSub,
          ),
        ],
      ),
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
      padding: const EdgeInsets.symmetric(vertical: 13),
      child: Row(
        children: [
          _StageBadge(isLocal: isLocal, providerLabel: providerLabel),
          const SizedBox(width: 13),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: Theme.of(context).textTheme.bodySmall),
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

class _StageBadge extends StatelessWidget {
  const _StageBadge({required this.isLocal, required this.providerLabel});

  final bool isLocal;
  final String providerLabel;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final provider = isLocal ? null : _providerForLabel(providerLabel);
    return Container(
      width: 36,
      height: 36,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: isLocal ? palette.mintSoft : palette.accentSoft,
        borderRadius: BorderRadius.circular(10),
      ),
      child: provider != null
          ? ProviderLogo(provider: provider, size: 22)
          : Icon(
              isLocal ? Icons.shield_outlined : Icons.cloud_outlined,
              size: 18,
              color: isLocal ? palette.mint : palette.accent,
            ),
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
