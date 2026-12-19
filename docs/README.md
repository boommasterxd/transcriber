# Transcriber guides

Transcriber turns speech into text. Save a recording as a note, read a voice message without playing it aloud or speak into a text field in another app.

## Start here

1. Install Transcriber for [Android](../README.md#choose-your-apk), [Windows 11](desktop.md#windows-11) or [Linux](desktop.md#linux).
2. [Connect OpenAI or Google Gemini](provider-setup.md) with your own API key. Check [what the provider receives](provider-setup.md#data-transfer) before using personal audio.
3. [Make your first note](using-transcriber.md#record-a-note) or [dictate a reply](using-transcriber.md#dictate-into-another-app).

## Common tasks

| I want to… | Go to |
| --- | --- |
| Turn audio into text | [Record](using-transcriber.md#record-a-note) · [Import a file](using-transcriber.md#import-an-audio-file) · [Share a message](using-transcriber.md#read-a-shared-voice-message) |
| Work with a note | [Search and replay](using-transcriber.md#read-replay-and-share) · [Summaries and tasks](using-transcriber.md#summaries-and-tasks) · [Export](using-transcriber.md#copy-share-and-export) |
| Dictate on Android | [Keep my usual keyboard](using-transcriber.md#keep-your-current-keyboard) · [Switch to the Transcriber keyboard](using-transcriber.md#use-the-transcriber-keyboard) |
| Dictate on a computer | [Shortcuts](desktop.md#dictation) · [Pill position](desktop.md#customize-the-pill) · [Windows](desktop.md#windows-dictation) · [Linux and Wayland](desktop.md#linux-dictation) |
| Improve spelling and wording | [Audio language](using-transcriber.md#change-the-look-and-language) · [Dictionary](using-transcriber.md#add-names-and-technical-terms) · [Import a word list](using-transcriber.md#import-and-export-a-dictionary) · [Text cleanup](using-transcriber.md#choose-how-to-clean-up-speech) · [Lists and Markdown](using-transcriber.md#format-transcripts-and-dictation) |
| Control processing and storage | [Live transcription](using-transcriber.md#transcribe-during-recording) · [Speed and costs](using-transcriber.md#choose-a-processing-speed) · [Audio copies](using-transcriber.md#keep-or-remove-audio) · [Reset](using-transcriber.md#reset-transcriber) |
| Change how the app starts | [Start at login](desktop.md#start-at-login) · [Run in the background](desktop.md#background-mode) · [Update the app](using-transcriber.md#update-transcriber) |

## Troubleshooting

- [The provider rejects my key](provider-setup.md#if-connection-fails)
- [The audio file is too large](configuration.md#audio-formats-and-limits)
- [Android dictation stopped](using-transcriber.md#if-android-dictation-stops)
- [My browser does not accept dictated text](desktop.md#browsers-and-electron-apps)

## For contributors

Start with [the development setup](../README.md#development). See [architecture](architecture.md) for how the app works and [operations](operations.md) for validation, packaging and releases.

## Documentation Index

| Document | Purpose |
|---|---|
| [`docs/README.md`](README.md) | Lists all guides and architecture decisions. |
| [`docs/architecture.md`](architecture.md) | Describes application layers, entry points, processing flows, and integration boundaries. |
| [`docs/cache-lifecycle.md`](cache-lifecycle.md) | Defines audio ownership, managed directories, cleanup, TTL, and quota behavior. |
| [`docs/ci-test-selection.md`](ci-test-selection.md) | Explains impacted-test selection, conservative fallbacks, runner reuse, and dependency-cache policy. |
| [`docs/code-quality.md`](code-quality.md) | Defines strict quality gates, local verification commands, and CI behavior. |
| [`docs/configuration.md`](configuration.md) | Documents supported toolchains, runtime settings, external services, and secret handling. |
| [`docs/decisions/accessibility-limitations.md`](decisions/accessibility-limitations.md) | Records accepted limitations of pill placement, waveforms, focus borders and button contrast. |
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
