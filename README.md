<p align="center">
  <img src="assets/images/launcher/blue.png" width="80" alt="">
</p>

<h1 align="center">Transcriber</h1>

<p align="center">
  <strong>Turn recordings and voice messages into notes, or speak directly into a text field.</strong><br>
  Android · Windows · Linux · English &amp; German
</p>

<p align="center">
  Use your own <a href="docs/provider-setup.md">OpenAI or Gemini API key</a>.<br>
  Transcription runs online and may cost money.
</p>

<p align="center">
  <a href="https://github.com/boommasterxd/transcriber/releases"><strong>Downloads</strong></a> ·
  <a href="#get-started">Get started</a> ·
  <a href="docs/README.md">Guides</a> ·
  <a href="#development">Build</a>
</p>

## Features

| Audio and notes | Dictation | Settings |
| --- | --- | --- |
| [Recording](docs/using-transcriber.md#record-a-note) | [Windows dictation](docs/desktop.md#windows-dictation) | [Providers and API keys](docs/provider-setup.md) |
| [Audio import](docs/using-transcriber.md#import-an-audio-file) | [Linux dictation](docs/desktop.md#linux-dictation) | [Model selection](docs/using-transcriber.md#choose-what-gets-sent) |
| [Voice messages](docs/using-transcriber.md#read-a-shared-voice-message) | [Android keyboard](docs/using-transcriber.md#use-the-transcriber-keyboard) | [Processing speed](docs/using-transcriber.md#choose-a-processing-speed) |
| [Live transcription](docs/using-transcriber.md#transcribe-during-recording) | [Android dictation pill](docs/using-transcriber.md#keep-your-current-keyboard) | [Languages and appearance](docs/using-transcriber.md#change-the-look-and-language) |
| [Summaries and tasks](docs/using-transcriber.md#summaries-and-tasks) | [Desktop shortcuts](docs/desktop.md#dictation) | [Audio storage](docs/using-transcriber.md#keep-or-remove-audio) |
| [Search and playback](docs/using-transcriber.md#read-replay-and-share) | [Personal dictionary](docs/using-transcriber.md#add-names-and-technical-terms) | [Startup and background](docs/desktop.md#start-at-login) |
| [Copy, share and export](docs/using-transcriber.md#copy-share-and-export) | [Text cleanup](docs/using-transcriber.md#choose-how-to-clean-up-speech) | [Text formatting](docs/using-transcriber.md#format-transcripts-and-dictation) |
| [Audio limits](docs/configuration.md#audio-formats-and-limits) | [Live dictation](docs/using-transcriber.md#what-changes-while-i-speak) | [Updates](docs/using-transcriber.md#update-transcriber) |

## What you can do

Imagine a friend sends a voice message about a Saturday trip. Share it with Transcriber to read the full message. The optional summary pulls out the meeting time and a checklist of things to bring. Choose **Save** to keep the note and tick off items later.

To reply, place the cursor in your chat and **dictate**. Transcriber puts your words into the text field. You can edit them before sending. Dictation leaves no note or recording in your library.

[Text cleanup](docs/using-transcriber.md#choose-how-to-clean-up-speech) defaults to **Auto** for recordings, imported and shared audio, and dictation. Supported speech models can skip fillers like “uh” and follow spoken corrections. For example, Gemini Transcribe 1 can turn “Tuesday, no, Wednesday” into “Wednesday” during live dictation, recording or file transcription. You can get the same result as **AI editing** without a separate request.

Choose **AI editing** if you want a second model to check the text. This can take longer and cost extra. Choose **Off** to keep the speech model’s wording.

[Text formatting](docs/using-transcriber.md#format-transcripts-and-dictation) can turn a spoken shopping list into bullets. Choose **Structured** for plain text or **Markdown** for apps that understand headings and emphasis. Both work with **Auto** without an extra request.

![Desktop library with Saturday at the lake open. The summary and checklist sit beside the full transcript.](docs/assets/desktop.png)

## Get started

An **API key** is a private code that lets Transcriber use a speech service on your account. API use can cost money even if you already pay for a chat subscription. [Get a key and check billing](docs/provider-setup.md).

1. [Install the app](#choose-your-download) for your device.
2. On **Connect a provider**, choose OpenAI or Google Gemini, paste your key and choose **Connect**. One provider is enough.
3. Choose **Next**. On **Choose models**, pick a **Speech to text** model. Leave **Summary** on for key points and tasks, or turn it off for just the transcript. Under **Text formatting**, try the example or leave **Default** selected.
4. Set up dictation now or skip it with **Next**. On **Customize Transcriber**, review the default [update checks](docs/using-transcriber.md#update-transcriber) and desktop [startup options](docs/desktop.md#start-at-login). Choose **Done**.
5. Choose **Record**, allow microphone access and say “Meet at the boat house at nine. Bring the blue bag.” Choose **Transcribe**. Your new note opens and appears in **Transcripts**.

<p align="center">
  <img src="docs/assets/record.png" width="31%" alt="Recording with a timer, waveform, pause and Transcribe controls">
  <img src="docs/assets/detail.png" width="31%" alt="Saved note with the meeting time and a checklist of two tasks">
  <img src="docs/assets/home.png" width="31%" alt="Android library with the saved note at the top and Import and Record below">
</p>

## Choose your download

This guide follows the current source. The screenshots use sample data. Check **Assets** on the [releases page](https://github.com/boommasterxd/transcriber/releases) for available downloads. Some releases, including [1.10.0](https://github.com/boommasterxd/transcriber/releases/tag/v1.10.0), contain only Android packages.

### Choose your APK

An APK installs the app on **Android 8 or later, ARM64**. Pick one edition.

| Edition | File | When to choose it |
| --- | --- | --- |
| **Standard** | `transcriber-<version>-standard-android.apk` | Start here for recording, imports, summaries and the [dictation keyboard](docs/using-transcriber.md#use-the-transcriber-keyboard). |
| **Full** | `transcriber-<version>-android.apk` | Adds a [floating microphone above your usual keyboard](docs/using-transcriber.md#keep-your-current-keyboard) on Android 13 or later. This feature needs Android Accessibility access. |

Open the downloaded APK and review Android’s installation prompt. If [Play Protect blocks Full](https://developers.google.com/android/play-protect/warning-dev-guidance), keep protection on and choose Standard. To switch editions, install the other official signed APK at the same or a newer version over the existing app. Uninstalling first deletes your local notes. In-app updates keep your edition.

### Choose your desktop package

- **[Windows 11 x64](docs/desktop.md#windows-11)** uses an EXE wizard. Review the license, choose an installation folder and decide whether to add a desktop shortcut. The installer is unsigned. [Check the download](docs/desktop.md#check-the-download) before running it.
- **[Linux x86-64](docs/desktop.md#linux)** offers a DEB for Ubuntu or Debian, an RPM for Fedora and a portable AppImage. The guide covers the keyring, app menu and [Wayland permissions](docs/desktop.md#linux-dictation).

On either desktop, press **Ctrl+Shift+D** to start dictating and press it again to stop. You can also hold the shortcut while speaking and release it to finish. You can click in a text field while you speak. If no suitable field is active when you stop, you have five minutes to choose one and confirm insertion. [Set up the pill and shortcuts](docs/desktop.md#dictation).

## Where your audio goes

**Transcription runs in the cloud.** Check **Settings → Model selection** before your first recording or import.

- On a new setup, [live transcription](docs/using-transcriber.md#transcribe-during-recording) starts automatically with a compatible model. Your provider receives audio **as soon as you start recording**. Cancelling cannot recall audio already sent. Updates keep earlier restrictions.
- Choosing, sharing or opening an audio file starts processing immediately. **Import** saves the note automatically. In an external preview, **Save** decides whether you keep the result.
- Automatic summaries send the transcript to the summary provider. **AI editing** separately sends text and dictionary entries to the editing provider, even with summaries off. [See what each provider receives](docs/provider-setup.md#data-transfer).
- API keys use secure device storage. Notes live in an unencrypted local database. Android excludes app data from backups and device transfers. Desktop backups can include it. Check names, dates and tasks against the original before relying on them.

[Manage audio copies](docs/using-transcriber.md#keep-or-remove-audio) · [File limits](docs/configuration.md#audio-formats-and-limits) · [Privacy policy](docs/privacy-policy-en.md) · [Datenschutzerklärung](docs/privacy-policy.md)

## Development

Use the [pinned Flutter SDK](.fvmrc). Check your setup with `flutter doctor -v`. Android builds need [JDK 17 and the Android tools](docs/configuration.md#toolchain). Desktop builds need the [matching host toolchain](docs/desktop.md#development).

```bash
git clone https://github.com/boommasterxd/transcriber.git
cd transcriber
flutter pub get --enforce-lockfile
flutter run
```

Use `flutter run -d windows` or `flutter run -d linux` on the corresponding host. Android builds default to Full. Use `flutter run --dart-define=STANDARD_EDITION=true` for Standard.

The app uses Riverpod for state and Drift with SQLite for notes. See [architecture](docs/architecture.md), [local checks](docs/code-quality.md#local-commands), [testing and releases](docs/operations.md) and the [documentation index](docs/README.md#documentation-index).

### Contributing and license

[Report a bug](https://github.com/boommasterxd/transcriber/issues) with your app version, device, operating system and steps to reproduce it. Leave out keys, private audio and transcripts. [Report vulnerabilities privately](SECURITY.md). Follow the [repository conventions](AGENTS.md) for pull requests.

Original code and documentation use the [MIT License](LICENSE). Third-party licenses include [Geist](assets/fonts/geist/LICENSE.txt) and [Lucide](assets/fonts/lucide/LICENSE.txt). [Provider brand terms](docs/configuration.md#provider-brand-assets) apply to OpenAI and Gemini names and logos.
