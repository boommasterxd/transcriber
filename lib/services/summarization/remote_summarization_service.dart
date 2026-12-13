import '../remote/remote_api_client.dart';
import '../service_exceptions.dart';
import 'summarization_service.dart';
import 'summary_prompt.dart';
import 'summary_result.dart';

/// [SummarizationService] backed by a cloud provider chat endpoint.
class RemoteSummarizationService implements SummarizationService {
  RemoteSummarizationService({
    required this.client,
    this.speed = ProcessingSpeed.standard,
    required this.apiModelId,
    required this.fallbackTitle,
  });

  final SummaryProviderClient client;
  final ProcessingSpeed speed;
  final String apiModelId;
  final String fallbackTitle;

  @override
  Future<SummaryResult> summarize(
    String transcript, {
    required bool german,
    RemoteCancellation? cancellation,
  }) async {
    final raw = await client.summarize(
      systemPrompt: SummaryPrompt.system(german),
      userPrompt: transcript,
      modelId: apiModelId,
      speed: speed,
      cancellation: cancellation,
    );
    if (raw.trim().isEmpty) {
      throw const RemoteApiException('The provider returned an empty summary.');
    }
    return SummaryPrompt.parse(raw, fallbackTitle: fallbackTitle);
  }
}
