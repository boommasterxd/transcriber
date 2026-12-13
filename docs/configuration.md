# Configuration

## Toolchain

The supported versions are defined by `.fvmrc`, `pubspec.yaml`, `pubspec.lock`, and the Android Gradle configuration. Use the locked dependency graph and do not edit `pubspec.lock` manually.

The UI uses Flutter's official `material_ui` and `cupertino_ui` packages. Import Material widgets from `package:material_ui/material_ui.dart`; localization delegates come from their corresponding design packages and `GlobalWidgetsLocalizations` remains supplied by `flutter_localizations`.

The CI duplication check currently uses Node.js 26.x (`node-version: "26.x"` and `check-latest: true`), the current reviewed LTS baseline. Align these settings with the newest officially released LTS line in each reviewed LTS upgrade. Node.js is tooling only; the application toolchain remains Flutter, Dart, and Android Gradle.

### Android Gradle Compatibility

Flutter 3.50.1 and AGP 9.5.2 support built-in Kotlin, which the application enables explicitly with `android.builtInKotlin=true`. The settings buildscript classpath provides Kotlin 2.4.21 before AGP loads. Compiler options remain in the top-level `kotlin.compilerOptions` block. See the official [Flutter migration guide](https://docs.flutter.dev/release/breaking-changes/migrate-to-built-in-kotlin/for-app-developers) and [Android migration guide](https://developer.android.com/build/migrate-to-built-in-kotlin).

Jetifier is disabled by AGP's default: both resolved runtime graphs contain no legacy Support Library or Android Architecture artifacts, and debug/release APKs build without it. JVM-target validation uses the default strict behavior; no warning-only override is needed.

Built-in Kotlin and the Android DSL are configured independently. `android.newDsl=false` matches Flutter 3.50.1's compatibility migration and keeps ordinary Flutter builds from rewriting the checked-in Gradle properties. Keep the setting until the pinned Flutter release and native plugins support the public DSL together. Adopt AGP 10 after its stable release and after verifying that combination with the released toolchain. See the [Flutter 3.50.1 migration](https://github.com/flutter/flutter/blob/3.50.1/packages/flutter_tools/lib/src/android/migrations/disable_new_dsl_migration.dart) and the [AGP roadmap](https://developer.android.com/build/releases/gradle-plugin-roadmap).

## Provider Defaults

Transcription and summarization are independent settings.

New installations default to Google Gemini for both stages. Saved provider and model choices take precedence over the catalog defaults.

| Stage | OpenAI default | Google Gemini default |
|---|---|---|
| Transcription | `gpt-transcribe` | `gemini-transcribe-1` |
| Summary | `gpt-6-luna` | `gemini-4-hydrogen` |

The dictation keyboard and pill resolve the saved transcription selection on each new session. The setup page shows the resolved model and when audio is transferred.

| Transcription selection | Dictation model | Transfer and PCM input |
|---|---|---|
| OpenAI `gpt-transcribe` | `gpt-live-transcribe` | Live, mono PCM16 at 24 kHz |
| Supported OpenAI Realtime transcription models | Selected model | Live, mono PCM16 at 24 kHz |
| `gemini-transcribe-live-1` or `gemini-3.5-transcribe-live` | Selected model | Live, mono PCM16 at 16 kHz |
| Other supported transcription models | Selected model | WAV at stop, mono PCM16 at 16 kHz |

An active dictation keeps its original configuration across reconnects. Automatic language detection omits the language hint. OpenAI and file transcription receive `de` or `en`; Gemini Live receives `de-DE` or `en-US`. Gemini Live uses [Verbatim mode](https://aistudio.google.com/docs/live-api/live-transcribe#interim-transcriptions) to append each finalized speech segment once.

Dictation reads the dictionary and cleanup settings at session start. Supported OpenAI Realtime models receive spelling hints as [keywords or prompt context](https://developers.openai.com/api/docs/guides/realtime-transcription#add-transcription-context). Gemini Live receives [custom vocabulary](https://aistudio.google.com/docs/live-api/live-transcribe#custom-vocabulary-biasing). Buffered models use the same request formats for spelling hints as file transcription.

A model picker loads the catalog for a connected provider on demand. One shared load per provider and credential revision builds compact transcription and summary lists. Gemini classifies each fetched page in turn. A successful snapshot is fresh for five minutes and can stay cached until 15 minutes after loading if the picker closes. Opening the picker revalidates stale data and retries errors. Explicit refresh reloads the shared catalog, and credential changes invalidate it. Picker entries come from eligible API results. A saved model absent from those results is shown as unavailable.

The [OpenAI model-list API](https://developers.openai.com/api/reference/resources/models/methods/list) exposes identifiers but no task, modality, or endpoint capabilities. Purpose filtering therefore uses token-based naming rules rather than fixed model versions. Dedicated transcription models use the Audio Transcriptions API. General audio models use Chat Completions with inline WAV or MP3 audio. The app streams Base64 encoding into the JSON body and limits input to 20 MiB. Summary selection excludes audio, image, live, embedding, moderation, and other specialized or incompatible roles.

The [Gemini model-list API](https://ai.google.dev/api/models?hl=en) supplies names, descriptions, and supported generation methods, with incomplete modality and purpose metadata. The app requests up to ten pages and rejects invalid or repeated page tokens. Dedicated Transcribe models use `smart` transcription mode by default. This produces readable text without requesting timestamps or speaker diarization. General models must advertise `generateContent`, and their identifiers, display names, and descriptions are checked for specialist roles. Image generation, TTS, embeddings, live audio, robotics, and other recognized incompatible roles are excluded from both selectors. Native transcription models are excluded from summary selection, and text-only models are excluded from transcription selection.

Gemini also excludes managed-agent and harness roles, Deep Research, and computer/browser-use specialists from both tasks. [Antigravity](https://ai.google.dev/gemini-api/docs/antigravity-agent) and [Deep Research](https://ai.google.dev/gemini-api/docs/deep-research) use agent workflows, while [Computer Use](https://ai.google.dev/gemini-api/docs/computer-use) requires an execution loop that the application does not implement. Role checks use identifiers, display names, and explicit purpose descriptions; general models mentioning research or agentic capabilities remain eligible. Recognizable saved specialist IDs are rejected before any provider request.

The purpose heuristics live in `ProviderModelCapabilities`. There are no positive lists of model versions: new versions returned by the API are considered automatically. Names and descriptions are hints, not capability guarantees. An unusually named new specialist may be misclassified, and filtering does not prove endpoint compatibility, quota, billing, or successful inference access. No inference probes or external capability catalogs run during model selection. Clients reject unsafe identifiers and recognizable incompatible saved model roles before provider requests. OpenAI diarization transcription requests include `chunking_strategy=auto` to support audio longer than 30 seconds without requesting speaker metadata.

When updating these rules, check the official [Gemini model catalog](https://ai.google.dev/gemini-api/docs/models), [Gemini audio guide](https://ai.google.dev/gemini-api/docs/audio), [OpenAI endpoint support](https://developers.openai.com/api/docs/guides/your-data), [OpenAI audio chat guide](https://developers.openai.com/api/docs/guides/audio-chat-completions), and [OpenAI transcription reference](https://developers.openai.com/api/reference/resources/audio/subresources/transcriptions/methods/create). Match the application's request format as well as the model's input and output modalities.

Fine-tuned OpenAI summary models use the documented `ft:<base-model>:<organization>:<suffix>:<identifier>` form, including an empty optional suffix. The full ID is validated and passed unchanged to Chat Completions; purpose filtering examines only the base model, so user-assigned names do not accidentally trigger specialist exclusions. See the [supervised fine-tuning guide](https://developers.openai.com/api/docs/guides/supervised-fine-tuning#try-using-your-fine-tuned-model).

## Completed audio and text requests

Gemini sends files of at most 1 MiB inline to Interactions, streaming their Base64 encoding. Larger files use a resumable Files upload with best-effort deletion, up to the 100 MiB provider limit. Inline payloads avoid creating a remote Files resource and skip the upload and polling requests. The [Gemini audio guide](https://aistudio.google.com/docs/audio#inline-audio) describes the inline format.

The processing services read optional speech preferences from the secure storage key `speech_preferences_v1`. Standard speed omits the service tier override. A configured paid tier applies only to its exact task, provider, and model ID. OpenAI sends Fast on Chat Completions and Ultrafast on Responses. Gemini sends Priority on supported Interactions or text generation calls. The [capability table](../lib/data/models/processing_speed.dart) follows [OpenAI Fast](https://developers.openai.com/api/docs/guides/fast-mode), [OpenAI Ultrafast](https://developers.openai.com/api/docs/guides/ultrafast-mode), and [Gemini Priority](https://aistudio.google.com/docs/priority-inference). The app does not retry failed inference at another tier.

Optional dictionary entries accompany the audio request to its selected provider. The default dictionary is empty. GPT Transcribe takes repeated `keywords[]` parts and sends a language hint as `languages[]`. Gemini Transcribe takes `custom_vocabulary`. Compatible older OpenAI transcription models and general multimodal models receive spelling hints as part of their prompts. See the [OpenAI speech-to-text guide](https://developers.openai.com/api/docs/guides/speech-to-text) and [Gemini transcription guide](https://aistudio.google.com/docs/transcribe).

Manage spelling hints and cleanup in **Settings → Text & dictionary**. The app stores the dictionary, cleanup choice, and speed settings together in secure storage. It accepts up to 200 unique spellings of up to 48 UTF-16 code units each. A new processing run uses one snapshot of these options. Recovered picker results use the snapshot shown at confirmation.

Recording cleanup defaults to Off. Auto removes filler words and adjusts punctuation locally. General multimodal models also receive a cleaner transcription prompt in Auto. Advanced requires confirmation before it sends the recognized text and dictionary to the selected cleanup provider. Choose the independent cleanup model and its speed in **Model selection** while Advanced is active. When the editor is unavailable or editing fails, processing keeps the transcript and can still summarize it.

The keyboard and pill default to Auto and share a mode setting. Both groups share the selected cleanup model and its speed when Advanced is enabled. Live audio retains its normal streaming behavior and the cleanup speed applies to the separate text request. With a missing cleanup key or a failed edit, the original recognized text remains available.

## Personal API Keys

OpenAI and Gemini keys are independent. Open **Settings > Providers & API keys**, then expand a provider row to add, validate, replace, retest, or remove its key. Each provider has one credential editor shared by transcription, summary, and keyboard dictation. Validation occurs before a replacement is persisted, so a failed replacement does not destroy a working key.

Keys use `FlutterSecureStorage` names `api_key_openai` and `api_key_google`. They must never be placed in source files, environment files committed to Git, Drift, SharedPreferences, screenshots, logs, tests, or issue reports.

Live WebSocket authentication also uses request headers. Long-lived keys are not included in WebSocket URLs. The live client keeps the selected key only for the active session and releases its configuration when the session closes.

See [provider key setup](provider-setup.md) for provider-specific instructions.

## Provider Brand Assets

Provider marks are bundled locally and are never loaded from a remote host at runtime. The OpenAI mark comes from the verified [OpenAI GitHub organization](https://github.com/openai) and follows the [OpenAI brand guidelines](https://openai.com/brand/). The Gemini app mark comes from the official [Google Gemini Play listing](https://play.google.com/store/apps/details?id=com.google.android.apps.bard) and is used in line with the [Google Brand Resource Center](https://about.google/brand-resource-center/). Keep proportions, clear space, and colors unchanged when updating these assets.

## Persistence

Feature-tip preferences and the weekly rotation state are stored locally under `home.feature_tips.v1` in SharedPreferences.

Drift with SQLite is the active persistence layer. SharedPreferences supplies legacy `app_settings` and `notes` values for one-time migration. The `shared_preferences_v1` marker prevents repeated imports. For a mixed note list, the app stores rejected records in a private JSON array under `legacy_unimported_notes_v1` before removing the original list. Recovery records remain in app storage for authorized inspection. See [persistence architecture](architecture.md#persistence).

The database file contains transcript content and may contain personal information. API keys are explicitly excluded.

Transcript segments preserve text and ordering only. Provider timestamps are neither requested nor persisted, and legacy timestamp values are discarded during database migration without changing the transcript text.

## Release checks

`updates.check_on_launch` in private preferences defaults to enabled. The main app reads the 30 most recent releases from [the public GitHub API](https://api.github.com/repos/boommasterxd/transcriber/releases?per_page=30) and shows up to five stable versions plus a link to the full history. The in-app release notes come from the GitHub release body. The sheet displays up to 8,192 UTF-16 code units and 100 entries. The app can restore a local download even when automatic checks are off.

Tags must be numeric `vMAJOR.MINOR.PATCH` releases. Drafts and prereleases are ignored. Each installable release needs `transcriber-<version>-android.apk` and `SHA256SUMS`. Debug builds and preview packages cannot install an official update. See [update verification](security.md#update-verification).

## Audio Formats and Limits

In-app recording uses mono 16 kHz PCM16 WAV. Native capture checks the selected batch model's configured upload budget before each write, independent of Flutter timers. It reserves the 44-byte WAV header and rounds the recording budget down to complete seconds. The limit is 3,276 seconds for Gemini, 781 seconds for OpenAI Audio Transcriptions, and 655 seconds for OpenAI inline audio. The UI shows the limit and retains the finished file for explicit processing or discard. Paused time adds no audio.

Imported and shared files accept FLAC, MP3, MP4, MPEG, MPGA, M4A, OGG/Opus, WAV, and WebM. WhatsApp Opus files keep their original bytes and extension. Gemini receives `audio/opus`; OpenAI's transcription endpoint receives the same bytes with the supported OGG filename and MIME metadata. No FFmpeg conversion is performed.

The application applies separate import and transcription limits. One MiB is 1,048,576 bytes. Empty audio files are rejected.

| Boundary | Maximum audio file size | Applies to |
|---|---:|---|
| Android file selection and share/open-file input | 100 MiB (104,857,600 bytes) | The app-owned working copy, before provider-specific validation. |
| General audio validation | 250 MiB (262,144,000 bytes) | Validation of audio files and retention of managed copies. |
| Gemini batch transcription | 100 MiB (104,857,600 bytes) | Gemini Files uploads. |
| OpenAI file transcription | 25 MB (25,000,000 bytes) | OpenAI Audio Transcriptions requests. |
| OpenAI inline audio | 20 MiB (20,971,520 bytes) | Chat Completions audio input. |

A file can pass import validation and still exceed the selected endpoint's limits. For native Gemini Transcribe models, the app also requires a known positive audio duration of at most one hour before uploading. Provider acceptance can still depend on format, model access, and quota. The [upload byte caps](../lib/services/remote/remote_audio_limits.dart) are shared by recording and provider validation. Import validation belongs to [AudioCacheManager](../lib/services/storage/audio_cache_manager.dart).

Temporary imports, shares and recordings share a 512 MiB reservation budget and are eligible for expiration after 24 hours when unprotected. See the [audio lifecycle](cache-lifecycle.md#limits) for leases, eviction and retention staging.

Keyboard dictation streams native capture from memory. Both providers use an eight-minute session limit and a PCM byte budget for eight minutes at the selected sample rate. The session also ends after one minute paused or one minute without PCM during capture. The reconnect queue is bounded and cleared when the session ends.
