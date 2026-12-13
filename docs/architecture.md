# Architecture

## Scope

Transcriber is a Flutter Android application with four Flutter entry points. It accepts recorded, selected, opened, or shared audio and produces a `TranscriptNote`. Dictation runs either as an Android keyboard or as a floating control above another keyboard. Batch transcription is required for notes and summarization is optional. Each stage independently selects OpenAI or Google Gemini.

There is no local inference, model download, FFmpeg conversion, or foreground processing isolate.

## Dependency Direction

The dependency direction is:

```text
UI -> Riverpod state -> services and repositories -> models and integrations
```

- `lib/core/` owns localization, theme, and presentation utilities.
- `lib/data/models/` owns framework-independent application values.
- `lib/data/catalog/` owns the two providers and their defaults.
- `lib/data/database/` owns Drift tables, migrations, and the generated schema adapter.
- `lib/data/repositories/` owns typed settings and note persistence.
- `lib/services/` owns audio, provider REST and WebSocket, processing, share, platform-channel, and storage boundaries.
- `lib/state/` owns Riverpod dependency wiring and application state.
- `lib/ui/` renders state and delegates work.
- `android/` owns Android entry points and bounded share-file copying.

`lib/ui/navigation.dart` keeps the app-facing navigator facade. Record and processing screens call focused route functions in `processing_navigation.dart` and `navigation_routes.dart`, respectively, so route construction does not create reverse imports into the facade.

Settings use framework-independent `AppearanceSettings`, `TranscriptionSettings`, and `SummarySettings` values. Flutter theme modes and accent colors are mapped only in `lib/core/theme/`. `TranscriptNote` groups recording metadata, processing origins, and generated content. Drift tables persist notes, and the migration reads the legacy flat JSON format.

## Entry Points and Bootstrap

`lib/main.dart` declares four entry points:

- `main` renders the normal application;
- `shareMain` delegates to `lib/share_entrypoint.dart` for the translucent Android share target;
- `keyboardMain` delegates to `lib/keyboard_entrypoint.dart` for the Android input method.
- `pillMain` reuses that lightweight bootstrap for the optional Android 13+ accessibility overlay.

The main and share entry points mount a startup view before loading dependencies. `loadAppBootstrap`:

1. opens the Drift database;
2. atomically imports legacy SharedPreferences data once;
3. loads settings and provider connection state concurrently, leaving historical transcripts on disk;
4. supplies the initialized dependencies to the startup gate, which injects them into Riverpod and mounts the app surface.

A startup failure closes any database opened by that attempt and shows a retry action. The share startup view also supports dismissal. Orderly share shutdown drains current processing, waits for startup maintenance, closes the owned database and then finishes the native activity. Detachment requests cleanup without waiting for another native finish call.

