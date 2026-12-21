# ADR: Cloud BYOK Providers and Drift Persistence

- Status: Accepted
- Date: 2026-08-28

## Context

Local speech and summary engines added model downloads, native libraries, FFmpeg conversion, Android foreground services, large binaries, and operational complexity while producing weaker transcription results. SharedPreferences stored large untyped settings and note payloads without transactions or schema migrations.

The application requires personal API keys for OpenAI or Google Gemini, independent providers for transcription and summary, durable notes, and safe migration of existing user data.

## Decision

Support only OpenAI and Google Gemini. Use direct REST clients over the existing HTTP stack for batch processing, with separate transcription and summary provider contracts. Live dictation, added later, uses a separate WebSocket client contract with the same providers. Store API keys only in `FlutterSecureStorage`.

Use Drift with SQLite for settings, notes, points, to-dos, transcript segments, and migration state. Import valid SharedPreferences data once in a Drift transaction. Follow the [legacy cleanup rules](../architecture.md#persistence) to preserve rejected records and remove eligible source values after the commit.

Remove local models, downloads, FFmpeg, Hugging Face settings, background download infrastructure, and the processing foreground isolate. Use provider-supported audio formats and explicit app-file ownership with bounded cleanup.

## Consequences

- processing requires network access and provider API access;
- users control and pay for their provider accounts;
- audio and optional transcript text cross provider trust boundaries;
- the application becomes smaller and removes local engine lifecycle complexity;
- typed migrations and transactions replace untyped JSON persistence;
- SharedPreferences remains temporarily as a migration-only dependency;
- historical local provider/model provenance remains readable even though no new local processing can occur.

## Automatic import and sharing (PRIV-01)

The owner accepts the current timing of recipient information for ordinary file
selection, external opening and sharing. These flows preserve automatic processing.
Users entering from another app may miss which provider receives audio or optional
summary text before processing begins. Recovered picker results still require
confirmation of all applicable recipients. This decision does not establish legal
compliance or extend to other data flows.

## Live recording notice (PRIV-02)

The owner accepts keeping the current recording controls without an additional
recipient and timing notice at the point of activation. With microphone access
already granted, users may start streaming audio to their transcription provider
without seeing the recipient or the immediate transfer at that moment. This
decision covers live recordings only and does not establish legal compliance.

## Gemini key help

The owner accepts keeping the Gemini age, professional use and billing conditions in optional key help (PRIV-04). Users may miss those conditions before connecting. This decision does not establish legal compliance.
