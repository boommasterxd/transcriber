# Transcriber guides

[Install the APK](../README.md#get-started) · [Connect a provider](provider-setup.md) · [Open the user guide](using-transcriber.md)

## Common tasks

- [Read a shared voice message](using-transcriber.md#read-a-shared-voice-message) or [summarize an existing note](using-transcriber.md#read-replay-and-share).
- [Keep your keyboard and use the pill](using-transcriber.md#keep-your-current-keyboard) or [enable the Transcriber keyboard](using-transcriber.md#use-the-transcriber-keyboard).
- [Add dictionary terms](using-transcriber.md#add-names-and-technical-terms), [choose cleanup modes](using-transcriber.md#choose-how-to-clean-up-speech) or [adjust processing speed](using-transcriber.md#choose-a-processing-speed).
- [Check what goes to each provider](provider-setup.md#data-transfer) and [manage saved audio](using-transcriber.md#keep-or-remove-audio).
- [Read release notes and install an update](using-transcriber.md#update-transcriber).

## Documentation Index

| Document | Purpose |
|---|---|
| [`docs/README.md`](README.md) | Lists all guides and architecture decisions. |
| [`docs/architecture.md`](architecture.md) | Describes application layers, entry points, processing flows, and integration boundaries. |
| [`docs/cache-lifecycle.md`](cache-lifecycle.md) | Defines audio ownership, managed directories, cleanup, TTL, and quota behavior. |
| [`docs/ci-test-selection.md`](ci-test-selection.md) | Explains impacted-test selection, conservative fallbacks, runner reuse, and dependency-cache policy. |
| [`docs/code-quality.md`](code-quality.md) | Defines strict quality gates, local verification commands, and CI behavior. |
| [`docs/configuration.md`](configuration.md) | Documents supported toolchains, runtime settings, external services, and secret handling. |
| [`docs/decisions/accessibility-limitations.md`](decisions/accessibility-limitations.md) | Records accepted limitations of pill placement, waveforms and focus borders. |
| [`docs/decisions/bounded-native-recording.md`](decisions/bounded-native-recording.md) | Explains native WAV byte limits, capture ownership, and lifecycle synchronization. |
| [`docs/decisions/cloud-byok-and-drift.md`](decisions/cloud-byok-and-drift.md) | Records the cloud-only BYOK and Drift persistence decision. |
| [`docs/decisions/repository-admin-bypass.md`](decisions/repository-admin-bypass.md) | Records the owner's accepted admin bypass and its effect on required checks. |
| [`docs/operations.md`](operations.md) | Provides local development, validation, build, and release operating procedures. |
| [`docs/privacy-policy-en.md`](privacy-policy-en.md) | Contains the English privacy policy for Transcriber. |
| [`docs/privacy-policy.md`](privacy-policy.md) | Contains the German privacy policy for Transcriber. |
| [`docs/provider-setup.md`](provider-setup.md) | Explains how to create and safely configure OpenAI and Gemini API keys. |
| [`docs/security.md`](security.md) | Describes protected assets, trust boundaries, controls, assumptions, and residual risks. |
| [`docs/using-transcriber.md`](using-transcriber.md) | Explains recording, file imports, sharing, dictation and reading notes. |