After the app surface mounts, maintenance runs cache cleanup and removes obsolete credentials that still need cleanup. The regular app also retries the durable retained-audio deletion queue. Both entry points use the [shared quota at reservation time](cache-lifecycle.md#limits).

SharedPreferences holds the local feature-tip preferences, last suggestion and display time, and is also used for legacy migration. The migrator reads the old payload, preserves rejected records when needed, and removes eligible source values after the Drift commit. See [persistence](#persistence) for the cleanup and retry behavior.

The normal entry point opens Android's Storage Access Framework through `AudioImportPickerService` and the native `AudioDocumentPicker`. The picker accepts one openable `audio/*` content URI with a temporary read grant. Android activity state retains only the pending document request code. After system recreation, the normal entry point checks once for the returned document and offers it after onboarding. An explicit confirmation starts cloud processing. A new pick supersedes an unfinished recovery, and dismissing the offer deletes the app-owned copy. The original stays with its document provider.

The document picker and native share activity copy external audio once into app cache through the same process-wide single-worker executor. Dart registers the validated copy in place. The deadline is 60 seconds from the document result or share import start. The native share activity is the media-sharing entry point and uses the first URI for `SEND_MULTIPLE`. Audio `VIEW` and share filters enter through that path, including explicit media intents forwarded from the launcher. An early `getInitialSharedPath` call waits for a completed import. Activity destruction, explicit finish, or the deadline cancels pending work. Native code owns descriptors, streams, cancellation signals and incomplete files until handoff. Late handoffs after dismissal are discarded on a best-effort basis. A separate bounded cleanup worker keeps cancellation off the main thread. An uncooperative provider can occupy the single import slot until its I/O returns.

The keyboard entry point deliberately loads only the database, settings repository, active settings, and secure credential boundary. It does not load notes or run cache cleanup. `TranscriberInputMethodService` owns a dedicated `FlutterEngine` and embeds the keyboard Flutter view in a measured 312 dp input container. Fullscreen extract mode is disabled so Android cannot expand the dictation surface over the application. Native Android code owns editor lifecycle, microphone capture, and `InputConnection`; Flutter owns the dictation controller and keyboard presentation.

Keyboard activation is optional. If the transcription provider lacks a stored key, the keyboard setup page links directly to the provider settings. Both setup pages link to the same transcription picker. Each explains the transfer timing and microphone permission. Only the pill guides the user to the accessibility service, using its Android-localized label. The keyboard guides the user through enabling and selecting its input method. Each prerequisite has its own action. Android reports the current input method on refresh, after platform actions and on resume. The dictation guide opens on demand.

## Adaptive Presentation

`AppTheme` defines spacing, reading width, text hierarchy and motion. `AppPalette` maps each saved accent to light and dark surfaces, interactive colors and contrasting foregrounds. `AppScaffold` adds a soft accent gradient to the white or black canvas. Group related settings in `SurfaceCard`. The capture dock uses a precomposed tint above the library’s edge fade. Scrolling and modal transitions avoid repeatedly sampling and blurring the list behind it. High contrast removes the accent wash. Floating messages are limited to 480 logical pixels on wide screens.

Use `MotionReveal` for optional rows, including their spacing, and `MotionSize` for content that changes its measured size. Keep sensitive editors out of the outgoing tree. `MotionSwap` switches compact labels and controls by state, with interaction and focus reserved for the incoming control. Use `MotionPane` for pages that must release their previous state immediately. Never key a transition by a playback position, waveform sample or keystroke. Reuse stationary children under moving layers. Route progress, audio meters and playback fill should drive the transform or painter directly. Keep live microphone levels and intermediate dictation text out of the parent layout.

`MotionList` animates single edits and undo in lazy lists. A search replaces results at the midpoint of a single fade, while pagination preserves existing rows. Routes, sheets and notices keep their native dismissal and accessibility behavior. Respect the system’s reduced-motion preference and keep direct manipulation, including seeking and pill dragging, under the user’s finger.

`VoiceRibbon` draws a common, illustrative waveform. The recorder, dictation keyboard and pill drive its amplitude from microphone readings. Processing uses a repeating animation and staggered dots. `MotionLoop` stops when the subtree is inactive or the user requests reduced motion. A static hourglass replaces the moving dots in reduced-motion mode.

The main and share engines synchronize the saved accent with Android through `LauncherIconChannel`. Five allowlisted launcher aliases target a short-lived `LauncherActivity`. It opens the stable `MainActivity` task with a fresh intent and finishes. This keeps Android from closing the current screen when the running alias is disabled. Changes run serially off the UI thread, in one package-manager update on Android 13 and later. Earlier versions enable the chosen alias first. Startup reconciles the saved preference with the enabled alias. Android controls the adaptive icon mask and system theming.

At 720 logical pixels the library and settings switch to adjacent navigation and content panes. The setup rail also requires enough height and space for scaled text. Compact screens use a single column and push detail routes. Settings and saved notes share a row for the title and back control. Setup places the title below the progress row. Shared previews keep the title in their body. The library keeps import and record within reach while scrolling, and hides the floating controls during text entry. The setup header yields space to the credential editor when the software keyboard opens.

## Provider Boundaries

Settings provide direct access to provider credentials, model selection and independent keyboard and pill setup. Appearance, language, feature tips and privacy appear inline on phones and in the General pane on tablets. Model selection shows separate speech-to-text and summary task cards with purpose, current API model, and provider. The summary switch belongs to its card. The task-specific picker shows the connected provider or a segmented switch when both are available. A checkmark identifies the selected model in the live catalog. Keyboard navigation moves focus. Activating a model by touch, Enter or Space persists its provider and identifier together and closes the picker. Browsing providers or dismissing the picker preserves the saved choice. The header refresh action, pull-to-refresh, F5 and a screen-reader action reload the catalog. If the catalog fails, each affected task shows a brief status. The picker groups recovery guidance and a retry button, while an empty catalog has a distinct refresh action. Loading, errors, missing credentials, and unavailable saved models cannot be selected. The provider connections page manages the credentials shared across processing stages and keyboard dictation. The overview reads the installed version and build number through `AppVersionService` and caches the result for the application lifetime.

Opening the settings overview clears focus from an active text editor. The model picker, privacy reader and share preview use `app_bottom_sheet.dart` for route options, width, surface, drag handle, barrier and a maximum height of 92% of the viewport. Dismiss sheets with the system Back action or a downward drag. The model list builds rows lazily and scrolls longer catalogs. The share result fills the available sheet, while progress and error states wrap their content up to the same height limit. A failed save keeps the result visible for another local save attempt.

Shared pressable controls expose localized semantic names, selected state where applicable, visible keyboard focus, and Enter/Space activation. The search and credential fields share an accent-tinted outline and focused icon. High-contrast mode uses an opaque field outline. The library count uses the title baseline and Roboto lowercase height. The audio retention switch and its label form one accessible control. App-controlled onboarding and processing effects honor the system reduced-motion setting.

Setup and settings share a privacy entry that keeps the cloud disclosure visible. It opens the bundled German or English policy without a network request. The reader groups second-level headings into chapters, retains subheadings, and collects links beneath their subsections. In-document references open another chapter. Android Back returns to the previous chapter or contents, then dismisses the sheet. The explicit GitHub action and external references use the system application for HTTPS or email.

First launch takes users through connecting a provider, choosing models and setting language and appearance. The compact DE/EN switch changes the interface language in place at every step. Each option retains its full language name for assistive technology. Compact connection rows reveal one credential form at a time and require at least one verified provider. Expanding a credential editor creates its controller and reads the stored key for its masked field. Collapsing clears that value and removes the field from focus, semantics and hit testing. An explicit replacement draft can be reopened while its provider card remains mounted. The help button inside the field opens instructions for the chosen provider. Successful verification collapses the first-run editor. Editors use the shared size transition and honor disabled system animations. The next screen offers connected providers and replaces disconnected selections with a connected provider. Progress requires a model from the current catalog for transcription and, when enabled, summaries. Disabled summaries require no catalog. Going back preserves credentials and model choices. Settings use the same task cards.

Provider behavior is split into small contracts:

- `TranscriptionProviderClient` uploads audio and returns a transcription.
- `SummaryProviderClient` returns structured text for summaries and optional advanced cleanup.
- `ModelCatalogClient` lists selectable models.
- `RemoteProviderClient` composes the three contracts for the factory.

`OpenAiClient` and `GoogleClient` implement direct REST requests with the existing `http` stack. Provider model catalogs are loaded dynamically and filtered by `ProviderModelCapabilities` because neither catalog exposes complete audio-input and text-output modality metadata. Dedicated transcription models use provider-native transcription payloads, while compatible multimodal models receive audio plus a plain-text transcription instruction. Provider-specific payloads and errors remain behind those clients. API keys are transmitted in headers and are never placed in URLs, database rows, logs, or user-visible error details.

OpenAI audio chat and [Gemini inline audio](https://aistudio.google.com/docs/audio) stream Base64 chunks into a JSON request with a known content length. Gemini uses this path for audio up to 1 MiB. Larger Gemini inputs use the Files API to keep the upload binary. Gemini transcription Interactions omit continuation IDs, and transcription and summary requests send `store: false`. Uploaded files are separate resources. A bounded best-effort deletion attempt for a known file runs independently of reporting the processing result.

Each REST request owns an abort trigger, deadline, and bounded response subscription. A processing run shares its cancellation signal across upload, transcription, optional summary and file polling. Supported transports abort I/O, including stalled uploads and late headers. The SDK stream closes on cancellation, and subscription cleanup waits at most one second. Within one batch job or buffered dictation, stages using the same provider and key share an HTTP client. The job closes its clients in `finally`. A credential change or a new job starts a separate scope. Catalog loads and credential checks retain independent clients. Injected clients remain caller-owned and must support abortable requests to terminate their own I/O.

Both dictation surfaces share the `LiveTranscriptionClient` session contract. `LiveDictationModelCatalog` maps `gpt-transcribe` to `gpt-live-transcribe` for dictation only. `DictationMode` routes the resolved model ID to a streaming client or `BufferedDictationClient`. Streaming uses 24 kHz for OpenAI and 16 kHz for Google. Buffered sessions retain bounded 16 kHz PCM pages and stream them with a WAV header through the ordinary transcription client only on finish. Language hints are normalized per protocol, including `de-DE` and `en-US` for Gemini. A single start operation resolves settings and credentials for the current editor before provider setup and microphone capture. Native `AudioRecord` emits mono PCM16 through an event channel. The native handoff queue holds at most 12 chunks of 4,800 bytes and stops capture on overflow. Capture and editor transitions discard queued audio from the previous session.

The live connector uses a direct TCP/TLS connection with certificate and hostname validation. A single application deadline covers DNS, TLS, WebSocket upgrade and provider setup. Cancellation closes available HTTP and socket handles and rejects late results. The connection gate holds an unfinished native TLS handshake until it settles, so another attempt cannot stack behind it. Sanitized failures distinguish authentication, quota, model access, configuration, timeout and transient disconnects.

Connected live uploads use a FIFO capped at 256 KiB of UTF-8 messages, including the in-flight write. `WebSocket.addStream` propagates transport backpressure instead of accumulating unchecked `add` calls. Each write has a five-second deadline; overflow or a stalled/failed write ends the session with a sanitized connection failure and drops queued audio. Setup, audio, and finalization use the same ordered sender. Transport completion is not provider acknowledgement.

OpenAI live transcription opens a dedicated Realtime session with `intent=transcription`. It disables server-side turn detection and commits at a speech pause or after 12 seconds for turn-based models. Stop drains the in-flight turn and any remaining audio, following the [Realtime transcription protocol](https://developers.openai.com/api/docs/guides/realtime-transcription). Live deltas remain replaceable while recording. Finalization waits up to four seconds for the manual commit acknowledgement and the final transcript for its confirmed item ID. An older or duplicate final cannot finish a newer turn.

## Processing Flow

```text
record, import, or share
  -> app-owned temporary audio or validated external reference
  -> selected transcription provider and model with supported spelling hints
  -> optional local cleanup or selected text editor
  -> readable in-memory transcript while an optional summary runs
  -> Drift note transaction and optional staged audio promotion
  -> app-owned working-copy cleanup
```

`ProcessingPipeline` receives an immutable settings snapshot and separate credentials for the active stages. Transcription and summary providers are independent. New notes record provider and model origins, and legacy origin fields remain readable. The controller uses the request's settings snapshot to select upload targets and decide whether to retain audio when saving the note.

For native Gemini transcription, duration validation finishes before upload. For other models, the duration probe and recognition can run concurrently. Large provider messages use a worker isolate to encode or decode JSON. Small messages stay on the calling isolate.

Each engine reads [speech preferences](configuration.md#dictionary-and-cleanup) once per session. `TextCleanup` applies local rules in Auto mode and limits advanced editing to 64 calls per recording or live connection. Non-live chunks of ordinary Latin prose can use up to 8,000 UTF-16 code units. Live and denser input retain the 6,000-unit bound. Before sending any part of an edit, the app checks that the entire text can be split within the remaining call budget. If it cannot, the original text is kept without sending a cleanup request. A file or buffered dictation has a 90-second editing budget. `CleanDictationClient` sends only confirmed live text for editing, serializes requests, groups waiting turns and allows six seconds per batch. Late responses after cancellation cannot insert text. A rejected or malformed edit falls back to the original input. Saving and optional summarization use the resulting text.

When automatic summaries are enabled, the reader gets a transient transcript after cleanup. The preview has the same note ID as the final result. It cannot satisfy a save or retry. Completion keeps an active reader on the same paragraph when the player, title or summary controls change size. Only a completed result, including a transcript with a summary error, can enter the save transaction. The share sheet waits for the user's save action.

Leaving a running processing view cancels the run's local provider request or poll and prevents subsequent processing stages. Abortable transports stop local I/O and response consumption. A provider can still process a request it already accepted. The controller cleans up its owned staging and temporary files on cancellation and preserves the original external source.

Processing routes carry distinct ownership tokens. A pop requests cancellation immediately, and a result from an exiting route cannot replace the current page. The controller allows one pending replacement while the cancelled operation drains; dismissing that replacement discards its owned input. An already accepted note save completes before the replacement starts and keeps its persisted audio.

Discarding a captured recording requires confirmation. When native recording stops at the limit or after an interruption, the recorder hides the live indicator and resume action. The captured audio remains available to transcribe or discard. Tapping **Transcribe** or releasing a held **Record** or **Resume** button stops capture and starts processing with the current settings. Model selection shows the configured recipients. Selecting, opening or sharing a new audio file starts processing once the processing view is visible and the app is in the foreground. Only a recovered picker result requires a separate confirmation showing the recipients. The processing view identifies the provider and model for each stage. A new run reads the current settings. Local save retries reuse the completed result. Import and navigation failures show a localized error, and cancellation discards the app-owned working copy.

For notes without an overview, **Summarize transcript** explicitly sends the existing text to the displayed summary model. `NoteSummaryController` checks the current selection, reads only the summary credential and cancels pending requests when the reader closes. A transaction attaches the overview and its provenance to the matching saved transcript without replacing the title, recording or transcript. A local save retry reuses the result while the reader stays open. Shared previews keep the result in memory until **Save**. Neither path changes the automatic summary setting.

After successful transcription, a summary failure produces a transcript-only note with empty summary fields and a nullable `summaryError` diagnostic. Transcription failures still abort processing. Empty summary responses and Gemini token-limit truncation count as summary failures. Detail views and the share preview display a localized warning and the stored diagnostic above the full transcript. The regular flow saves the note; the share preview retains its existing explicit save/discard boundary. Audio retention and cleanup follow the same transaction rules as fully summarized notes.

## Keyboard Dictation Flow

```text
active supported editor
  -> session-scoped AudioRecord PCM chunks
  -> live: WebSocket segments, composing text in the keyboard only
  -> buffered: PCM pages, upload once on stop or expiry, no partial writes
  -> pause releases the microphone, resume keeps the original session
  -> stop commits the complete session transcript
  -> discard clears the confirmed composing region
  -> editor change, keyboard hide, or failure closes all session resources
```

`EditorFieldPolicy` rejects password, PIN, non-text, and no-personalized-learning editors before recording can start. `EditorSessionGate` assigns a new identifier on every editor transition and rejects late platform calls and provider events from stale sessions. The service writes all finalized segments into one composing region until the user stops. Discard and editor changes clear that region when Android confirms its position. Editors that omit or delay confirmation may leave draft text in place. The service never reads surrounding text. Editor writes and visibility transitions are serialized, preventing late partials and cleanup from overwriting newer state. The session-gated backward action deletes an active selection or one code point, with a delete-key fallback for incompatible editors. Holding it repeats and accelerates until release.

A bounded in-memory audio queue bridges short reconnects and is cleared when the session ends. Gemini emits finalized speech segments in Verbatim mode for the editor to compose in order. The target editor renders recognized text. The keyboard shares the recorder’s controls and microphone-driven waveform. Both respect reduced motion. The top bar places the provider between the keyboard switch and backspace. The live timer sits above the recording controls. Connecting shows progress and cancellation. Live capture starts after the provider acknowledges setup. Buffered capture starts after local validation. Both text and binary WebSocket messages are supported.

Android serializes microphone operations on a worker and invalidates capture immediately when the editor changes. Buffered dictation releases each PCM page as the upload consumes it. Android reads imported audio duration from the private copy with MediaMetadataRetriever.

All dictation modes share an eight-minute session limit and a PCM byte budget that also applies across reconnects. The session ends after one minute paused or one minute of capture without PCM. At a limit, the controller stops capture and attempts normal finalization for the active editor. A transport interruption at that point can still allow already received text to be committed.

The WebSocket connector resolves omitted ports before the HTTP upgrade so the custom dialer and same-origin check use the same port. Live WebSocket compression is disabled. Large messages are decoded one at a time in a background isolate while the stream is paused. The transport reads at most 5 MiB plus 64 KiB of protocol overhead between completed messages and feeds the parser in slices of at most 16 KiB. Message payloads have a separate 5 MiB limit before JSON decoding and schema validation. The controller caps the complete session transcript at 250,000 characters and coalesces waiting composition writes while preserving serialized final commits.

### Floating dictation

`DictationPillService` uses Android’s accessibility input method API from API 33. A non-interactive one-pixel-wide view tracks keyboard insets while an eligible editor is active. The service suppresses the pill when the Transcriber keyboard is selected. `PillOverlay` starts a Flutter engine on demand, detaches the view on hide and releases the idle engine after 30 seconds. Only the normalized drag position is saved in its private Android preferences.

The overlay keeps one fixed-size Flutter surface while recording starts and stops. Inside it, `PillViewport` animates the pill and its controls together around the saved position. `PillPlacement` limits touch input to the current pill bounds so the surrounding keyboard stays usable. The waveform moves while connecting and responds to microphone levels once capture starts.

The two surfaces share the controller, audio publisher, microphone recorder and session checks. The pill skips interim results. For live models it serializes confirmed snapshots and inserts only the new suffix into the current editor. It never replays the full transcript on stop. Buffered models insert once after recording ends. Cancelling drops pending writes and leaves inserted text intact. Hiding or changing the editor invalidates the session and stops capture before the view is detached. Android does not acknowledge the final insert, so the app never retries it automatically.

## App updates

The onboarded main entry point schedules one update check after the first frame of a launcher start. A main activity forwarding an audio intent, the share engine and both dictation engines never schedule it. The switch is available before the first check on the preferences step. Returning from system settings rechecks access to the installer without starting another download or installation.

`UpdateController` shares a release list between the launch notice and the Updates screen. `GitHubReleases` fetches metadata and release notes together using a separate unauthenticated client. The release sheet renders plain text and opens only a link built from the repository and version.

After a download request, the main activity starts the private `UpdateDownloadService` with the Android data sync foreground service type. Its worker streams one APK independently of the Flutter engine. The Updates screen reads progress while visible. On return it can recover the transfer, public release details and a completed APK from `UpdateCache` even if an online check fails or is disabled. A stopped service requires an explicit resume. Only `UpdateChannel` can verify and stage an APK for Android’s confirmation dialog. See [update verification](security.md#update-verification).

## Persistence

Drift tables store singleton settings, notes, ordered key points, ordered to-dos, ordered transcript text segments, and migration markers. Transcript segments store text and order. Settings updates apply the user's change to the current row in a write transaction. The main app refreshes persisted settings on resume, and the controllers read current settings at processing boundaries. API keys remain exclusively in `FlutterSecureStorage`.

Ordinary note operations insert, restore, delete, or toggle one persisted item. Reads and targeted mutation results are transactional, and each controller serializes state publication after successful commits. Whole-snapshot replacement is reserved for explicit import or test setup. Failed saves retain the finished note and audio for idempotent persistence retry without another provider call. Share commit and discard coordinate ownership so dismissing a saving preview preserves committed audio. An undoable deletion captures the current note and its children in the delete transaction. Undo restores that snapshot, and a failed restore offers a retry before retained audio is finalized.

Schema version 3 adds the nullable `notes.summary_error` column. Existing notes and legacy JSON default to no summary failure. The diagnostic survives note reloads and JSON round trips.

Legacy note decoding, validation, and sorting run in a worker isolate. The decoder still reads the whole legacy JSON list. The import rechecks its markers in the database transaction and writes note and child rows in batches of up to 128, committing the settings, notes and import marker together. Separate cleanup markers track legacy preferences. For a mixed note list, the migration preserves rejected records in `legacy_unimported_notes_v1` before marking the source list removable. Unreadable values and wholly rejected lists stay under their original key. Failed recovery writes or source removals can retry without reimporting notes. Obsolete credential cleanup runs after startup with a separate completion marker.

History loads metadata-only batches of at most 50 entries using a cursor based on creation date and ID. The phone list and tablet sidebar keep at most 200 entries and load pages in either direction by date and ID. Rows render lazily. The count and revision come from one read query without reserving the SQLite writer. A complete first page supplies its own total. Otherwise the controller publishes that page before requesting an uncached exact total. It reuses the total for the same normalized filter and database revision, ignores stale results, and keeps the loaded entries usable if counting or loading more fails. A changed search or history revision reloads from the newest matching entry. Resume checks the revision before reloading. The share entry point loads no history.

Selected details load by primary key. One ordered `UNION ALL` reads the note’s points, tasks and transcript lines within the same transaction. New notes use a returning insert and a single child batch. The conflict path replaces existing children. Both paths use the stored row and a copy of the committed children to avoid reloading the note. Active detail providers dispose their data with their consumers. The mutation controller retains at most eight recently changed notes. Resume checks for peer-engine edits before invalidating detail consumers. The database interceptor exposes a generic typed error and keeps driver messages and SQL arguments out of UI errors.

Phone and tablet details and the share result use a lazy `NoteReader`. Notes with summaries keep **Overview** and **Transcript** within reach as the reader scrolls. Other notes open directly on the transcript, with a compact notice when summarization failed. Tasks are interactive only in saved notes. Saved notes also expose processing metadata on demand. Long single-block transcripts can wrap across grapheme-aligned display segments. Copy and share use the original transcript text.

The audio player checks source availability asynchronously and initializes the decoder on the first play or seek action. The waveform stays vertically centered. Its elapsed section uses the active accent and the remaining section stays neutral gray in every playback state. The underlying slider accepts touch, keyboard and accessibility adjustments.

The interface labels known generated titles, summaries, key points and action items. Older summaries without established provenance display an unknown-origin label. Plain-text note sharing includes the title, any usable summary, and the transcript. When the title or summary has known generated provenance, sharing adds a `Transcriber-Provenance` JSON line with version 2 and separate IPTC `digitalSourceType` entries for the known fields. The marker is informational and receiving apps may omit it.

Schema version 4 adds the `(created_at DESC, id DESC)` history index and a `title_search` value normalized with Dart lowercase for consistent Unicode search. Upgrade normalizes existing titles in batches of 128 rows without reading transcripts. Literal `%`, `_`, and backslash search characters are escaped as data.

Schema creation, upgrades, and their version marker commit in one SQLite transaction. The version 4 step also recognizes a `title_search` column or history index left by the older non-atomic migration and finishes the backfill safely. Foreign-key enforcement is disabled before schema upgrades and enabled before normal queries on every connection, preserving child references and cascading deletion. Schema version 5 adds a durable queue for retained audio pending deletion; a deleted note's audio path enters that queue in the same transaction as the note removal.

Schema version 6 adds a history revision and an optional FTS5 trigram index over normalized titles. Triggers update the revision and index on note insertion, deletion, and title updates. When the index is available and the bounded probe finds at most 512 candidates, title search narrows the candidate set and applies the exact literal substring match. Short or common queries use the existing history order and literal filter. FTS5 secure deletion removes obsolete index entries.

Schema version 7 adds a nullable title provenance flag. Existing notes keep an unknown title source unless that information was already recorded in the imported legacy note.

## Audio Ownership

`ManagedAudioFile` carries explicit `external`, `temporary`, or `retained` ownership. Destructive operations validate that a path belongs to the corresponding app directory. External originals are never deleted. See [cache lifecycle](cache-lifecycle.md).
