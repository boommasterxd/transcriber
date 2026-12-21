<p align="center">
  <img src="assets/images/launcher/blue.png" width="72" alt="">
</p>

<h1 align="center">Transcriber</h1>

<p align="center">
  <strong>Dictate directly into apps and websites on Windows, Linux and Android.</strong>
</p>

<p align="center">
  <a href="https://github.com/boommasterxd/transcriber/releases/latest"><strong>Download</strong></a> ·
  <a href="#choose-your-download">Install</a> ·
  <a href="#get-started">Get started</a> ·
  <a href="docs/README.md">Guides</a>
</p>

Reply to a chat, draft an email or fill out a form by voice. Put the cursor in a supported text field and speak. Transcriber inserts the text right there, with optional **AI editing** and **formatting**.

## Windows and Linux · Desktop dictation pill

Press **Ctrl+Shift+D** to start. The floating pill lets you pause, discard or finish without leaving your app. Press the shortcut again to insert the text. [Set up desktop dictation](docs/desktop.md#dictation)

<p align="center">
  <img src="docs/assets/desktop-pill.png" width="480" alt="Desktop dictation pill preview with a waveform, timer, discard, pause and stop controls">
</p>

## Android · Dictation keyboard

Switch to the [Transcriber keyboard](docs/using-transcriber.md#use-the-transcriber-keyboard) in either edition. Hold the microphone while you speak and release to insert. Prefer your usual keyboard? Full adds a [floating microphone](docs/using-transcriber.md#keep-your-current-keyboard) on Android 13 and later.

<p align="center">
  <img src="docs/assets/keyboard.png" width="360" alt="Android dictation keyboard during recording with a waveform, Stop button and shortcut back to the previous keyboard">
</p>

## What you can do

| You want to… | How it works |
| --- | --- |
| [Correct yourself as you speak](docs/using-transcriber.md#choose-how-to-clean-up-speech) | Say “Let’s meet on Tuesday, no, Wednesday.” **Auto** can keep just “Let’s meet on Wednesday.” Choose **AI editing** for a second pass. |
| [Dictate a list](docs/using-transcriber.md#format-transcripts-and-dictation) | **Structured** can organize speech into paragraphs and lists. Choose **Markdown** to insert headings and bullets with their markup. |
| [Spell names consistently](docs/using-transcriber.md#add-names-and-technical-terms) | Add names and technical terms to your dictionary as spelling hints. |
| [Read a voice message](docs/using-transcriber.md#read-a-shared-voice-message) | Share audio with Transcriber. Read it once or save it for later. |
| [Remember what you agreed on](docs/using-transcriber.md#summaries-and-tasks) | Record a conversation or import a file. Check off tasks and replay the parts you want to verify. |

![Desktop library with a photo walk summary, to-dos and the original transcript side by side](docs/assets/desktop.png)

## Choose your download

You need internet access and your own [OpenAI or Google Gemini API key](docs/provider-setup.md). Your provider receives audio and may charge for use. Optional AI editing sends text and dictionary entries in a separate request. [Check what gets sent](#where-your-audio-goes)

Open the [latest release](https://github.com/boommasterxd/transcriber/releases/latest) and expand **Assets**. Choose the file for your device.

### Choose your APK

For **Android 8 or later on ARM64**, download one installer and open it on your phone or tablet.

- **Standard** (`…-standard-android.apk`) includes recording, import, summaries and the dictation keyboard.
- **Full** (`…-android.apk`, without `standard`) adds a floating microphone above your usual keyboard on Android 13 or later. It needs Accessibility access.

Already installed? [Update in place](docs/using-transcriber.md#update-transcriber) to keep your notes. Uninstalling first deletes them.

### Choose your desktop package

| System | Download |
| --- | --- |
| [Windows 11](docs/desktop.md#windows-11) | `…-windows-x64.exe` |
| [Ubuntu or Debian](docs/desktop.md#linux) | `…-linux-x86_64.deb` |
| [Fedora](docs/desktop.md#linux) | `…-linux-x86_64.rpm` |
| [Other compatible Linux desktops](docs/desktop.md#linux) | `…-linux-x86_64.AppImage` |

[Check your download](docs/desktop.md#check-the-download), then open the installer or AppImage.

## Get started

1. On **Connect a provider**, choose OpenAI or Google Gemini. Paste [your API key](docs/provider-setup.md) and choose **Connect**. One key is enough.
2. Choose **Next** and check **Speech to text**. Follow the [desktop](docs/desktop.md#dictation) or [Android](docs/using-transcriber.md#android-dictation) setup steps. Choose **Done** on **Customize Transcriber**.
3. Open a blank message and dictate a sentence. To change how it reads, open **Settings → Cleanup & dictionary → Text cleanup**. You can choose different cleanup modes for dictation and recordings.

**For a saved note**, choose **Record**, allow microphone access and speak. Choose **Transcribe**. Your note opens and appears in **Transcripts**.

<p align="center">
  <img src="docs/assets/record.png" width="29%" alt="Android recording with a timer, waveform, pause and Transcribe controls">
  <img src="docs/assets/detail.png" width="29%" alt="Photo walk overview with a meeting time and a packing checklist">
  <img src="docs/assets/home.png" width="29%" alt="Android library with the saved photo walk at the top">
</p>

## Where your audio goes

**Live transcription sends audio as soon as recording starts.** Cancelling cannot recall audio already sent. Selecting, opening or sharing a file starts processing immediately. Check **Settings → Model selection** before you start.

Your chosen provider receives audio for transcription. Summaries send the transcript to the summary provider. Optional AI editing sends text and dictionary entries to the editing provider and may cost extra. Notes stay on the device in an unencrypted database. The app stores keys separately in secure device storage.

[Data and costs](docs/provider-setup.md#data-transfer) · [Audio storage](docs/using-transcriber.md#keep-or-remove-audio) · [Privacy policy](docs/privacy-policy-en.md) · [Datenschutzerklärung](docs/privacy-policy.md)

## Development

<details>
<summary>Run Transcriber from source</summary>

Use the [pinned Flutter SDK](.fvmrc) and the [Android](docs/configuration.md#toolchain) or [desktop toolchain](docs/desktop.md#development) for your target.

```sh
git clone https://github.com/boommasterxd/transcriber.git
cd transcriber
flutter pub get --enforce-lockfile
flutter analyze --fatal-infos
flutter run
```

</details>

[Architecture](docs/architecture.md) · [Local checks](docs/code-quality.md#local-commands) · [Build and release](docs/operations.md) · [All documentation](docs/README.md#documentation-index)

## Contributing and license

[Report a bug](https://github.com/boommasterxd/transcriber/issues) with your app version, operating system and steps to reproduce it. Leave out keys, recordings and private text. [Report security issues privately](SECURITY.md). Read the [project guidelines](AGENTS.md) before opening a pull request.

Original code and documentation use the [MIT License](LICENSE). See the licenses for [Geist](assets/fonts/geist/LICENSE.txt) and [Lucide](assets/fonts/lucide/LICENSE.txt) and the [provider brand terms](docs/configuration.md#provider-brand-assets).
