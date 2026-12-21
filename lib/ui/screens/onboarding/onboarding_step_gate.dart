enum SetupStep { provider, models, dictation, preferences }

/// A connected provider suffices for both tasks. An unused summary model never
/// prevents setup and must not trigger a catalog request.
bool canAdvance({
  required SetupStep step,
  required bool hasProvider,
  required bool transcriptionReady,
  required bool summaryEnabled,
  required bool summaryReady,
}) => switch (step) {
  SetupStep.provider => hasProvider,
  SetupStep.models => transcriptionReady && (!summaryEnabled || summaryReady),
  SetupStep.dictation || SetupStep.preferences => true,
};
