<p align="center">
  <img src="favicon.png" width="92" alt="">
</p>

<h1 align="center">Transcriber</h1>

<p align="center">
  <strong>Read a voice message. Dictate your reply.</strong><br>
  Share audio from a chat, turn a recording into a checklist or speak into any supported text field.
</p>

<p align="center">
  <a href="https://github.com/boommasterxd/transcriber/releases/latest"><strong>Download for Android</strong></a> ·
  <a href="#get-started">Get started</a> ·
  <a href="docs/using-transcriber.md">User guide</a> ·
  <a href="#development">Build from source</a>
</p>

<p align="center">
  Android 8.0+ · ARM64 · English &amp; German · <a href="LICENSE">MIT license</a><br>
  Bring your own OpenAI or Google Gemini API key. Provider charges may apply.
</p>

> [!WARNING]
> **Google Play Protect may block Full when you install it from GitHub.** The floating dictation pill uses an Android Accessibility service. [Google may block apps that declare this access](https://developers.google.com/android/play-protect/warning-dev-guidance) when downloaded via a browser, messaging app or file manager. If installation is blocked, keep Play Protect on and choose **Standard**. You can still dictate with the Transcriber keyboard.

### Choose your APK

| [Release assets](https://github.com/boommasterxd/transcriber/releases/latest) | Which one should I install? |
| --- | --- |
| **Standard** · `transcriber-<version>-standard-android.apk` | Recommended for most people. Record, import, summarize and dictate with the Transcriber keyboard. No Accessibility service. |
| **Full** · `transcriber-<version>-android.apk` | Everything in Standard plus the floating microphone for your usual keyboard on Android 13+. Enable it under **Settings → Dictation pill**. |

Full keeps the original APK filename so earlier installations keep the floating pill when updating. Install **one** edition. Both official APKs share the same app ID and signing key. In-app updates keep your edition. To switch, install the other signed APK at the same or a newer version over the existing app. Uninstalling deletes local notes.

<p align="center">
  <img src="docs/assets/record.png" width="31%" alt="Recording with a live waveform, timer and pause button">
  <img src="docs/assets/detail.png" width="31%" alt="A voice note in dark mode with audio playback, key points and two tasks">
  <img src="docs/assets/home.png" width="31%" alt="Searchable library of recordings, files and voice notes grouped by date">
</p>

## What you can do

| Feature | Try it |
| --- | --- |
| **[Share directly from a chat](#share-a-voice-message)** | Choose **Share → Transcriber** in WhatsApp or another app. Read the message without playing it aloud. |
| **[Floating dictation pill](#dictate-where-you-type)** | Keep your usual keyboard and drag the mic within thumb’s reach. Full edition on Android 13+. |
| **[Transcriber keyboard](#dictate-where-you-type)** | Dictate a longer reply, pause to think and switch back to typing in the same field. |
| **[Recording and import](docs/using-transcriber.md#get-audio-into-the-app)** | Record an interview or import an audio file. Replay a passage by dragging across the waveform. |
| **[Summaries on demand](docs/using-transcriber.md#read-replay-and-share)** | Turn a saved transcript into key points and tasks, even after deleting the audio. |
| **[Dictionary and cleanup](#get-the-names-right)** | Give the model your preferred spellings. Remove fillers from replies while keeping interviews as transcribed. |
| **[Tablet view](#your-library-and-note-side-by-side)** | Browse notes and read the selected transcript side by side. |
| **[GitHub updates](docs/using-transcriber.md#update-transcriber)** | Read the changelog before downloading. Switch apps during the download and install when you’re ready. |

## Share a voice message

Can’t play a voice message right now? Share it to **Transcriber**. Start reading as soon as the transcript arrives, while the summary is still being written. Tap **Save** to keep the note or swipe down and confirm **Discard** to return to the chat without saving.

<p align="center">
  <img src="docs/assets/share-start.png" width="31%" alt="Transcription starts automatically in a panel over the chat">
  <img src="docs/assets/share-reading.png" width="31%" alt="The full message is readable while the summary is in progress">
  <img src="docs/assets/share-note.png" width="31%" alt="The finished overview lists the meeting time and what to bring">
</p>

## Dictate where you type

**Keep your keyboard** with the movable pill in Full, or **switch to Transcriber** for a larger recording surface. You can enable both. The pill steps aside while the Transcriber keyboard is open.

<table>
  <tr>
    <td width="38%" align="center"><img src="docs/assets/pill.png" alt="Dictation pill above a regular keyboard and the Android Accessibility setup steps"></td>
    <td width="62%" align="center">
      <img src="docs/assets/keyboard-ready.png" width="93%" alt="Transcriber keyboard ready to dictate with GPT Live Transcribe"><br>
      <img src="docs/assets/keyboard-active.png" width="93%" alt="Dark keyboard showing a live waveform, timer and recording controls">
    </td>
  </tr>
</table>

Both use your selected transcription model or a matching live version from the same provider. Live models can insert phrases as you speak. Other models send audio when you stop or reach the time limit. Only the pill needs Android Accessibility.

[Set up the pill](docs/using-transcriber.md#keep-your-current-keyboard) · [Enable the keyboard](docs/using-transcriber.md#use-the-transcriber-keyboard)

## Get the names right

Add up to **200 names and terms** to your [dictionary](docs/using-transcriber.md#add-names-and-technical-terms). Set [cleanup](docs/using-transcriber.md#choose-how-to-clean-up-speech) separately for recordings and dictation. Pick a different model for each task and choose [Fast or Ultra Fast](docs/using-transcriber.md#choose-a-processing-speed) where supported. Faster processing can cost extra.

<p align="center">
  <img src="docs/assets/dictionary.png" width="31%" alt="Personal dictionary with seven names and technical terms">
  <img src="docs/assets/cleanup.png" width="31%" alt="Advanced cleanup for recordings and automatic filler removal for dictation">
  <img src="docs/assets/models.png" width="31%" alt="Independent model and speed choices for speech, summaries and text cleanup">
</p>

## Your library and note side by side

On a wide tablet, keep your library open and read the full transcript alongside the overview. Scroll through the transcript while the summary takes shape, or check off a task without losing your place.

![Tablet in dark mode with the transcript list beside a voice note and its checklist](docs/assets/split.png)

## Make it yours

Choose a light or dark theme, or follow Android. Pick one of five accent colors for the controls, waveform and launcher icon. [Set the app and audio languages independently](docs/using-transcriber.md#change-the-look-and-language).

<p align="center">
  <img src="docs/assets/customize.png" width="31%" alt="Light theme with Magenta selected and all five app icons">
  <img src="docs/assets/customize-dark.png" width="31%" alt="Dark theme with Violet selected">
  <img src="docs/assets/custom-detail.png" width="31%" alt="Violet accents on a saved note in dark mode">
</p>

## Get started

You need an ARM64 Android phone or tablet, internet access and an [OpenAI or Gemini API key](docs/provider-setup.md). API billing is separate from ChatGPT and Gemini subscriptions.

1. Open the [latest GitHub release](https://github.com/boommasterxd/transcriber/releases/latest). Under **Assets**, open the [APK you chose](#choose-your-apk). Allow installation from your browser or file manager if Android asks.
2. On **Connect a provider**, choose your provider, paste your key and tap **Connect**.
3. Tap **Next** and choose a **Speech to text** model. Choose a **Summary** model or turn summaries off. Tap **Next**, customize the app and tap **Done**.
4. Tap **Record**, allow microphone access and say a few words. Tap **Transcribe** to create your first note.

Screenshots show the current source. Check the release notes for what’s in your APK. By default, the app checks GitHub on launch and when you open Updates without a recent result. Turn this off during setup or under [Settings → Updates](docs/using-transcriber.md#update-transcriber).

## Where your audio goes

**Importing, opening or sharing audio starts cloud processing immediately.** Check **Settings → Model selection** first. Your transcription provider receives audio and, where supported, dictionary hints. Automatic summaries are on by default and send the transcript to your summary provider. **AI editing** sends text and dictionary entries to your cleanup provider and can add time and cost.

Notes stay on your device in an unencrypted database. API keys use secure device storage. App data is excluded from Android backup and device transfer. Review AI output before relying on it.

[Manage audio copies](docs/using-transcriber.md#keep-or-remove-audio) · [Audio limits](docs/configuration.md#audio-formats-and-limits) · [Privacy policy](docs/privacy-policy-en.md) · [Datenschutzerklärung](docs/privacy-policy.md)

## Development

Use the [pinned Flutter SDK](.fvmrc), JDK 17, the [Android toolchain](docs/configuration.md#toolchain) and an ARM64 Android device or emulator. Check the selected Java runtime with `flutter doctor -v`.

```bash
git clone https://github.com/boommasterxd/transcriber.git
cd transcriber
flutter pub get --enforce-lockfile
flutter run
```

Local builds use Full by default. Run `flutter run --dart-define=STANDARD_EDITION=true` to test Standard.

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
