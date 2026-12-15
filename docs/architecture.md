# Architecture

## Scope

Transcriber is a Flutter Android application with four Flutter entry points. It accepts recorded, selected, opened, or shared audio and produces a `TranscriptNote`. Its dictation keyboard and optional floating pill insert transcription into the active text editor. Batch transcription is required for notes and summarization is optional. Each stage independently selects OpenAI or Google Gemini.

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
- `pillMain` uses the same lightweight entry point for the optional Android 13+ accessibility overlay.

The main and share entry points mount a startup view before loading dependencies. On the main entry point, Android 12 and later animate a waveform on the system splash screen. Earlier versions show the same artwork as a static drawable. Flutter continues the artwork in the system light or dark appearance while dependencies load. The ready app mounts immediately and the startup artwork fades over it. With system animations disabled, the artwork stays static and disappears as soon as the app is ready.

`loadAppBootstrap`:

1. opens the Drift database;
2. atomically imports legacy SharedPreferences data once;
3. checks ownership of [legacy recordings](cache-lifecycle.md#lifecycle) in batches after the import;
4. loads settings and provider connection state without historical transcripts;
5. supplies the initialized dependencies to the startup gate, which injects them into Riverpod and mounts the app surface.

A startup failure closes any database opened by that attempt and shows a retry action. The share startup view also supports dismissal. Orderly share shutdown drains current processing, waits for startup maintenance, closes the owned database and then finishes the native activity. Detachment requests cleanup without waiting for another native finish call.

After the app surface mounts, maintenance runs cache cleanup and removes obsolete credentials that still need cleanup. The regular app also retries the durable retained-audio deletion queue. Both entry points use the [shared quota at reservation time](cache-lifecycle.md#limits).

SharedPreferences holds local feature-tip preferences, the last suggestion and its display time. The legacy migrator also uses SharedPreferences to read the old payload, preserve rejected records when needed, and remove eligible source values after the Drift commit. See [persistence](#persistence) for the cleanup and retry behavior.

The normal entry point opens Android's Storage Access Framework through `AudioImportPickerService` and the native `AudioDocumentPicker`. The picker accepts one openable `audio/*` content URI with a temporary read grant. Android activity state retains only the pending document request code. After system recreation, the normal entry point checks once for the returned document and offers it after onboarding. An explicit confirmation starts cloud processing. A new pick supersedes an unfinished recovery, and dismissing the offer deletes the app-owned copy. The original stays with its document provider.

The document picker and native share activity copy external audio once into app cache through the same process-wide single-worker executor. Dart registers the validated copy in place. The deadline is 60 seconds from the document result or share import start. The native share activity is the media-sharing entry point and uses the first URI for `SEND_MULTIPLE`. Audio `VIEW` and share filters enter through that path, including explicit media intents forwarded from the launcher. An early `getInitialSharedPath` call waits for a completed import. Activity destruction, explicit finish, or the deadline cancels pending work. Native code owns descriptors, streams, cancellation signals and incomplete files until handoff. Late handoffs after dismissal are discarded on a best-effort basis. A separate bounded cleanup worker keeps cancellation off the main thread. An uncooperative provider can occupy the single import slot until its I/O returns.

The keyboard entry point deliberately loads only the database, settings repository, active settings, and secure credential boundary. It does not load notes or run cache cleanup. `TranscriberInputMethodService` owns a dedicated `FlutterEngine` and embeds the keyboard Flutter view in a measured 312 dp input container. Fullscreen extract mode is disabled so Android cannot expand the dictation surface over the application. Native Android code owns editor lifecycle, microphone capture, and `InputConnection`; Flutter owns the session controller and keyboard presentation. The Standard manifest removes the pill service. Flutter and Android use the same `STANDARD_EDITION` build definition for settings, tips and update selection. In Full the pill has its own engine, which Android releases after the overlay stays hidden.

Keyboard activation is optional. The setup pages share the transcription picker and describe when the selected provider receives audio. The keyboard guides users through microphone access, enabling the input method and selecting it. The pill guides users through microphone access and enabling its Android accessibility service.

## Adaptive Presentation

`AppTheme` defines spacing, reading width, text hierarchy and motion. `AppPalette` maps each saved accent to light and dark surfaces, interactive colors and contrasting foregrounds. `AppScaffold` adds a soft accent gradient to the white or black canvas. Group related settings in `SurfaceCard` and reserve backdrop blur for floating controls. High contrast removes the gradient and translucency. Floating messages are centered within the safe area and limited to 480 logical pixels. They enter and leave with a short fade and slide while retaining Material's action, swipe and timeout behavior.

Use `FadingScrollView` for vertically scrolling content and `FadeEdges` around lists and slivers. Each viewport fades only the edges with more content, including in dialogs and bottom sheets. Place fixed controls outside the fade. Keep horizontal pagers and text editing independent of these overlays.

`AppMotion` in [app_theme.dart](../lib/core/theme/app_theme.dart) defines three curves. Use `travel` for changes in size or position that start and end at rest, `enter` for short reveals and `fade` for complementary opacity changes. During route transitions the incoming page becomes available to touch and screen readers together at half opacity. Keep gesture tracking and audio feedback independent of these transition durations.

`VoiceRibbon` draws a common, illustrative waveform. The recorder and dictation keyboard drive its amplitude from microphone readings. Processing uses a repeating animation and staggered dots. `MotionLoop` stops when the subtree is inactive or the user requests reduced motion. A static hourglass replaces the moving dots in reduced-motion mode.

The main and share engines synchronize the saved accent with Android through `LauncherIconChannel`. Five allowlisted launcher aliases target a short-lived `LauncherActivity`. It opens the stable `MainActivity` task with a fresh intent and finishes. This keeps Android from closing the current screen when the running alias is disabled. Changes run serially off the UI thread, in one package-manager update on Android 13 and later. Earlier versions enable the chosen alias first. Startup reconciles the saved preference with the enabled alias. Android controls the adaptive icon mask and system theming.

At 720 logical pixels the library and settings switch to adjacent navigation and content panes. The setup rail also requires enough height and space for scaled text. Compact screens use a single column and push detail routes. Full-page navigation to settings, processing and the reader uses the shared transition in [`route_motion.dart`](../lib/ui/route_motion.dart). The library keeps import and record within reach while scrolling, and hides the floating controls during text entry. The setup header yields space to the credential editor when the software keyboard opens.

Use the shared 48 × 48 logical pixel minimum for Material controls. Circular toolbar buttons use the same visible diameter, 24 logical pixel icons and an 8 logical pixel gap between separate button surfaces. Primary pills and recording dock actions start at 54 logical pixels high. Compact keyboard actions use 48. Let text controls grow for larger type and longer labels.

### Loading and refresh

The share sheet uses the same bounds for processing, preview and result. The processing view crossfades into the reader. Both the sheet and the full-screen reader reserve the audio player during automatic summarization only when the app will keep the audio. The player stays disabled until the result supplies a path and the file check succeeds. The progress card fades out and its slot resizes to the tabs. Touching the transcript during the outgoing fade keeps it open and preserves the space above the touched paragraph until the reader opens the overview. The overview fades in as one unit. Only AI-generated titles include the AI label in the header layout.

The compact reader keeps a single transparent pinned header. Flutter clips the scrolling content at the header's lower edge using the actual overlap, including when the tabs stack at larger text sizes. A tab change reads the header offset on demand. Scrolling does not swap backgrounds or rebuild the controls.

Keep controls and headings in their final positions from the first frame. Use `ReservedSpace` for small, passive layout samples when a control or label depends on the system text size. Keep samples out of focus traversal and accessibility announcements. Let long notices grow and keep the page scrollable. Use size transitions for explicit interactions such as opening a form.

The library mounts its first page with the rows in place. Optional tips form a stack above the capture dock, outside the scrolling history. The front card slides over the card beneath it. The pager reverses its layout and indices together to keep the visual order and swipe direction aligned. A local focus scope keeps repeated arrow keys working while allowing Tab to leave the stack. The first eligible tip sets the seven-day interval. Paging keeps the selection in memory and reuses the loaded settings. Passive samples match the page width and insets to keep all tips the same height, with vertical scrolling for large text. Opening a note carries the known title into the reader while the body loads. The processing view publishes the stage list once credentials and optional cleanup have been resolved. Keyboard setup reads microphone and system keyboard status in parallel and presents the steps together. Keyboard and pill settings size the default model row to the active delivery notice and animate changes in its height. The model picker keeps its height during refresh.

## Provider Boundaries

Settings provide direct access to provider credentials, model selection and keyboard setup. Appearance, language and privacy appear inline on phones and in the General pane on tablets. Model selection shows separate speech-to-text and summary task cards with purpose, current API model, and provider. The summary switch belongs to its card. The task-specific picker shows the connected provider or a segmented switch when both are available. A checkmark identifies the selected model in the live catalog. Keyboard navigation moves focus. Activating a model by touch, Enter or Space persists its provider and identifier together and closes the picker. Browsing providers or dismissing the picker preserves the saved choice. The header refresh action, F5 and a screen-reader action reload the catalog. If the catalog fails, each affected task shows a brief status. The picker groups recovery guidance and a retry button, while an empty catalog has a distinct refresh action. Loading, errors, missing credentials, and unavailable saved models cannot be selected. The provider connections page manages the credentials shared across processing stages and keyboard dictation. The overview reads the installed version and build number through `AppVersionService` and caches the result for the application lifetime.

Opening the settings overview clears focus from an active text editor. The model picker, privacy reader and share preview use `app_bottom_sheet.dart` for route options, width, surface, drag handle, barrier and a maximum height of 92% of the viewport. A downward drag beginning at the top moves the sheet. A drag starting farther down the list only scrolls, even if it reaches the top. Short pulls snap back. Dismissal respects the same route guards as Android Back, including confirmation before discarding an unsaved shared transcript. The model list builds rows lazily within a stable viewport. A fresh catalog from a successful key check supplies both setup cards synchronously. A refresh keeps existing choices visible and disables activation until validation finishes. Share progress, errors and results use the same available sheet height. A failed save keeps the result visible for another local save attempt.

`AppSwitch` uses Flutter toggle semantics and keyboard activation. A drag moves the thumb directly. Taps and releases follow `AppMotion.travel` without overshooting, and cancellation restores the saved selection. Use `AppSwitchTile` for one focusable row with a shared label and switch.

Shared pressable controls expose localized semantic names, selected state where applicable, visible keyboard focus, and Enter/Space activation. A short scale animation acknowledges touch and keyboard activation while the control keeps its hit target. The search and credential fields share an accent-tinted outline and focused icon. High-contrast mode uses an opaque field outline. The library count uses the title baseline and Roboto lowercase height. The audio retention switch and its label form one accessible control. Shared navigation, presses, notices and sheets honor the system reduced-motion setting.

Short notices appear below the status bar and dismiss with an upward swipe. The scaffold messenger keeps action results and timeouts across navigation. Transcript and dictionary deletions use a curved undo arrow with a localized tooltip. The persistent transcript deletion notice stays with the library so it cannot block the next reader’s toolbar. Confirmation dialogs use a shared scrollable layout and stack actions when space is limited.

Setup and settings share a privacy entry that keeps the cloud disclosure visible. It opens the bundled German or English policy without a network request. The reader groups second-level headings into chapters, retains subheadings, and collects links beneath their subsections. In-document references open another chapter. Android Back returns to the previous chapter or contents, then dismisses the sheet. The explicit GitHub action and external references use the system application for HTTPS or email.

The main app and share overlay initialize the interface language from Android's primary locale. German (`de`) selects German and all other locales select English. Saved preferences, including choices imported from older versions, take precedence on subsequent launches. The keyboard and pill use the same locale rule when settings are unavailable. Audio language is independent.

First launch takes users through connecting a provider, choosing models and setting language and appearance. The compact DE/EN switch changes the interface language in place at every step. Each option retains its full language name for assistive technology. Compact connection rows reveal one credential form at a time and require at least one verified provider. Expanding a credential editor creates its controller and reads the stored key for its masked field. Collapsing clears that value and removes the field from focus, semantics and hit testing. An explicit replacement draft can be reopened while its provider card remains mounted. The help button inside the field opens instructions for the chosen provider. Successful verification collapses the first-run editor. Editors use the shared size transition and honor disabled system animations. The next screen offers connected providers and replaces disconnected selections with a connected provider. Progress requires a model from the current catalog for transcription and, when enabled, summaries. Disabled summaries require no catalog. Going back preserves credentials and model choices. Settings use the same task cards.

Provider behavior is split into small contracts:

- `TranscriptionProviderClient` uploads audio and returns a transcription.
- `SummaryProviderClient` turns transcript text into a structured summary response.
- `ModelCatalogClient` lists selectable models.
- `RemoteProviderClient` composes the three contracts for the factory.

`OpenAiClient` and `GoogleClient` implement direct REST requests with the existing `http` stack. Provider model catalogs are loaded dynamically and filtered by `ProviderModelCapabilities` because neither catalog exposes complete audio-input and text-output modality metadata. Dedicated transcription models use provider-native transcription payloads, while compatible multimodal models receive audio plus a plain-text transcription instruction. Provider-specific payloads and errors remain behind those clients. API keys are transmitted in headers and are never placed in URLs, database rows, logs, or user-visible error details.

`ProviderModelCatalog` orders each task's choices after collecting all pages. Gemini uses descending numeric major and minor versions from the model ID, base model ID or a dotted version field. OpenAI uses descending creation timestamps. Entries without usable metadata follow the ranked entries. The model ID breaks ties and remains the selection key.

OpenAI inline audio requests encode file chunks as Base64 into the JSON body with a known content length. Gemini sends audio up to and including 1 MiB inline. Larger uploads stream through the Files API. Gemini transcription Interactions omit continuation IDs, and transcription and summary requests send `store: false`. Uploaded files are separate resources. A bounded best-effort deletion attempt for a known file runs independently of reporting the processing result.

Each REST request owns an abort trigger, deadline, and bounded response subscription. A processing run shares its cancellation signal across upload, transcription, optional summary and file polling. Supported transports abort I/O, including stalled uploads and late headers. The SDK stream closes on cancellation, and subscription cleanup waits at most one second. Processing stages, catalog loading and credential checks close the clients they own in `finally`. Injected clients remain caller-owned and must support abortable requests to terminate their own I/O.

Keyboard dictation uses the separate `LiveTranscriptionClient` contract. `DictationCatalog` keeps capability hints alongside the filtered file list. `DictationPlan` combines these with documented routes. `DictationEvidence` supplies the same ordered candidates to the UI and session controller. A process-wide lease prevents concurrent checks for the same provider across Flutter engines. The controller checks the editor, model and credential again before capture and freezes the transport for reconnects. Recordings, imports and shares bypass this negotiation. OpenAI uses 24 kHz PCM and Gemini uses 16 kHz PCM. Language hints are normalized per protocol, including `de-DE` and `en-US` for Gemini. A single start operation resolves settings and credentials for the current editor before provider setup and microphone capture. Native `AudioRecord` emits mono PCM16 through an event channel. The native handoff queue holds at most 12 chunks of 4,800 bytes and stops capture on overflow. Capture and editor transitions discard queued audio from the previous session.

The live connector uses a direct TCP/TLS connection with certificate and hostname validation. A single application deadline covers DNS, TLS, WebSocket upgrade and provider setup. Cancellation closes available HTTP and socket handles and rejects late results. The connection gate holds an unfinished native TLS handshake until it settles, so another attempt cannot stack behind it. Sanitized failures distinguish authentication, quota, model access, configuration, timeout and transient disconnects.

Connected live uploads use a FIFO capped at 256 KiB of UTF-8 messages, including the in-flight write. `WebSocket.addStream` propagates transport backpressure instead of accumulating unchecked `add` calls. Each write has a five-second deadline; overflow or a stalled/failed write ends the session with a sanitized connection failure and drops queued audio. Setup, audio, and finalization use the same ordered sender. Transport completion is not provider acknowledgement.

OpenAI live transcription opens a dedicated Realtime session with `intent=transcription`. It disables server-side turn detection and commits audio at speech pauses, a bounded turn limit and stop, following the [Realtime transcription protocol](https://developers.openai.com/api/docs/guides/realtime-transcription). Live deltas remain replaceable while recording. Finalization waits up to four seconds for the manual commit acknowledgement and the final transcript for its confirmed item ID. An older or duplicate final cannot finish a newer turn.

## Processing Flow

```text
record, import, or share
  -> app-owned temporary audio or validated external reference
  -> selected transcription provider and model with supported spelling hints
  -> optional local cleanup or selected text editor
  -> optional selected summary provider and model
  -> Drift note transaction and optional staged audio promotion
  -> app-owned working-copy cleanup
```

`ProcessingPipeline` receives an immutable settings snapshot and the credentials for the active stages. Transcription, advanced cleanup, and summary providers are independent. The controller loads speech preferences from secure storage once and reads each participating provider's key once per run. A local duration probe can run alongside transcription. Native Gemini transcription requires a known duration of at most one hour before upload. The working copy remains active until both operations finish.

Cleanup precedes summarization, and a failed edit preserves the original transcription. Before requesting an automatic summary, the pipeline publishes an in-memory transcript preview with the final note ID. The controller keeps that preview separate from the result eligible for saving. New notes record provider and model origins, and legacy origin fields remain readable. The controller uses the request's settings snapshot to select upload targets and decide whether to retain audio when saving the note.

Leaving a running processing view cancels the run's local provider request or poll and prevents subsequent processing stages. Abortable transports stop local I/O and response consumption. A provider can still process a request it already accepted. The controller cleans up its owned staging and temporary files on cancellation and preserves the original external source.

Processing routes carry distinct ownership tokens. A pop requests cancellation immediately, and a result from an exiting route cannot replace the current page. The controller allows one pending replacement while the cancelled operation drains; dismissing that replacement discards its owned input. An already accepted note save completes before the replacement starts and keeps its persisted audio.

Tapping **Record** opens the recording view. Holding **Record** starts a preview that keeps the pointer in the library route. Sliding to Pause opens the paused recording view. A normal release after capture starts, including after holding **Resume**, stops capture and starts processing. Both gestures use the same local recording and processing route as tapping **Transcribe**. The phone transitions from the record button to the recording sheet. Wide tablets keep the library visible while the recording view replaces the reader pane.

Discarding a captured recording from the recording view requires confirmation. Cancelling the initial hold discards it. When native recording stops at the limit or after an interruption, the recorder hides the live indicator and resume action. The captured audio remains available to transcribe or discard. Model selection shows the configured recipients. Selecting, opening or sharing a new audio file starts processing once the processing view is visible and the app is in the foreground. Only a recovered picker result requires a separate confirmation showing the applicable recipients. A retry uses those settings again or asks for confirmation of current recipients after reopening Settings. The processing view identifies the provider and model for each stage. A new run reads the current settings. Local save retries reuse the completed result. Import and navigation failures show a localized error, and cancellation discards the app-owned working copy.

For notes without an overview, **Summarize transcript** explicitly sends the existing text to the displayed summary model. `NoteSummaryController` checks the current selection, reads only the summary credential and cancels pending requests when the reader closes. A transaction attaches the overview and its provenance to the matching saved transcript without replacing the title, recording or transcript. A local save retry reuses the result while the reader stays open. Shared previews keep the result in memory until **Save**. Neither path changes the automatic summary setting.

After successful transcription, a summary failure produces a transcript-only note with empty summary fields and a nullable `summaryError` diagnostic. Transcription failures still abort processing. Empty summary responses and Gemini token-limit truncation count as summary failures. Detail views and the share preview display a localized warning and the stored diagnostic above the full transcript. The regular flow saves the note; the share preview retains its existing explicit save/discard boundary. Audio retention and cleanup follow the same transaction rules as fully summarized notes.

## Dictation Flow

```text
active supported editor
  -> resolve cached evidence and validate any live setup before capture
  -> session-scoped AudioRecord PCM chunks
  -> stream over WebSocket or buffer PCM in memory for a WAV upload at stop
  -> keyboard uses composing text, pill inserts confirmed live segments
  -> pause releases the microphone and retains the session
  -> stop commits pending text in the same editor
  -> discard clears the keyboard composition or pending pill audio and text
  -> editor change, keyboard hide, or failure closes all session resources
```

`EditorFieldPolicy` rejects password, PIN, non-text, and no-personalized-learning editors before recording can start. `EditorSessionGate` assigns a new identifier on every editor transition and rejects late platform calls and provider events from stale sessions. The keyboard writes all finalized segments into one composing region until the user stops. Discard and editor changes clear that region when Android confirms its position. Editors that omit or delay confirmation may leave draft text in place. The service rejects a selected range, a changed input connection or a reported displacement of its composing span. It never reads surrounding text. Editor writes and visibility transitions are serialized, preventing late partials and cleanup from overwriting newer state. The session-gated backward action deletes an active selection or one code point, with a delete-key fallback for incompatible editors. Holding it repeats and accelerates until release.

The pill uses Android’s accessibility input connection to append confirmed text. The overlay checks editor metadata and keyboard visibility locally. It cannot replace a composing range or remove text already inserted.

A new session reads the shared secure speech preferences and resolves the keys for transcription and any confirmed AI editing. Live cleanup serializes confirmed turns, batches queued turns while an edit is pending, and bounds each batch to six seconds. Interim text never starts a cleanup request. After a disconnect, queued recognized text is sent to the active editor in its original form before reconnecting. Buffered dictation applies cleanup once after transcription. Both surfaces use the same controller and discard results when the editor changes or the session is cancelled.

With automatic cleanup and SMART accepted, Gemini Live sends a complete revised transcript on every finalized keyboard turn. Interim speech extends the visible draft temporarily. Each final replaces the active connection's draft, including spoken deletions. A reconnect keeps earlier confirmed text as a local prefix. No existing field content is read or sent. The append-only pill, Off mode and separate AI editing receive verbatim segments.

A bounded in-memory queue preserves the first 12 audio chunks during a reconnect. On overflow, the controller pauses capture and reports an audio gap. The user can resume after reconnection. Stopping during reconnect drains unsent frames once on the same route. A terminal connection failure can preserve the last keyboard draft only in the same editor. Discarding clears the queue. The target editor renders recognized text. The keyboard reuses recording controls and the 42-bar perceptual dBFS waveform with reduced-motion support. The top bar places the provider between the keyboard switch and backspace. The live timer sits above the recording controls. Connecting shows progress and cancellation. Live capture starts after the provider acknowledges setup. Buffered dictation opens its upload client at finalization. Both text and binary WebSocket messages are supported.

Both surfaces share an eight-minute session limit and a PCM byte budget that also applies across reconnects. The session ends after one minute paused or one minute of capture without PCM. At a limit, the controller stops capture and attempts normal finalization for the active editor. A transport interruption at that point can still allow already received text to be committed.

The WebSocket connector resolves omitted ports before the HTTP upgrade so the custom dialer and same-origin check use the same port. Live WebSocket compression is disabled. The transport reads at most 5 MiB plus 64 KiB of protocol overhead between completed messages and feeds the parser in slices of at most 16 KiB. Message payloads have a separate 5 MiB limit before JSON decoding and schema validation. The controller caps the complete session transcript at 250,000 characters and coalesces waiting composition writes while preserving serialized final commits.

## App updates

The onboarded main entry point schedules one update check after the first frame of a launcher start. The switch is available before the first check on the preferences step. Opening Updates after setup can run the first check without restarting. The check runs silently by default. A foreground notice is shown only for a newer installable release or a verified download. With automatic checks enabled, the screen reuses a successful check for five minutes in the main engine. An active transfer or pending installation takes precedence. Manual refresh bypasses the time limit. Returning from system settings rechecks access to the installer without starting another download or installation.

`UpdateController` shares a release list between the launch notice and the Updates screen. `GitHubReleases` fetches metadata and release notes together using a separate unauthenticated client. During a refresh, the previous result remains visible with transfer actions disabled. If the check fails, the controller retains the last history for reading across screen visits and offers a retry in the header. Only live state can authorize a download or installation. The release sheet renders plain text and opens only a link built from the repository and version.

After a download request, the main activity starts the private `UpdateDownloadService` with the Android data sync foreground service type. Its worker streams one APK independently of the Flutter engine. The Updates screen reads progress while visible. On return it can recover the transfer, public release details and a completed APK from `UpdateCache` even if an online check fails or is disabled. A stopped service requires an explicit resume. Only `UpdateChannel` can verify and stage an APK for Android’s confirmation dialog. See [update verification](security.md#update-verification).

## Persistence

Drift tables store singleton settings, notes, ordered key points, ordered to-dos, ordered transcript text segments, and migration markers. Transcript segments store text and order. Settings updates apply the user's change to the current row in a write transaction. The main app refreshes persisted settings on resume, and the controllers read current settings at processing boundaries. API keys remain exclusively in `FlutterSecureStorage`.

Ordinary note operations insert, restore, delete, or toggle one persisted item. Multi-statement reads compare connection-local changes and external database revisions before and after the read. A concurrent change triggers a single retry in a Drift transaction. Targeted mutations remain transactional, and each controller serializes state publication after successful commits. Whole-snapshot replacement is reserved for explicit import or test setup. Failed saves retain the finished note and audio for idempotent persistence retry without another provider call. Share commit and discard coordinate ownership so dismissing a saving preview preserves committed audio. An undoable deletion captures the current note and its children in the delete transaction. Undo restores that snapshot, and a failed restore offers a retry before retained audio is finalized.

Schema version 3 adds the nullable `notes.summary_error` column. Existing notes and legacy JSON default to no summary failure. The diagnostic survives note reloads and JSON round trips.

SharedPreferences supplies one legacy JSON string. A worker validates individual records and retains source offsets and IDs. The importer stages up to 32 notes or 512 Ki UTF-16 code units per transaction, allowing one larger note alone. Each commit advances a checkpoint in the same private database. After interruption the worker validates the source again. A matching SHA-256 digest lets the importer skip completed batches. A changed snapshot invalidates the staging tables. The publication transaction copies staged rows into the live tables and drops the staging data. After a publication failure only that final transaction needs to be retried. Staging requires additional disk space until publication succeeds. More than 512 rejected records or 512 Ki rejected code units keep the original preference instead of creating a second large copy. The import rechecks its markers in the database transaction and writes note and child rows in batches of up to 128, committing the settings, notes and import marker together. Separate cleanup markers track legacy preferences. For a mixed note list, the migration preserves rejected records in `legacy_unimported_notes_v1` before marking the source list removable. Unreadable values and wholly rejected lists stay under their original key. Failed recovery writes or source removals can retry without reimporting notes. Obsolete credential cleanup runs after startup with a separate completion marker.

History loads metadata-only batches of at most 50 entries using a cursor based on creation date and ID. The phone list and tablet sidebar append older entries while scrolling and render rows lazily. The controller publishes the first batch before loading an uncached exact total. It reuses the total for the same normalized filter and database revision, ignores stale results, and keeps the loaded entries usable if counting or loading more fails. A changed search or history revision reloads from the newest matching entry. Resume checks the revision before reloading. The share entry point loads no history.

Selected details load by primary key with ordered, note-scoped child queries. Active detail providers dispose their data with their consumers. The mutation controller retains at most eight recently changed notes. Resume checks for peer-engine edits before invalidating detail consumers. The database interceptor exposes a generic typed error and keeps driver messages and SQL arguments out of UI errors.

Phone and tablet details and the share result use a lazy `NoteReader`. With enough pane width at the current text size, the overview and transcript scroll independently side by side. Compact readers keep **Overview** and **Transcript** within reach as the reader scrolls. A newly available summary opens on **Overview** if the transcript is untouched. Once reading has started, the reader keeps the transcript open and marks **Overview** as ready. A compact notice appears when summarization fails. Tasks are interactive only in saved notes. Saved notes also expose processing metadata on demand. Long single-block transcripts can wrap across grapheme-aligned display segments. Copy and share use the original transcript text.

The audio player checks source availability asynchronously and initializes the decoder on the first play or seek action. The waveform stays vertically centered. Its elapsed section uses the active accent and the remaining section stays neutral gray in every playback state. The underlying slider accepts touch, keyboard and accessibility adjustments.

The interface and shared notes label known AI-generated titles, summaries, key points and tasks. Older summaries without established provenance display an unknown-origin label. Sharing uses a single Markdown string sent as plain text through the Android share sheet. It includes a bold title, available overview sections, numbered key points, task checkboxes and transcript paragraphs. Failed summaries, diagnostics, provider details and technical metadata stay out of the export. Copying a transcript or selection sends only the original text to the sensitive clipboard.

Schema version 4 adds the `(created_at DESC, id DESC)` history index and a `title_search` value normalized with Dart lowercase for consistent Unicode search. Upgrade normalizes existing titles in batches of 128 rows without reading transcripts. Literal `%`, `_`, and backslash search characters are escaped as data.

Schema creation, upgrades, and their version marker commit in one SQLite transaction. The version 4 step also recognizes a `title_search` column or history index left by the older non-atomic migration and finishes the backfill safely. Foreign-key enforcement is disabled before schema upgrades and enabled before normal queries on every connection, preserving child references and cascading deletion. Schema version 5 adds a durable queue for retained audio pending deletion; a deleted note's audio path enters that queue in the same transaction as the note removal.

Schema version 6 adds a history revision and an optional FTS5 trigram index over normalized titles. Triggers update the revision and index on note insertion, deletion, and title updates. When the index is available and the bounded probe finds at most 512 candidates, title search narrows the candidate set and applies the exact literal substring match. FTS5 secure deletion removes obsolete index entries.

Schema version 7 adds a nullable title provenance flag. Existing notes keep an unknown title source unless that information was already recorded in the imported legacy note.

Schema version 8 adds a nullable promotion deadline to pending audio deletions. Database opening rechecks the schema version after obtaining the writer lock so a second engine can skip work already completed by the first.

Schema version 9 indexes distinct single characters and adjacent pairs of Unicode code points in normalized titles. The primary key orders matching note IDs by timestamp and ID. Short searches page directly through the matching range and count it on demand without reading note bodies. Longer searches with more than 512 FTS candidates or without FTS use the first pair and verify the full literal against matching titles. Common pairs can still have many candidates. The upgrade processes 128 titles at a time. Triggers maintain postings on insert, update and deletion. This trades extra storage and write work for indexed lookups. Older app versions reject the newer schema.

## Audio Ownership

`ManagedAudioFile` carries explicit `external`, `temporary`, or `retained` ownership. Destructive operations validate that a path belongs to the corresponding app directory. External originals are never deleted. See [cache lifecycle](cache-lifecycle.md).


### Keyboard shutdown and history work

The Android IME and dictation pill request a Drift disconnect before destroying their Flutter engines. Teardown waits asynchronously for acknowledgement with a 2.5-second fallback. The main and share engines retain independent lifetimes.

The library requests an exact total only for the unfiltered heading. Search replaces that heading with the editor, so filtered pages use a lookahead row for navigation and retain exact counting on demand.
