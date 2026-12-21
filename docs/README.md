# Transcriber guides

[Download](https://github.com/boommasterxd/transcriber/releases/latest) · [Pick the right installer](../README.md#choose-your-download) · [Connect a provider](provider-setup.md) · [Get started](../README.md#get-started)

## What would you like to do?

| Task | Instructions |
| --- | --- |
| Dictate into apps and websites | [Desktop dictation pill](desktop.md#dictation) · [Android keyboard](using-transcriber.md#use-the-transcriber-keyboard) · [Floating microphone](using-transcriber.md#keep-your-current-keyboard) |
| Improve the wording | [AI editing and cleanup](using-transcriber.md#choose-how-to-clean-up-speech) · [Text formatting](using-transcriber.md#format-transcripts-and-dictation) · [Names and spelling](using-transcriber.md#add-names-and-technical-terms) · [Language](using-transcriber.md#change-the-look-and-language) |
| Turn audio into text | [Record a note](using-transcriber.md#record-a-note) · [Import a file](using-transcriber.md#import-an-audio-file) · [Read a voice message](using-transcriber.md#read-a-shared-voice-message) |
| Work with a note | [Search and replay](using-transcriber.md#read-replay-and-share) · [Summary and to-dos](using-transcriber.md#summaries-and-tasks) · [Share or export](using-transcriber.md#copy-share-and-export) |
| Control data and costs | [What gets sent](provider-setup.md#data-transfer) · [Processing speed](using-transcriber.md#choose-a-processing-speed) · [Audio storage](using-transcriber.md#keep-or-remove-audio) · [Erase local data](using-transcriber.md#reset-transcriber) |
| Manage the app | [Start at login](desktop.md#start-at-login) · [Quit the app](desktop.md#background-mode) · [Install updates](using-transcriber.md#update-transcriber) |

## Troubleshooting

- [My key is rejected or a model is missing](provider-setup.md#if-connection-fails)
- [I can’t open an audio file](using-transcriber.md#import-an-audio-file)
- [Android dictation stopped](using-transcriber.md#if-android-dictation-stops)
- [Dictated text doesn’t appear on my computer](desktop.md#if-text-does-not-appear)

[Privacy policy](privacy-policy-en.md) · [Datenschutzerklärung](privacy-policy.md) · [Report a security issue](../SECURITY.md)

## Documentation Index

| Document | Purpose |
|---|---|
| [`docs/README.md`](README.md) | Lists all guides and architecture decisions. |
| [`docs/architecture.md`](architecture.md) | Describes application layers, entry points, processing flows, and integration boundaries. |
| [`docs/cache-lifecycle.md`](cache-lifecycle.md) | Defines audio ownership, managed directories, cleanup, TTL, and quota behavior. |
| [`docs/ci-test-selection.md`](ci-test-selection.md) | Explains impacted-test selection, conservative fallbacks, runner reuse, and dependency-cache policy. |
| [`docs/code-quality.md`](code-quality.md) | Defines strict quality gates, local verification commands, and CI behavior. |
| [`docs/configuration.md`](configuration.md) | Documents supported toolchains, runtime settings, external services, and secret handling. |
| [`docs/decisions/accessibility-limitations.md`](decisions/accessibility-limitations.md) | Records accepted limitations of dictation controls, sidebar resizing, waveforms, focus borders and button contrast. |
| [`docs/decisions/bounded-native-recording.md`](decisions/bounded-native-recording.md) | Explains native WAV byte limits, capture ownership, and lifecycle synchronization. |
| [`docs/decisions/cloud-byok-and-drift.md`](decisions/cloud-byok-and-drift.md) | Records the cloud-only BYOK and Drift persistence decision. |
| [`docs/decisions/repository-admin-bypass.md`](decisions/repository-admin-bypass.md) | Records the owner's accepted admin bypass and its effect on required checks. |
| [`docs/desktop.md`](desktop.md) | Explains desktop installation, dictation, packaging and platform verification. |
| [`docs/operations.md`](operations.md) | Provides local development, validation, build, and release operating procedures. |
| [`docs/privacy-policy-en.md`](privacy-policy-en.md) | Contains the English privacy policy for Transcriber. |
| [`docs/privacy-policy.md`](privacy-policy.md) | Contains the German privacy policy for Transcriber. |
| [`docs/provider-setup.md`](provider-setup.md) | Explains how to create and safely configure OpenAI and Gemini API keys. |
| [`docs/security.md`](security.md) | Describes protected assets, trust boundaries, controls, assumptions, and residual risks. |
| [`docs/using-transcriber.md`](using-transcriber.md) | Explains recording, file imports, sharing, dictation and reading notes. |
