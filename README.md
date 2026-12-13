<p align="center">
  <img src="assets/images/launcher/blue.png" width="92" alt="">
</p>

<h1 align="center">Transcriber</h1>

<p align="center">
  <strong>Read a voice message. Dictate your reply.</strong><br>
  Share audio straight to Transcriber or speak into the app you’re already using.
</p>

<p align="center">
  <a href="https://github.com/boommasterxd/transcriber/releases/latest"><strong>Download the Android APK</strong></a> ·
  <a href="#get-started">Get started</a> ·
  <a href="docs/using-transcriber.md">User guide</a> ·
  <a href="#development">Build from source</a>
</p>

<p align="center">
  <strong>Android 8.0+</strong> · ARM64 · English &amp; German · <a href="LICENSE">MIT license</a>
</p>

<p align="center">
  <img src="docs/assets/home.png" width="31%" alt="Searchable transcript library grouped by date">
  <img src="docs/assets/detail.png" width="31%" alt="Voice note in dark mode with audio playback, summary and checkable tasks">
  <img src="docs/assets/record.png" width="31%" alt="Recording with a live waveform and pause and transcribe controls">
</p>

## What you can do

| Feature | How it works |
| --- | --- |
| **[Dictation keyboard](#dictate-where-you-type)** | Speak directly into a chat, email or note. Pause, resume or switch back to typing. |
| **[Direct audio sharing](#share-a-voice-message)** | Choose **Share → Transcriber** in WhatsApp or another app. Transcription starts immediately. Saving is optional. |
| **Recording and import** | Record an interview or import an existing file. Replay saved audio and drag across the waveform to find a passage. |
| **Summaries and tasks** | Skim the key points, check off follow-ups and switch to the full transcript for more context. |
| **[Tablet view](#your-library-and-note-side-by-side)** | Browse the library on the left while reading or listening on the right. |
| **[Personalization](#make-it-yours)** | Choose from five accent colors with matching app icons. Switch themes or follow Android. |
| **Provider choice** | Use OpenAI or Google Gemini for speech to text. Pick a separate provider for summaries or turn them off. |
| **[GitHub updates](docs/using-transcriber.md#update-transcriber)** | Read the changelog before downloading. Switch apps during the download and install when you’re ready. |

## Dictate where you type

Open a chat, draft an email or start a note. Switch to the **Transcriber keyboard**, tap the microphone and speak. Text appears in the active field as you talk. Tap **Stop** to finish, then review your words before sending.

<p align="center">
  <img src="docs/assets/keyboard-ready.png" width="48%" alt="Transcriber keyboard ready for live dictation in light mode">
  <img src="docs/assets/keyboard-active.png" width="48%" alt="Dark keyboard during dictation with a live waveform, timer, discard, stop and pause controls">
</p>

[Enable the keyboard](docs/using-transcriber.md#dictate-into-another-app) under **Settings → Dictation keyboard**. Dictation streams audio to your provider without saving a recording on your device. It stays off in protected fields such as passwords.

## Share a voice message

Can’t listen right now? Share one audio file from your messaging app to **Transcriber**. A panel opens over the app and starts transcribing. Read the **Overview** or switch to **Transcript**. Tap **Save** to keep the note, or swipe down to return to the conversation.

<p align="center">
  <img src="docs/assets/share-start.png" width="31%" alt="Shared audio starts processing with a provider listed for each step">
  <img src="docs/assets/share-note.png" width="31%" alt="Voice note preview with a summary, key points and tasks">
  <img src="docs/assets/share-text.png" width="31%" alt="Full transcript of the same voice note with a Save button">
</p>

## Your library and note side by side

On wide tablets, the library stays open as you move between notes. Search by title, select a recording and listen while you read. The colored part of the waveform shows how far you’ve played.

![Tablet in dark mode with the transcript list beside a playing voice note and its tasks](docs/assets/split.png)

## Make it yours

<p align="center">
  <img src="assets/images/launcher/violet.png" width="48" alt="Violet">
  <img src="assets/images/launcher/blue.png" width="48" alt="Blue">
  <img src="assets/images/launcher/emerald.png" width="48" alt="Emerald">
  <img src="assets/images/launcher/amber.png" width="48" alt="Amber">
  <img src="assets/images/launcher/magenta.png" width="48" alt="Magenta">
</p>

Choose **Violet**, **Blue**, **Emerald**, **Amber** or **Magenta** under **Accent color & app icon**. Your choice carries through the waveform, playback progress, buttons and launcher icon. Android controls the icon shape and refresh timing.

<p align="center">
  <img src="docs/assets/customize.png" width="38%" alt="Light theme with Magenta selected in Appearance">
  <img src="docs/assets/customize-dark.png" width="38%" alt="Dark theme with Violet selected in Appearance">
</p>

Use **System** to follow Android’s theme, or keep **Light** or **Dark** all day. [Choose the app language separately from the audio language](docs/using-transcriber.md#change-the-look-and-language) to use the interface in English or German.

## Get started

You need an **Android 8.0 or newer ARM64 phone or tablet**, internet access and your own **OpenAI or Google Gemini API key**. API usage can cost money separately from a ChatGPT or Gemini subscription. Check [provider requirements and billing](docs/provider-setup.md) first.

1. Open the [latest GitHub release](https://github.com/boommasterxd/transcriber/releases/latest). Under **Assets**, download the file ending in `-android.apk`. Open it and allow installation from your browser or file manager if Android asks. The release includes `SHA256SUMS` for verification.
2. On **Connect a provider**, choose OpenAI or Google Gemini, paste your key and tap **Connect**. Tap **Next**.
3. Choose a **Speech to text** model. **Summary** is on by default. Choose its model or turn it off. Tap **Next**, set your language and appearance, then tap **Done**.
4. Tap **Record** and allow microphone access. Say a few words, then tap **Transcribe**. Your new note opens when processing finishes.

The main app checks GitHub at startup by default. Turn this off during setup or under [Settings → Updates](docs/using-transcriber.md#update-transcriber).

## Where your audio goes

**Importing, opening or sharing a file starts cloud processing immediately.** Check **Settings → Model selection** before sending audio. Your transcription provider receives audio. With automatic summaries on, the summary provider also receives the transcript. With them off, tap **Summarize transcript** on an individual note to send just its text to the provider shown. This also works after you delete the audio. You can choose a different provider for each step. Live dictation streams audio to your transcription provider.

Notes stay on your device. The app stores API keys in secure device storage and leaves the note database unencrypted. Android backup and device transfer are disabled for app data. [Manage audio copies](docs/using-transcriber.md#keep-or-remove-audio) and review AI output before relying on it.

[Privacy policy](docs/privacy-policy-en.md) · [Datenschutzerklärung](docs/privacy-policy.md) · [Audio formats and limits](docs/configuration.md#audio-formats-and-limits)

## Development

Use the [pinned Flutter SDK](.fvmrc), JDK 17, the [Android toolchain](docs/configuration.md#toolchain) and an ARM64 Android device or emulator. Check the selected Java runtime with `flutter doctor -v`.

```bash
git clone https://github.com/boommasterxd/transcriber.git
cd transcriber
flutter pub get --enforce-lockfile
flutter run
```

Run the core checks from the repository root.

```bash
dart format --output=none --set-exit-if-changed lib test tool
flutter analyze --fatal-infos
dart run tool/ci/run_test_plan.dart
flutter build bundle --debug
```

The Flutter app uses Riverpod for state and Drift with SQLite for local notes. See [architecture](docs/architecture.md), [quality checks](docs/code-quality.md), [device testing and releases](docs/operations.md) and the [full documentation index](docs/README.md).

### Contributing and license

[Report a bug](https://github.com/boommasterxd/transcriber/issues) with your app version, device, Android version and steps to reproduce. Leave out keys, private audio and transcripts. [Report vulnerabilities privately](SECURITY.md). For pull requests, follow the [repository conventions](AGENTS.md).

Original code and documentation use the [MIT License](LICENSE). Third-party components retain their own licenses. [Provider brand terms](docs/configuration.md#provider-brand-assets) apply to OpenAI and Gemini names and logos.
