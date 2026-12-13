# Transcriber guides

Start with [installation](../README.md#get-started), [provider setup](provider-setup.md) or [using Transcriber](using-transcriber.md). For build and release work, see [operations](operations.md).

## Documentation Index

| Document | Purpose |
|---|---|
| [`docs/README.md`](README.md) | Lists all guides and architecture decisions. |
| [`docs/architecture.md`](architecture.md) | Describes application layers, entry points, processing flows, and integration boundaries. |
| [`docs/cache-lifecycle.md`](cache-lifecycle.md) | Defines audio ownership, managed directories, cleanup, TTL, and quota behavior. |
| [`docs/ci-test-selection.md`](ci-test-selection.md) | Explains impacted-test selection, conservative fallbacks, runner reuse, and dependency-cache policy. |
| [`docs/code-quality.md`](code-quality.md) | Defines strict quality gates, local verification commands, and CI behavior. |
| [`docs/configuration.md`](configuration.md) | Documents supported toolchains, runtime settings, external services, and secret handling. |
| [`docs/decisions/bounded-native-recording.md`](decisions/bounded-native-recording.md) | Explains native WAV byte limits, capture ownership, and lifecycle synchronization. |
| [`docs/decisions/cloud-byok-and-drift.md`](decisions/cloud-byok-and-drift.md) | Records the cloud-only BYOK and Drift persistence decision. |
| [`docs/decisions/repository-admin-bypass.md`](decisions/repository-admin-bypass.md) | Records the owner's accepted admin bypass and its effect on required checks. |
| [`docs/operations.md`](operations.md) | Provides local development, validation, build, and release operating procedures. |
| [`docs/privacy-policy-en.md`](privacy-policy-en.md) | Contains the English privacy policy for Transcriber. |
| [`docs/privacy-policy.md`](privacy-policy.md) | Contains the German privacy policy for Transcriber. |
| [`docs/provider-setup.md`](provider-setup.md) | Explains how to create and safely configure OpenAI and Gemini API keys. |
| [`docs/security.md`](security.md) | Describes protected assets, trust boundaries, controls, assumptions, and residual risks. |
| [`docs/using-transcriber.md`](using-transcriber.md) | Explains recording, file imports, sharing, dictation and reading notes. |
