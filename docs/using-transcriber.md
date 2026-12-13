# Using Transcriber

[Install and connect a provider](../README.md#get-started) · [Get an API key](provider-setup.md) · [Check file limits](configuration.md#audio-formats-and-limits)

## Choose what gets sent

Open **Settings → Model selection** before your first import. The provider under **Speech to text** receives your audio. **Summary** is on by default and sends the transcript to the provider shown on that row. Turn it off for a transcript alone. The logo beside each provider identifies who handles that step.

Tap a model row, choose a connected provider and tap a model to save it. To use a second provider, connect its key under **Settings → Providers & API keys** first. If a model is missing, use **Refresh models**. Availability depends on your account.

Tap the **speed label** beside a model to choose **Standard**, **Fast** or **Ultra Fast** where supported. Faster modes can cost more. The choice applies to that task, provider, and model.

## Text and dictionary

Open **Settings → Text & dictionary → Dictionary** to add names or specialist terms. To add several at once, paste one per line. Tap a saved term to edit it or the minus icon to remove it. Compatible transcription models receive these terms as spelling hints for recordings, files and dictation.

Under **Cleanup**, choose a mode for **Recordings & files** and a separate mode for **Keyboard & pill**. **Auto** is the default for dictation and removes common filler sounds without an additional request. **Advanced** sends the transcript and dictionary to the provider shown before confirmation. Longer recordings and multiple live segments can incur several charges. In **Model selection**, both groups share the selected cleanup model and speed when using Advanced. Changes apply to the next session.

## Get audio into the app

| Source | How to start | Where the result goes |
| --- | --- | --- |
| Microphone | Tap **Record** and allow microphone access. Tap **Transcribe** when you are done, or hold **Record** and release to transcribe. | The app saves the note and opens it. |
| File on your device | Tap **Import** and select one audio file. Processing starts immediately. | The app saves the note and opens it. |
| Voice message or external file | In the other app, share one audio file to **Transcriber** or choose Transcriber in Android’s **Open with** menu. Processing starts immediately. | Tap **Save** to keep the result. Swipe the panel down or use Android Back to leave without saving. |

Only recording and dictation need microphone access. If Android interrupted the file picker and Transcriber recovers your selection, check who receives the audio and, when enabled, who handles cleanup and summarization. Tap **Process audio** to continue. Cancelling leaves the original file alone.

While Transcriber is opening audio from another app, tap the close icon to cancel. If the file cannot be opened, close the message, check the file and share it again from the source app.

Tap **Pause** while recording or slide to the pause icon while holding. While paused, tap **Resume** to keep recording or hold **Resume** and release to transcribe. You can slide to pause again while holding **Resume**.

If a recording reaches its limit, tap **Transcribe** to process what you captured or **Discard** to remove it. Closing a processing view can stop further work, but cannot recall audio already sent to a provider.

## Read, replay and share

Search **Transcripts** by title. On a wide tablet, select a note on the left to read it alongside the list.

![Dark tablet layout with the transcript library beside a saved note](assets/split.png)

- Read the transcript as soon as speech recognition finishes, while the automatic summary is still being written. In a shared preview, **Save** becomes available when processing finishes.
- **Overview** shows the AI summary, key points and tasks when available. In the single-column reader, scrolling, selecting, copying or sharing the transcript while a summary runs keeps the transcript open. A dot marks the new overview until you open it. With room for two columns at your text size, the overview and transcript scroll independently. In a saved note, tap a checkbox to mark a task complete.
- Without an overview, tap **Summarize transcript** to send the text to the provider shown on the button. This works even if the audio was deleted. Stop the request with the stop button. Automatic summaries stay off if you disabled them.
- If the summary fails, you can still read the transcript. Tap **Retry summary** to send the text again. In a shared preview, tap **Save** to keep it. If saving fails, tap **Save** again to retry the local save without sending the audio again.
- Tap play to listen to retained audio. Drag across the waveform to seek. If the file is unavailable, use **Retry** to check whether the file is accessible again.
- Long-press transcript text to select an excerpt and tap **Copy**. **Select all** includes the entire transcript, even in a long note. You can also use Ctrl+A and Ctrl+C when the transcript has keyboard focus.
- In a saved note, use **Copy transcript** for the text alone or **Share note** to open Android’s share menu. After deleting a note, tap **Undo** in the message to recover it.

## Keep or remove audio

Open **Settings** on a phone or **Settings → General** on a tablet. Under **Privacy**, enable **Delete audio copy** to remove the app’s working copy after successful processing. This applies to new processing. Leave it off to replay audio from saved notes. External originals stay with their source app.

## Dictate into another app

The dictation keyboard and pill use the transcription model selected in Settings. Models marked **Live dictation** send audio as you speak. Other models send audio when you stop or reach the time limit. Discarding before upload clears the buffered audio. Dictation creates no local audio file or summary, and protected fields block dictation.

### Keep your current keyboard

1. On Android 13 or later, open **Settings → Dictation pill**. Grant microphone access, then tap **Open Accessibility** and enable the Transcriber service named on the setup screen.
2. Focus an ordinary text field. Tap the microphone to start speaking. Tap pause to take a break or stop to finish. You can also hold the microphone, slide to pause or release to finish. Tap or hold the play button to continue.
3. Drag the pill to move it, or use **Position** in its setup page. You can turn the pill off there or in Android Accessibility.

During live dictation, the pill inserts each confirmed phrase while you speak. Cancelling leaves text already inserted in place. With buffered dictation, use the bin before stopping to discard the audio. Changing fields or closing the keyboard cancels the session.

### Use the Transcriber keyboard

1. Open **Settings → Dictation keyboard**. Grant microphone access, tap **Open keyboard list** and enable Transcriber in Android. Return, tap **Choose keyboard** and select Transcriber.
2. Focus a supported text field. Tap the microphone, speak and tap **Stop**. To use the hold gesture, hold the microphone and release to finish or slide to pause. Tap or hold the play button to continue.
3. Review the text before sending it. Tap **Previous keyboard** to switch back.

Dictation ends after eight minutes, one minute paused or one minute without microphone data.

## Change the look and language

Under **Settings** on phones or **Settings → General** on tablets, choose **System**, **Light** or **Dark** under **Appearance**. Pick one of five colors under **Accent color & app icon**. Android controls the launcher icon shape and may take a moment to refresh it.

<p>
  <img src="../assets/images/launcher/blue.png" width="48" alt="Blue">
  <img src="../assets/images/launcher/violet.png" width="48" alt="Violet">
  <img src="../assets/images/launcher/emerald.png" width="48" alt="Emerald">
  <img src="../assets/images/launcher/amber.png" width="48" alt="Amber">
  <img src="../assets/images/launcher/magenta.png" width="48" alt="Magenta">
</p>

Under **Language & region**, choose English or German for **App language**. **Audio language** is a separate setting for the speech you want to transcribe. Leave it on **Auto** for automatic detection.

## Manage feature tips

The library can suggest one feature per week. Use the tip’s action to open the corresponding setting, or use its three-dot menu to choose **Later** or **Never show again**. In Settings, use **Feature tips** to control all suggestions or individual topics. On tablets, **Feature tips** is in the **General** pane. These switches only control suggestions.

## Update Transcriber

After setup, opening the main app checks GitHub for stable releases by default. Tap **View update** on the notice, or open **Settings → Updates**. Your installed version appears below the app name. Tap **What’s new?** or a version in the list to read its release notes in Transcriber before downloading. **View on GitHub** opens the full release in your browser.

1. Tap **Download**. You can switch apps while Android downloads the APK. When you return, Transcriber checks the downloaded file and offers the next step. **Cancel** discards the download.
2. If Android asks for permission, tap **Android settings**, enable **Allow from this source** for Transcriber and return. This permission is separate from permission granted to a browser for your first install. If your device is managed and the control is blocked, ask your administrator.
3. Finish any recordings or dictation. Tap **Install now** and confirm **Update** in Android. Reopen Transcriber to check the installed version. You can revoke the permission in Android’s **Install unknown apps** settings afterwards.

If Android stops the download or you lose your connection, open **Settings → Updates** and tap **Resume download**. Transcriber reuses the saved portion when GitHub supports resuming it. The app can reuse a matching APK from its private cache for up to a day. Android can clear this cache sooner when storage runs low.

Turn off **Check for updates** during setup or on the Updates screen to stop automatic checks. Use **Check GitHub** or the refresh icon to check manually. Sharing, opening audio, dictation and returning to the app from the background do not trigger checks. The installer only accepts official builds. If verification fails, check again before retrying and keep Android’s security protections enabled.
