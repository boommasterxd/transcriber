# Configuration

## Toolchain

The supported versions are defined by `.fvmrc`, `pubspec.yaml`, `pubspec.lock`, the Android Gradle configuration and [desktop build settings](desktop.md#development). Use the locked dependency graph and do not edit `pubspec.lock` manually.

The UI uses Flutter's official `material_ui` and `cupertino_ui` packages. Import Material widgets from `package:material_ui/material_ui.dart`; localization delegates come from their corresponding design packages and `GlobalWidgetsLocalizations` remains supplied by `flutter_localizations`.

The CI duplication check currently uses Node.js 26.x (`node-version: "26.x"` and `check-latest: true`), the current reviewed LTS baseline. Align these settings with the newest officially released LTS line in each reviewed LTS upgrade. Node.js runs repository tools. App builds use Flutter, Dart, Android Gradle or desktop CMake.

### Compatibility constraints

Use the [repository version policy](../AGENTS.md#version-policy). Check `flutter pub outdated` after every SDK or plugin upgrade. Flutter 3.50.3 pins `material_color_utilities` 0.13.0 and `flutter_test` pins `test_api` 0.7.14. Their next available versions are 0.13.1 and 0.7.16. The file selector platform interface and Windows implementation, `share_plus` and its platform interface require `cross_file` 0.3.x. Keep 0.3.5+5 until all four accept 0.4.1.

Use the latest Node 26.x LTS patch for repository tooling and local action logic. GitHub's [JavaScript action runtime](https://docs.github.com/en/actions/reference/workflows-and-actions/metadata-syntax#runs-for-javascript-actions) currently tops out at Node 24. Only the cache restore launcher needs that interface to receive the runner's cache credentials. It starts the verified Node 26 restore process. Remove this launcher once GitHub supports Node 26 natively. Linux release, beta and CodeQL jobs use `ubuntu-latest` (Ubuntu 26.04 LTS). Recheck the runner image and package requirements on each LTS transition.

### Android Gradle Compatibility

Use a full JDK 25 LTS (including `javac`), Platform Tools 37.0.3, Command-line Tools 24.0, Build Tools 37.0.0 and NDK r30 LTS (30.0.16248370). Install SDK platforms 35, 36, 37.0 and 37.2 side by side for the plugins, signing fixture and app. The root build sets the NDK and Build Tools for every Android module after plugin configuration. Compile application Java and Kotlin classes to Java 25 bytecode before Android dexing.

Compile against SDK 37.2, target API 37 and retain the API 26 device floor. Use the Android 17 emulator for instrumentation and picker recovery. Review [target behavior changes](https://developer.android.com/about/versions/17/behavior-changes-17) for keyboard accessibility, activity launches and provider connections. The remote providers do not require local network access.

Android Kotlin 2.5.0 requires a newer extractor. [CodeQL 2.27.7](https://github.com/github/codeql/blob/codeql-cli/v2.27.7/docs/codeql/reusables/supported-versions-compilers.rst) rejects compilers from 2.4.30 onward. Keep Android on 2.4.21 until the hosted extractor supports 2.5.0. Upgrade the compiler and runtime together, run `android/gradlew -p android :app:verifyAuditedAndroidDependencies --write-locks`, review the diff and repeat verification without lock writes. The separate JVM test build already uses Kotlin 2.5.0.

Refresh Android transitive dependencies through their owners. In particular, `shared_preferences_android` brings DataStore and Okio, `just_audio` selects Media3 and Robolectric supplies test cryptography providers. The app does not directly consume their newer APIs. Keep the locked graphs aligned with the upstream declarations and repeat the dependency audit on each refresh.

Flutter 3.50.3 and AGP 9.5.3 support built-in Kotlin, which the application enables explicitly with `android.builtInKotlin=true`. The settings buildscript classpath provides Kotlin 2.4.21 before AGP loads. Compiler options remain in the top-level `kotlin.compilerOptions` block. See the official [Flutter migration guide](https://docs.flutter.dev/release/breaking-changes/migrate-to-built-in-kotlin/for-app-developers) and [Android migration guide](https://developer.android.com/build/migrate-to-built-in-kotlin).

Jetifier is disabled by AGP's default: both resolved runtime graphs contain no legacy Support Library or Android Architecture artifacts, and debug/release APKs build without it. JVM-target validation uses the default strict behavior; no warning-only override is needed.

Built-in Kotlin and the Android DSL are configured independently. `android.newDsl=false` matches Flutter 3.50.3's compatibility migration and keeps ordinary Flutter builds from rewriting the checked-in Gradle properties. Keep the setting until the pinned Flutter release and native plugins support the public DSL together. Adopt AGP 10 after its stable release and after verifying that combination with the released toolchain. See the [Flutter 3.50.3 migration](https://github.com/flutter/flutter/blob/3.50.3/packages/flutter_tools/lib/src/android/migrations/disable_new_dsl_migration.dart) and the [AGP roadmap](https://developer.android.com/build/releases/gradle-plugin-roadmap).

## Provider Defaults

Transcription, summarization and optional AI editing can use different providers and models. The [provider catalog](../lib/data/catalog/remote_catalog.dart) defines the defaults for each task. New installs start with Google Gemini for speech and summaries. Upgrades preserve saved choices.

The Android keyboard and the Android and desktop pills use the same speech selection as recordings and imports. The [dictation plan](../lib/data/catalog/dictation_plan.dart) combines the [built-in routes](../lib/data/catalog/dictation_mode.dart) with observed support. Built-in routes work without refreshing the catalog.

| Supported route | When audio is sent | Mono PCM16 |
|---|---|---|
| OpenAI continuous | Live, with manual turns on the original model after an explicit protocol refusal | 24 kHz |
| OpenAI manual turns | Live, with explicit phrase boundaries | 24 kHz |
| Google Gemini continuous | Live, using a compatible streaming endpoint | 16 kHz |
| File only | One in-memory WAV upload after stop or expiry | 16 kHz |

The shared picker requires file transcription for recordings and imports. Live-only endpoints stay out of it. [Gemini models](https://aistudio.google.com/api-reference/models) may advertise `bidiGenerateContent`, a base ID and a version. The app considers exact listed siblings across pages and unambiguous aliases with matching base and version. [OpenAI models](https://developers.openai.com/api/reference/resources/models/methods/list) provide IDs and creation metadata without a transcription capability matrix. The app matches distinct live or realtime tokens against a listed speech model, preserving generation and snapshot suffixes. It never constructs a new remote ID or chooses a different provider. A new endpoint, codec, unrecognizable model family or transcript event format may need an app update.

At dictation start the app can refresh a missing catalog and negotiate an unknown candidate before opening the microphone. The setup contains no audio, personal text or vocabulary. A successful neutral session is reused unless the actual session needs dictionary hints. The provider may meter connections. No test inference runs. Only an explicit protocol refusal allows another route. An explicit delay rejection can retry the same model without the delay hint. A SMART refusal rules out that live route. The next eligible route must preserve the requested correction mode. Ambiguous access, billing, quota, timeout and network errors stop setup without storing a negative result.

Once a route works, later dictations with the same configuration open the actual session directly, including any dictionary hints. No daily model lookup or extra setup is needed. The model picker can still fetch a current listing. A changed endpoint or revision, a different key or eviction from the [bounded local cache](security.md#credentials) can require a new check.

If a previously working alias returns `model_not_found`, refresh the model list in the picker. This error can also indicate restricted access, so the app preserves the previous result until it receives updated model information or an explicit refusal.

[OpenAI Realtime](https://developers.openai.com/api/docs/guides/realtime-transcription) uses transcription sessions, manual commits and per-item deltas. A prompt can guide spelling and style on supported models but cannot guarantee edits. [The Gemini streaming API](https://aistudio.google.com/docs/live-api/live-transcribe) distinguishes interim drafts, verbatim turns and cumulative SMART revisions. Setup, partials, pre-commit updates, confirmed text and changes to prior wording are separate observations. Only actual dictation can establish the latter four. A connection alone cannot prove the timing or quality of model corrections.

The UI prefers a usable Gemini `displayName` from a loaded catalog. Without a catalog, including in the keyboard engine, readable names are derived locally. OpenAI returns no display label. Model names occupy one line. Long-press a picker name to see the full name and exact ID. File model IDs stay unchanged in storage and file requests.

A model picker loads the catalog for a connected provider on demand. One shared load per provider and credential revision builds compact transcription and summary lists. Gemini classifies each fetched page in turn. A successful snapshot is fresh for five minutes and can stay cached until 15 minutes after loading if the picker closes. Opening the picker revalidates stale data and retries errors. Explicit refresh reloads the shared catalog, and credential changes invalidate it. Picker entries come from eligible API results. A saved model absent from those results is shown as unavailable.

The [OpenAI model-list API](https://developers.openai.com/api/reference/resources/models/methods/list) exposes identifiers but no task, modality, or endpoint capabilities. Purpose filtering therefore uses token-based naming rules rather than fixed model versions. Dedicated transcription models use the Audio Transcriptions API. General audio models use Chat Completions with inline WAV or MP3 audio. The app streams Base64 encoding into the JSON body and limits input to 20 MiB. Summary selection excludes audio, image, live, embedding, moderation, and other specialized or incompatible roles.

The [Gemini model-list API](https://ai.google.dev/api/models?hl=en) supplies names, descriptions, and supported generation methods, with incomplete modality and purpose metadata. The app requests up to ten pages and rejects invalid or repeated page tokens. Dedicated Transcribe models use the Interactions API. Audio up to and including 1 MiB is sent inline. Larger files stream through the Files API before the interaction. Auto and AI editing request `smart` mode. Only Off requests `verbatim`. Neither timestamps nor speaker diarization are requested. General models must advertise `generateContent`, and their identifiers, display names, and descriptions are checked for specialist roles. Image generation, TTS, embeddings, live audio, robotics, and other recognized incompatible roles are excluded from both selectors. Native transcription models are excluded from summary selection, and text-only models are excluded from transcription selection.

Gemini also excludes managed-agent and harness roles, Deep Research, and computer/browser-use specialists from both tasks. [Antigravity](https://ai.google.dev/gemini-api/docs/antigravity-agent) and [Deep Research](https://ai.google.dev/gemini-api/docs/deep-research) use agent workflows, while [Computer Use](https://ai.google.dev/gemini-api/docs/computer-use) requires an execution loop that the application does not implement. Role checks use identifiers, display names, and explicit purpose descriptions; general models mentioning research or agentic capabilities remain eligible. Recognizable saved specialist IDs are rejected before any provider request.

The purpose heuristics live in `ProviderModelCapabilities`. File and summary pickers consider new versions automatically. Live eligibility is evaluated separately for dictation. Names and descriptions are hints, not capability guarantees. An unusually named new specialist may be misclassified, and filtering does not prove endpoint compatibility, quota, billing, or successful inference access. No inference probes or external capability catalogs run during model selection. Clients reject unsafe identifiers and recognizable incompatible saved model roles before provider requests. OpenAI diarization transcription requests include `chunking_strategy=auto` to support audio longer than 30 seconds without requesting speaker metadata.

When updating these rules, check the official [Gemini model catalog](https://ai.google.dev/gemini-api/docs/models), [Gemini audio guide](https://ai.google.dev/gemini-api/docs/audio), [OpenAI endpoint support](https://developers.openai.com/api/docs/guides/your-data), [OpenAI audio chat guide](https://developers.openai.com/api/docs/guides/audio-chat-completions), and [OpenAI transcription reference](https://developers.openai.com/api/reference/resources/audio/subresources/transcriptions/methods/create). Match the application's request format as well as the model's input and output modalities.

Fine-tuned OpenAI summary models use the documented `ft:<base-model>:<organization>:<suffix>:<identifier>` form, including an empty optional suffix. The full ID is validated and passed unchanged to Chat Completions; purpose filtering examines only the base model, so user-assigned names do not accidentally trigger specialist exclusions. See the [supervised fine-tuning guide](https://developers.openai.com/api/docs/guides/supervised-fine-tuning#try-using-your-fine-tuned-model).

## Processing speed

The default sends no service tier override. A faster choice is stored with speech preferences for one exact task, provider and model ID. Changing the model does not transfer a paid choice. Returning to a model restores its own choice. Changing the speed for another model leaves that choice intact. AI editing also uses its own choice during dictation. Manual summaries follow the summary setting.

The [capability table](../lib/data/models/processing_speed.dart) matches exact IDs against [OpenAI Fast pricing](https://developers.openai.com/api/docs/pricing?latest-pricing=fast), [OpenAI Ultrafast](https://developers.openai.com/api/docs/guides/ultrafast-mode) and Gemini Priority for [generation](https://ai.google.dev/gemini-api/docs/generate-content/priority-inference) and [interactions](https://ai.google.dev/gemini-api/docs/priority-inference). Review both the model and endpoint before extending it. New IDs default to Standard. Catalog visibility does not guarantee account access or latency.

OpenAI text requests use `fast` on Chat Completions or `ultrafast` on Responses with `store: false`. Supported Gemini text and audio interactions request `priority`. File transfer, dedicated speech endpoints and live audio sockets keep their original behavior. The app does not retry rejected requests at a different tier.

## Dictionary and cleanup

The app loads `speech_preferences_v1` from secure storage at the start of each processing or dictation session. It contains at most 200 spelling hints of 48 UTF-16 code units each, two cleanup modes and one approved cleanup provider and model. **Auto** is the default for both recordings (including imports and shares) and dictation (keyboard and pill). A missing cleanup choice uses **Auto**. Saved choices, including **Off**, take precedence.

On new setups, live recording starts automatically with supported models. Setup and model selection show when audio is sent. Neither screen offers a live switch. Older model-specific choices remain scoped to that model. An earlier opt-out or a missing live recording value on an existing installation keeps streaming off.

[Text formatting](using-transcriber.md#format-transcripts-and-dictation) is shared by recordings, imports, shares and dictation. A missing or unknown `format` selects **Default**. The other values are `structured` and `markdown`. Changing this value leaves the cleanup modes, editor approval and existing live restrictions intact. Compatible speech models receive the style in their existing prompt. With AI editing, only the editor receives it. Dedicated Gemini speech endpoints keep their existing configuration. Local formatting also works without model instructions.

- [OpenAI speech endpoints](https://developers.openai.com/api/docs/guides/speech-to-text) accept different hint formats. Keyword-based routes use repeated `keywords[]` fields for files and a `keywords` array in realtime. [Prompt-based routes](../lib/services/remote/transcription_prompt.dart) can limit hints to 220 UTF-8 bytes. Speaker identification can exclude prompts.
- Dedicated Gemini speech endpoints use `custom_vocabulary` for [files](https://aistudio.google.com/docs/transcribe) and `customVocabulary` for [streaming](https://aistudio.google.com/docs/live-api/live-transcribe). General audio models receive spelling hints in the transcription instruction.
- **Off** skips cleanup. The model may still add punctuation or omit words. Your formatting choice still applies.
- [**Auto**](using-transcriber.md#choose-how-to-clean-up-speech) makes no separate editing request. Supported OpenAI transcription models receive a style hint. General Gemini and OpenAI audio chat models receive instructions with the audio. Models without cleanup support keep their normal output. Transcriber does not filter filler words locally.
- On Gemini routes with selectable recognition modes, **Auto** and **AI editing** use `SMART` across the Android keyboard, both pills, app recordings, imported and shared audio. Only **Off** uses `VERBATIM`. Live SMART finals replace the active draft, including earlier spoken corrections.
- **AI editing** additionally sends confirmed text to the selected editor. Dictation with cumulative revisions waits for the last confirmed draft at stop. Other live models can send confirmed phrases in batches. Long inputs can require multiple requests. It initially offers the editing default for the transcription provider. The app preserves any previously confirmed editing model. Changing the summary model does not change the editor. All channels with AI editing enabled share one editing model. The picker uses the same connected providers and text catalog as summaries. Legacy approvals remain restricted to their original transcription provider. If the selected provider has no key, the app keeps the original transcript instead of switching providers.

## Personal API Keys

OpenAI and Gemini keys are independent. Open **Settings > Providers & API keys**, then expand a provider row to add, validate, replace, retest, or remove its key. Each provider has one credential editor shared by transcription, summary, and keyboard dictation. Validation occurs before a replacement is persisted, so a failed replacement does not destroy a working key.

Keys use `FlutterSecureStorage` names `api_key_openai` and `api_key_google`. They must never be placed in source files, environment files committed to Git, Drift, SharedPreferences, screenshots, logs, tests, or issue reports.

Live WebSocket authentication also uses request headers. Long-lived keys are not included in WebSocket URLs. The live client keeps the selected key only for the active session and releases its configuration when the session closes.

See [provider key setup](provider-setup.md) for provider-specific instructions.

## Provider Brand Assets

Provider marks are bundled locally and are never loaded from a remote host at runtime. The OpenAI mark comes from the verified [OpenAI GitHub organization](https://github.com/openai) and follows the [OpenAI brand guidelines](https://openai.com/brand/). The Gemini app mark comes from the official [Google Gemini Play listing](https://play.google.com/store/apps/details?id=com.google.android.apps.bard) and is used in line with the [Google Brand Resource Center](https://about.google/brand-resource-center/). Keep proportions, clear space, and colors unchanged when updating these assets.

## Persistence

Drift with SQLite is the active persistence layer. Local tip preferences use `home.feature_tips.v1`. The pill position uses the private Android preferences file `dictation_pill`. SharedPreferences supplies legacy `app_settings` and `notes` values for one-time migration. The `shared_preferences_v1` marker prevents repeated imports. For a mixed note list within the recovery limits, the app saves rejected records in the private SQLite table `note_import_recovery` under `legacy_unimported_notes_v1` before removing the original list. Recovery records remain in app storage for authorized inspection. See [persistence architecture](architecture.md#persistence).

Desktop preferences use the local key `desktop.actions.v1` for two optional shortcuts, idle visibility, background behavior and clipboard fallback. New setups propose Ctrl+Shift+D for dictation and keep running on close. The show/hide shortcut is initially empty. Existing installations retain their choices. The separate Wayland paste permission starts off. A supported desktop can issue a restoration token for later paste sessions. The operating system can store its own shortcut grants. API keys stay in the platform secure store. All platforms bundle Geist Sans (400, 500, 600 and 700) from the upstream `geist` 1.10.0 package under the [SIL Open Font License](../assets/fonts/geist/LICENSE.txt).

On Linux, [Start in the background at login](desktop.md#start-at-login) is stored separately as `$XDG_CONFIG_HOME/autostart/com.transcriber.app.desktop`. With the default configuration directory this is `~/.config/autostart/com.transcriber.app.desktop`. Setup reads the entry, proposes starting at login and applies the selection only after **Done**. Settings read and change the entry directly. An entry pointing to another installation requires an explicit update.

The database file contains transcript content and may contain personal information. API keys are explicitly excluded.

Transcript segments preserve text and ordering only. Provider timestamps are neither requested nor persisted, and legacy timestamp values are discarded during database migration without changing the transcript text.

## Release checks

**Settings → Updates** lists releases on Android, Windows and Linux. The history is available even when a release has no compatible installer. On desktop, the download button identifies the detected package format or links to GitHub if no matching download is available. See [desktop packages and checksums](desktop.md#installation).

New setups enable `updates.check_on_launch` in private preferences. An existing desktop profile without an explicit value keeps automatic checks off. This setting covers launcher starts and opening Updates. The latter reuses successful results for five minutes.

The app requests up to 30 releases from [the public GitHub API](https://api.github.com/repos/boommasterxd/transcriber/releases?per_page=30) and lists every stable version in that response, newest version first. Scrolling builds rows as needed without another network request. **All releases** opens the full history on GitHub. The in-app release notes come from the GitHub release body. The sheet displays up to 8,192 UTF-16 code units and 100 entries. The app can restore a local download even when automatic checks are off.

Tags must be numeric `vMAJOR.MINOR.PATCH` releases. Drafts and prereleases are ignored. Each release needs Standard (`transcriber-<version>-standard-android.apk`, `SHA256SUMS-standard`) and Full (`transcriber-<version>-android.apk`, `SHA256SUMS`). The updater selects only its own pair. Debug builds and preview packages cannot export an official update. See [update verification](security.md#update-verification).

## Audio Formats and Limits

In-app recording uses mono 16 kHz PCM16 WAV. Android native capture and the desktop streaming writer check the selected batch model's configured upload budget before each write, independent of Flutter timers. It reserves the 44-byte WAV header and rounds the recording budget down to complete seconds. The limit is 3,276 seconds for Gemini, 781 seconds for OpenAI Audio Transcriptions, and 655 seconds for OpenAI inline audio. The UI shows the limit and retains the finished file for explicit processing or discard. Paused time adds no audio.

Imported and shared files accept FLAC, MP3, MP4, MPEG, MPGA, M4A, OGG/Opus, WAV, and WebM. Shared Opus files keep their original bytes and extension. Gemini receives `audio/opus`. OpenAI's transcription endpoint receives the same bytes with the supported OGG filename and MIME metadata. No FFmpeg conversion is performed.

The application applies separate import and transcription limits. One MiB is 1,048,576 bytes. Empty audio files are rejected.

| Boundary | Maximum audio file size | Applies to |
|---|---:|---|
| Import, desktop open and Android share/open-file input | 100 MiB (104,857,600 bytes) | The app-owned working copy, before provider-specific validation. |
| Gemini batch transcription | 100 MiB (104,857,600 bytes) | Up to 4 MiB after any lossless compression goes directly into the transcription request. Larger inputs use Gemini Files. |
| OpenAI file transcription | 25 MB (25,000,000 bytes) | The [file sent to OpenAI](https://developers.openai.com/api/docs/guides/speech-to-text) after any lossless compression. |
| OpenAI inline audio | 20 MiB (20,971,520 bytes) | Chat Completions audio input. |

An imported or shared WAV over 25 MB can fit OpenAI file transcription if [lossless compression](../lib/services/audio/lossless_wave.dart) brings it within the limit. The recording timer still uses the uncompressed WAV size because the final compression ratio depends on the audio.

For dedicated Gemini speech endpoints, the app also requires a known positive audio duration of at most one hour before uploading. Provider acceptance can still depend on format, model access, and quota. Recording and provider validation share the [upload byte caps](../lib/services/remote/remote_audio_limits.dart). [AudioCacheManager](../lib/services/storage/audio_cache_manager.dart) validates imports.

Temporary imports, shares and recordings share a 512 MiB reservation budget and are eligible for expiration after 24 hours when unprotected. See the [audio lifecycle](cache-lifecycle.md#limits) for leases, eviction and retention staging.

Keyboard and pill dictation use memory only. Buffered PCM is limited to 15,360,000 bytes, plus a 44-byte WAV header on upload. Both providers allow eight minutes of active dictation and the corresponding PCM byte budget at the selected sample rate. Manual pauses have no app timeout. Automatic pauses after an audio gap and active capture without PCM still time out after one minute. The reconnect queue is bounded and cleared when the session ends.
