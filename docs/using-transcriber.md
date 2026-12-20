# Using Transcriber

[Install the app](../README.md#choose-your-download) · [Connect a provider](provider-setup.md) · [Windows and Linux](desktop.md) · [All guides](README.md)

A **transcript** is the written version of what someone said. Use a **note** to keep it in your library. Use **dictation** if you just want to type with your voice.

| I want to… | Start here | What happens when I finish? |
| --- | --- | --- |
| Keep a voice memo | [Record](#record-a-note) | A new note opens automatically. |
| Read an audio file | [Import](#import-an-audio-file) | The app saves the note for you. |
| Read a message from another app | [Share or Open with](#read-a-shared-voice-message) | You can read it once or choose **Save**. |
| Reply without typing | [Dictate into a text field](#dictate-into-another-app) | The words go into the other app. You decide when to send. |

**Before you start**, check [where your audio goes](#choose-what-gets-sent). Transcriber uses an online service to turn speech into text. Your provider may charge for each request. The screenshots in this guide use sample notes and the English interface.

## Get audio into the app

### Record a note

1. On **Transcripts**, choose **Record**. On Android, choose **Allow microphone** and give the app permission. Watch for the timer and the moving wave.
2. Speak normally. Choose **Pause** for a break and **Resume** to continue the same recording.
3. Choose **Transcribe**. You can start reading the text while the summary is still being prepared. The app saves and opens the note.

For a short thought, hold **Record** as you speak and release to finish. Slide to the pause icon to keep the take open. Hold **Resume** for another stretch or tap it to go hands-free. On a wide screen, the buttons stay below the list on the left. The timer and wave appear on the right.

If the recording reaches its limit, choose **Transcribe** to keep what you recorded or **Discard** to remove it. With [live transcription](#transcribe-during-recording), some audio has already reached the provider.

### Import an audio file

Choose **Import** and select one file. This starts transcription immediately. You do not need microphone permission. The original file stays where it is. Supported formats include FLAC, MP3, MP4, MPEG, MPGA, M4A, OGG, Opus, WAV and WebM.

If the file is too big, check the [formats and limits](configuration.md#audio-formats-and-limits). The app accepts up to 100 MiB, but the selected model may accept less. OpenAI file transcription has a 25 MB limit. Native Gemini Transcribe models need a detectable duration of one hour or less. Try splitting a long file in an audio editor.

If Android interrupted the file picker, you might see a recovered file the next time you open Transcriber. Review the listed recipients for the audio, editing and summary. Choose **Process audio** to continue or cancel to leave the file alone.

### Read a shared voice message

1. In your messaging app, select one audio message. Choose **Share → Transcriber**. You can also use **Open with → Transcriber** in a file manager. Windows offers [Send to](desktop.md#audio-and-sharing) as well.
2. Processing starts when the file opens. Read **Transcript** while the app prepares **Overview**. If you have started reading or selecting text, a dot tells you when the overview is ready.
3. Choose **Save** to keep the note. For a one-time read, close the preview. On Android you can swipe down from the top of the preview or use Back. Closing it during processing cancels remaining work. It cannot recall data already sent.

<p align="center">
  <img src="assets/share-start.png" width="24%" alt="A shared voice message being transcribed">
  <img src="assets/share-reading.png" width="24%" alt="The text is readable while the summary is in progress">
  <img src="assets/share-note.png" width="24%" alt="Overview with the plan for Saturday, key points, tasks and Save">
  <img src="assets/share-text.png" width="24%" alt="Transcript tab with the original wording and Save">
</p>

## Read, replay and share

In **Transcripts**, each entry shows a title, an excerpt when available, the local date and time, duration and any task count. Use the magnifying glass to **search titles**. **Clear search** restores the list and keeps the field open. **×** closes search.

On a tablet or desktop, choose a note on the left to read it on the right. You can search or scroll without losing the open note. A wide reader shows the player and overview beside the transcript. Each column scrolls independently. In a narrower window, use the tabs below the player.

![Tablet with the library on the left and a saved note open on the right](assets/split.png)

Choose **Play** to check a name, time or number against the saved audio. Drag across the wave to skip to a particular moment. The colored part tracks playback. The wave reacts to loudness unless reduced motion is on or the app cannot read audio levels. If there is no player, check [audio storage](#keep-or-remove-audio).

### Summaries and tasks

- **Transcript** shows the words. **Overview** gives you a shorter AI-generated summary, key points and any tasks. In a saved note, check off a task when you finish it. Verify the details against the original.
- The overview opens when ready unless you have already scrolled, selected, copied or shared text. In that case, choose **Overview** when you are ready.
- For a note without a summary, choose **Summarize transcript**. The provider on the button receives the text. This works even after the audio is gone and leaves your automatic summary setting unchanged. You can stop the request with the square button.
- If the summary fails, the transcript is still available. **Retry summary** sends the text again. In a shared preview, you can still choose **Save**. If the local save fails, choose **Save** again without uploading the audio a second time.

### Copy, share and export

Long-press a saved note or right-click it. With the row focused, you can also press **Shift+F10** or the menu key.

| To take with you | Choose |
| --- | --- |
| A few words | Select them in the transcript and choose **Copy**. |
| All the spoken text | **Copy** in the list or **Copy transcript** in the note. |
| The whole note | **Share** in the list or **Share note** in the reader. Choose a destination on Android or Windows. |
| A text file | **Save as file** and choose a location. This saves the whole note as UTF-8 text. |

The full export includes the title, transcript, any summary, numbered key points and tasks with their completion status. AI-generated sections are labelled when known. Some apps display the headings and lists as formatted text. Others show the Markdown symbols. On Linux, or if Windows cannot open its share menu, use **Copy text** or **Save as file**.

### Delete a note

Choose **Delete** and confirm. Use **Undo** within five seconds to restore up to 20 consecutive deletions together. Closing the notice or letting it expire makes those deletions permanent. Beyond 20, the oldest deletion becomes permanent first. Deleting the open note clears the reader. Exports and original imports stay in place.

## Keep or remove audio

Open **Settings → General → Privacy**. Leave **Delete audio copy** off if you want to replay audio. Turn it on to remove the app’s copy after successful processing of new audio. It leaves earlier notes and original files alone.

## Choose what gets sent

Open **Settings → Model selection**. A provider is the company processing your request. A model is the particular speech or text tool it runs. The two rows let you use one provider for everything or choose a different one for each task.

- **Speech to text** receives the audio. Choose the model name or arrow to change it.
- **Summary** receives the transcript. It is on by default. Switch it off for just the words.
- [Text cleanup](#choose-how-to-clean-up-speech) runs independently of summaries. **Auto** needs no separate editing request. **AI editing** sends the text to an editing model even if summaries are off.

To add another provider, use **Settings → Providers & API keys**. Choose **Refresh models** if one is missing. The checkmark stays on your saved choice. Your provider decides which models your account can use.

### Transcribe during recording

On a new setup, live transcription starts automatically if your model supports it. Your provider receives audio as soon as you start recording, including when you hold **Record**. Cancelling cannot recall audio already sent.

If you previously turned off live transcription, an update keeps it off. If you enabled it for one model, that choice stays with that model. Without live transcription, the app sends the recording when you finish. Imports and shared messages always use file transcription.

You can keep recording after eight minutes. If the provider confirms the live part, Transcriber sends only the remaining audio when you stop. It joins the two parts before editing and summarizing. If it cannot confirm the live part, **Retry** sends the entire recording as a file and may cost extra.

### Choose a processing speed

Select the **speed label** next to the model name. **Standard** (sometimes **Std.**) uses the regular service. **Fast** has one lightning bolt and **Ultra Fast** has two. Both can cost more. Select a grey option to see why it is unavailable.

Speed is specific to the task, provider and model. A paid speed does not follow you to a different model. Switching back restores it until you choose another speed for that task. Choose **Standard** to reset it. These choices do not control when a keyboard or pill sends audio.

<p align="center">
  <img src="assets/models.png" width="35%" alt="Model selection with transcription speed and a separate Summary switch">
  <img src="assets/speed.png" width="35%" alt="Summary speed options with Standard selected">
</p>

## Dictate into another app

Place the cursor where the words should go. Clear any selection so the text on each side stays intact. Use an ordinary editable field. Passwords and other protected fields can block dictation. Avoid dictating sensitive information, even if an app presents a code field as regular text.

On **Windows and Linux**, press **Ctrl+Shift+D**, speak, then press it again. The floating control is called the **pill**. It shows a draft while you speak. Click in an editable field before you stop to insert the text directly. If the pill shows a countdown, choose a field and confirm with the checkmark or the shortcut within five minutes, or choose the bin to discard the text. See [desktop dictation](desktop.md#dictation) for hold-to-talk, switching windows, shortcut settings and help with browsers.

Dictation creates no audio file, library note or summary. It ends after eight minutes of dictation, one minute paused or one minute without microphone data. Check the result in the receiving app before you send it.

### Android dictation

Both [Android editions](../README.md#choose-your-apk) include the Transcriber keyboard. Full also offers a pill above your regular keyboard on Android 13 or later. On **Set up dictation**, choose **Keyboard**, **Pill** or **Both** when offered. You can continue with **Next** and finish later in Settings.

### Use the Transcriber keyboard

1. Open **Settings → Dictation keyboard**. Grant microphone access. Choose **Open keyboard list**, enable Transcriber in Android and return to the app.
2. Tap **Choose keyboard** and select Transcriber. The app checks each step when you return.
3. In your messaging app, tap a text field. On the Transcriber keyboard, tap **Start dictation**, speak and tap **Stop**. Or hold **Start dictation** and release it to finish.
4. To take a break, tap pause or slide to the pause icon while holding. Tap or hold the play button to continue.
5. Review the text and tap **Previous keyboard** to switch back. If Android cannot switch back, choose a keyboard from the list that opens.

An accidental tap in the same field keeps dictation going as long as the app still marks your draft. If the app removes that mark or you select text, check what is already in the field. Place the cursor where you want to continue and start dictation again. You can keep the same keyboard open.

<p align="center">
  <img src="assets/keyboard-ready.png" width="48%" alt="Transcriber keyboard with Start dictation and the keyboard switcher">
  <img src="assets/keyboard-active.png" width="48%" alt="Transcriber keyboard while speaking, with a wave and controls to discard, pause or stop">
</p>

### Keep your current keyboard

On Android 13 or later, the Full edition shows a small microphone above your usual keyboard. It uses Android Accessibility to put the words into the active text field. If Play Protect blocks Full, keep protection enabled and use the keyboard in Standard instead.

1. In Full, open **Settings → Dictation pill**. Choose **Allow microphone** and **While using the app** when prompted.
2. Tap **Open Accessibility**. Find the service named on the setup screen, usually **Transcriber · Dictation pill**, under installed or downloaded apps. Read Android’s warning before you enable it. Return to Transcriber and check for both green checkmarks. If Android restricts a downloaded app, expand the help under the button and verify the source first.
3. Open an ordinary text field. Tap the microphone above your keyboard. Speak when the square appears. With a live model, the pill shows the latest lines of your draft. Tap the square to insert the finished text once. You can also hold, slide to pause and use play to continue.
4. Drag the pill to move it or use **Settings → Dictation pill → Position** to choose or reset its position. To remove it, turn it off in Transcriber or Android Accessibility.

<p align="center">
  <img src="assets/pill.png" width="35%" alt="Android dictation setup with a draft above the keyboard, an empty text field and Open Accessibility as the next step">
</p>

The pill checks the keyboard and field type locally. It inserts the text when you finish, without reading the existing text or using the clipboard. Some editors do not support this. Switching fields, closing the keyboard or tapping **Discard** cancels the take and leaves the field unchanged. Audio already sent to a live provider cannot be recalled. Dismiss an error with **×** or tap outside the pill. Tapping outside does not stop recording.

### What changes while I speak?

Choose **Settings → Model selection → Speech to text** once for recordings, files, the Android keyboard and the Android and desktop dictation pills. A change applies to the next take. Long-press a name in the picker for the exact model identifier. Some models, including Gemini Transcribe 1, Gemini 3.5 Transcribe and GPT Transcribe, can use a matching live version from the same provider. Files use the selected file model.

| Label | What to expect |
| --- | --- |
| **Live check on start** | A check for streaming support sends no audio or personal text. If supported, audio then streams as you speak. |
| **Live audio** | The provider accepts audio as you speak. The app has yet to see when text comes back. |
| **Live audio · Segments** | Audio streams as you speak. Text usually appears when you pause. |
| **Live dictation** | The provider returns text during the take. The keyboard shows a draft in the field. The pill shows it above the keyboard until you finish. |
| **Send after recording** | Audio stays in memory until you stop or reach a limit. Discard before then to send nothing. |

With [**Auto** cleanup](#choose-how-to-clean-up-speech), Gemini Transcribe Live can revise earlier words in the keyboard or pill draft when you pause. Try saying “Tuesday” and then “change Tuesday to Wednesday”. GPT Live Transcribe can finalize phrases during pauses.

### If Android dictation stops

- **No microphone access.** In Android, open **App settings → Permissions → Microphone** and allow access while using the app. You can import files and read notes without it.
- **Connection lost.** If the audio buffer fills, recording pauses. Resume after reconnection and repeat any missing words. Audio already sent cannot be recalled.
- **Using TalkBack.** Focus the dictation pill and open the Actions menu to pause, resume or discard.
- **Using a hardware keyboard.** Keep the on-screen keyboard visible. The optional Android accessibility shortcut starts and stops dictation while the pill is visible. In [Switch Access](https://support.google.com/accessibility/android/answer/6301490), assign separate keys to **Next** and **Select** and enable scanning. Keep the editor active. Use **Next** to highlight a control and **Select** to use it. Availability varies by device.

## Add names and technical terms

If a name keeps coming out wrong, open **Settings → Cleanup & dictionary → Dictionary**. Add the spelling you want, for example `Riverpod`. Supported models receive your terms as hints for future recordings, files, shared audio and dictation. They can still mishear a word.

1. Select **+**, type a term and press **Enter** or the checkmark. The field stays open for the next term. To add a list, paste one term per line.
2. Select the magnifying glass to search. Close search or the add field with **×** or **Escape**.
3. Select a term to edit it. Use the small **×** on a term to remove it. Choose **Undo** in the notification to restore it.

You can keep **200 terms** of up to **48 characters** each. Avoid `<` and `>`. Open **⋯ → Dictionary help** or **?** in an empty dictionary for details about your model. Whisper takes a shorter list. OpenAI models that identify different speakers skip recognition hints.

### Import and export a dictionary

Choose **⋯ → Import from file** or **Import from file** in an empty dictionary. Use a UTF-8 TXT or CSV file up to 64 KiB without a header row. You can separate terms with line breaks, commas, semicolons or tabs.

```text
Riverpod, Open Source, "Portland, Oregon"
Flutter
```

Quote a term containing a separator and double any quotation marks inside it. In this example, **Portland, Oregon** is one term. The app skips duplicates regardless of capitalization. If an entry is invalid or the new terms would exceed the limit, the existing list stays unchanged.

Scroll through the preview and use the **×** next to any term you want to skip. Choose **Import** to add the remaining terms. **Cancel** leaves your dictionary unchanged.

Choose **⋯ → Export to file** for the whole list, even when it is full. **TXT** saves one term per line. **CSV** separates terms with commas. You can import either format again. Choose TXT if a spreadsheet might interpret a term as a formula. These are plain text files and remain after a reset.

<p align="center">
  <img src="assets/dictionary.png" width="35%" alt="Dictionary with saved terms, search, add and more actions">
  <img src="assets/dictionary-export.png" width="35%" alt="Export dialog with TXT and CSV choices">
</p>

## Choose how to clean up speech

**Auto is the default** for recordings, imported and shared audio, and dictation. It can give you the same text as **AI editing** without waiting or paying for a separate editing request. You still need an internet connection for transcription, and your provider may charge for it.

Open **Settings → Cleanup & dictionary → Text cleanup**. Choose separately for **Recordings and audio files** (including shared audio) and **Dictation in text fields**. Changes apply to the next session. Updates keep your saved choices and leave existing notes untouched.

Suppose you say “Let’s meet on uh Tuesday, no, Wednesday.”

| Mode | What happens | Possible result |
| --- | --- | --- |
| **Off** | Transcriber keeps the speech model’s wording. | “Let’s meet on uh Tuesday, no, Wednesday.” |
| **Auto** | A compatible speech model can skip “uh” and follow your correction as it transcribes. | “Let’s meet on Wednesday.” |
| **AI editing** | A second model checks the transcript for false starts, spoken corrections and punctuation. This takes an extra request and can cost more. | “Let’s meet on Wednesday.” |

**Why results vary.** [Gemini Transcribe 1](https://aistudio.google.com/docs/transcribe#transcription-modes) can follow corrections in files and [live speech](https://aistudio.google.com/docs/live-api/live-transcribe). Other speech models may leave both days in the transcript. Auto keeps the words the model returns, including any fillers it leaves in.

**When to try AI editing.** If Auto keeps both days or misses punctuation, try AI editing for that type of input. Confirm which model receives your text and dictionary. Long recordings and live dictation can require several paid requests, even with summaries off. If editing fails, Transcriber keeps the original text for that request.

To switch editors, select **AI editing model** below the two groups and confirm your choice. Both groups share this model and its [processing speed](#choose-a-processing-speed).

<p align="center">
  <img src="assets/cleanup.png" width="35%" alt="Auto selected for both recordings and dictation, with examples of a spoken correction and a removed filler">
</p>

## Format transcripts and dictation

On **Choose models** during setup, or later in **Settings → Cleanup & dictionary → Text cleanup**, scroll to **Text formatting**. Try the three choices. The example changes on your device without using your microphone or contacting a provider.

Say “Shopping list: bread, milk and apples.” The same words can look different depending on your choice.

| Choice | What you get |
| --- | --- |
| **Default** | The sentence stays as the speech model and cleanup return it. |
| **Structured** | “Shopping list” followed by three bullet points. Longer speech can also get paragraph breaks and numbered steps. |
| **Markdown** | A heading like `## Shopping list` and a line like `- bread` for each item. Labels can use `**bold**` or `*italics*`. |

<p align="center">
  <img src="assets/formatting-structured.png" width="35%" alt="Structured turns the spoken shopping list into three plain-text bullets">
  <img src="assets/formatting-markdown.png" width="35%" alt="Markdown starts the same list with a heading and uses a dash for each item">
</p>

Choose **Structured** if you often dictate into chats or search boxes. **Markdown** inserts the actual symbols. You will see them in the transcript and in apps that display plain text. Use **Copy transcript** to paste those symbols into a Markdown editor.

One choice applies to new recordings, imports, shared audio and dictation. Existing notes stay as they are. Formatting works with **Off**, **Auto** and **AI editing**. It adds no separate request. A compatible model gets a formatting hint with the existing request. The app also looks for clear patterns on your device. Results depend on the words and punctuation the model recognizes. The Android pill formats the complete draft when you finish.

## Change the look and language

On a tablet or desktop, drag the divider beside the transcript list or the Settings menu to adjust its width. On a touchscreen, you can also press and hold the divider before dragging. Double-click or double-tap it to restore the default width. With the divider focused, use the left and right arrow keys to resize it or press Enter to reset it. Transcriber remembers each width separately until you close the app.

Open **Settings → General**.

- **Appearance** follows the system or stays light or dark. Under **Accent color & app icon**, choose Violet, Blue, Emerald, Amber, Magenta or Wine red. Android controls the icon shape and may take a moment to refresh it.
- **Language & region → App language** changes the menus. On first use, the app starts in German if that is your device’s primary language. Otherwise it starts in English.
- **Audio language** describes what you speak. Leave it on **Auto** for detection without a language list. For mostly German speech with English terms, choose **German**. Choose **English** for the opposite mix. Supported models get the main language first and the other second. Models that accept one hint get just the main language. Where supported, the app asks the model to keep language changes without translating. This works across audio sources without another request.

<p align="center">
  <img src="assets/customize.png" width="31%" alt="Light appearance with a magenta accent and matching app icon">
  <img src="assets/customize-dark.png" width="31%" alt="Dark appearance with a violet accent">
  <img src="assets/custom-detail.png" width="31%" alt="A saved note with the violet theme applied">
</p>

## Choose which tips appear

The library can show weekly tips for features you have yet to set up. Swipe, use the arrows or press the left and right arrow keys while the cards have focus. Select the front card to open its settings. In **⋯**, choose **Later** for this visit or **Never show again** for one tip. Open **Settings → General → Feature tips** to hide individual tips or all of them without turning off the features.

## Update Transcriber

After setup, the main app checks GitHub for stable releases on launch by default. Opening **Settings → Updates** checks again if there is no result or the last successful check was at least five minutes ago. To check manually, turn off **Check for updates** and use **Check GitHub** or the refresh icon. Opening audio, using dictation or returning from the background does not trigger a check.

Choose **View update** in the notification. Open **What’s new?** or a version in the list for release notes. **View on GitHub** opens the full release. For Linux and Windows, follow [desktop updates](desktop.md#updates-and-removal).

### Android updates

Updates keep the installed [edition](../README.md#choose-your-apk).

1. Tap **Download**. You can switch apps during the download. When you return, Transcriber checks the APK. **Cancel** discards the download.
2. If prompted, open **Android settings**, enable **Allow from this source** for Transcriber and return. This is separate from permission for the browser that installed the app. On a managed device, ask the administrator if it is blocked.
3. Finish recordings and dictation. Choose **Install now** and confirm **Update** in Android. Reopen Transcriber and check the version. You can revoke the permission in Android’s **Install unknown apps** settings afterwards.

For an interrupted transfer, choose **Resume download**. The app can reuse a matching download for up to a day if it is still cached and GitHub supports resuming it. If verification fails, check again for an official build. Keep Android’s security protections enabled.

## Reset Transcriber

**Delete all data** permanently removes local notes, managed audio, saved keys, dictionary terms and preferences. Save any [notes](#copy-share-and-export) and [dictionary entries](#import-and-export-a-dictionary) you need first. Original files, exports and provider accounts remain. To invalidate a key, [revoke it with your provider](provider-setup.md#rotate-or-revoke-a-key).

Open **Settings → General → Privacy**, select **Delete all data** and confirm. The app closes. Reopen it to start setup again.
