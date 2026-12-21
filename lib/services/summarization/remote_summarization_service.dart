import '../remote/remote_api_client.dart';
import 'summarization_service.dart';
import 'summary_prompt.dart';
import 'summary_result.dart';

/// [SummarizationService] backed by a cloud provider chat endpoint.
class RemoteSummarizationService implements SummarizationService {
  RemoteSummarizationService({
    required this.client,
    this.speed = ProcessingSpeed.standard,
    required this.apiModelId,
    this.fallbackTitle,
  });

  final SummaryProviderClient client;
  final ProcessingSpeed speed;
  final String apiModelId;

  /// Only new notes need a generated title. Existing titles stay local.
  final String? fallbackTitle;

  @override
  Future<SummaryResult> summarize(
    String transcript, {
    required bool german,
    RemoteCancellation? cancellation,
  }) async {
    final raw = await client.summarize(
      systemPrompt: SummaryPrompt.system(
        german,
        includeTitle: fallbackTitle != null,
      ),
      userPrompt: transcript,
      modelId: apiModelId,
      speed: speed,
      cancellation: cancellation,
    );
    cancellation?.throwIfCancelled();
    final result = await SummaryPrompt.parse(
      raw,
      fallbackTitle: fallbackTitle ?? '',
    );
    cancellation?.throwIfCancelled();
    return result;
  }
}
