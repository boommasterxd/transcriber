# Using Transcriber

[Install and connect a provider](../README.md#get-started) · [Get an API key](provider-setup.md) · [Check file limits](configuration.md#audio-formats-and-limits)

## Choose what gets sent

Open **Settings → Model selection** before your first import. The provider under **Speech to text** receives your audio. **Summary** is on by default and sends the transcript to the provider shown on that row. Turn it off for a transcript alone. The logo beside each provider identifies who handles that step.

Tap a model row, choose a connected provider and tap a model to save it. To use a second provider, connect its key under **Settings → Providers & API keys** first. If a model is missing, use **Refresh models**. Availability depends on your account.

Gemini lists higher model versions first. OpenAI lists models by creation time, newest first. The checkmark stays on your saved model when the list refreshes.

### Choose a processing speed

Tap the **model name** or arrow to change models. Tap the **speed label** just before the arrow to change speed for that task. On narrow screens, **Standard** can appear as **Std.**

- **Standard** uses the provider’s regular service. It has no lightning symbol.
- **Fast** has one lightning bolt. **Ultra Fast** has two. Both can cost more and may require an eligible account.
- Tap a grey speed label to find out why a faster option is unavailable.

<p>
  <img src="assets/models.png" width="38%" alt="Model selection with Ultra Fast enabled only for summaries">
  <img src="assets/speed.png" width="38%" alt="Summary speed menu with Standard, Fast and Ultra Fast">
</p>

A paid speed applies only to the selected task, provider and model. Switching models does not carry it over. Switching back restores it until you save another speed for that task. Choose **Standard** to reset it. Speed settings do not change when the keyboard or pill sends audio.

## Get audio into the app

| Source | How to start | Where the result goes |
| --- | --- | --- |
| Microphone | Tap **Record**. On first use, read the microphone explanation and tap **Allow microphone**. Recording starts once permission is granted. Tap **Pause** to take a break or **Transcribe** to finish and send the recording. | The app saves the note and opens it. |
| File on your device | Tap **Import** and select one audio file. Processing starts immediately. | The app saves the note and opens it. |
| Voice message or external file | In the other app, share one audio file to **Transcriber** or choose Transcriber in Android’s **Open with** menu. Processing starts immediately. | Tap **Save** to keep the result. At the top, swipe down or use Android Back to leave without saving. |

With microphone access enabled, you can also hold **Record** while speaking. Slide to the pause icon to take a break, or lift your finger to start transcription immediately. After any pause, tap **Resume** to record hands-free or hold it and release to transcribe. The pause icon appears opposite your finger so you can slide to it again.

In the tablet split view, the recording controls stay at the bottom of the sidebar. The timer and waveform appear on the right, where you normally read a note.

Only recording and dictation need microphone access. If Android interrupted the file picker and Transcriber recovers your selection, check who receives the audio and, if enabled, who handles text cleanup and summaries. Tap **Process audio** to continue. Cancelling leaves the original file alone.

If a recording reaches its limit, tap **Transcribe** to process what you captured or **Discard** to remove it. Closing a processing view can stop further work, but cannot recall audio already sent to a provider.

### Read a shared voice message

You can read the message while the summary is in progress. If you scroll or select text, a dot beside **Overview** tells you when it’s ready. Tap **Save** before leaving to keep the message in your library.

<p>
  <img src="assets/share-reading.png" width="31%" alt="Transcript available while the summary is being generated">
  <img src="assets/share-note.png" width="31%" alt="Overview with key points and tasks">
  <img src="assets/share-text.png" width="31%" alt="Transcript tab in the same panel with audio playback and Save">
</p>

## Read, replay and share

The **Undo** arrow in the notification restores up to 20 consecutive transcript deletions together. Closing the notice finalizes the deletions. If you delete more than 20 transcripts in a row, the oldest deletion becomes permanent.

Tap the magnifying glass in **Transcripts** to search by title. Use **Clear search** to restore the full list and keep the search field open. Tap **×** to close the field. On a wide tablet, select a note on the left to read it alongside the list.

![Dark tablet layout with the transcript library beside a saved note](assets/split.png)

- You can read the transcript while the summary is being written. Closing the preview during processing cancels the job.
- In the tabbed view, **Overview** opens automatically when it’s ready. If you’ve scrolled, selected text, copied or shared the transcript, **Transcript** stays open. A dot marks the new overview until you open it. This also applies when you request a summary later.
- **Overview** shows the AI summary, key points and tasks when available. In a saved note, tap a checkbox to mark a task complete.
- When there’s enough room, the player and overview appear on the left and the transcript on the right. Each side scrolls independently. In narrower windows or at larger text sizes, switch between **Overview** and **Transcript** below the player. Without an overview, the full transcript is already visible.
- Without an overview, tap **Summarize transcript** to send the text to the provider shown on the button. This works even if the audio was deleted. Stop the request with the stop button. Automatic summaries stay off if you disabled them.
- If the summary fails, you can still read the transcript. Tap **Retry summary** to send the text again. In a shared preview, tap **Save** to keep it. If saving fails, tap **Save** again to retry the local save without sending the audio again.
- Tap play to listen to retained audio. Drag across the waveform to seek. The played portion uses your accent color and the remaining audio stays gray.
- **Copy transcript** copies only the spoken text. To copy an excerpt, select it and tap **Copy**.
- **Share note** opens Android’s share menu with the title and transcript, plus any summary, numbered key points and tasks with their completion status. Known AI-generated sections are labelled. Apps that support Markdown can display the bold headings and lists. Other apps show the Markdown as text.

## Keep or remove audio

Open **Settings** on a phone or **Settings → General** on a tablet. Under **Privacy**, enable **Delete audio copy** to remove the app’s working copy after successful processing. This applies to new processing. Leave it off to replay audio from saved notes. External originals stay with their source app.

## Dictate into another app

Both [editions](../README.md#choose-your-apk) include the Transcriber keyboard. Full also offers the floating pill. The pill appears with other software keyboards. The Transcriber keyboard has its own controls. Only the pill requires Android Accessibility.

Both settings pages show **Default transcription model**. Tap the model to change it across the app, including recordings, imports and shares. The change applies to the next dictation. The keyboard and pill can use a matching live version from the same provider. This includes **Gemini Transcribe 1**, **Gemini 3.5 Transcribe** and **GPT Transcribe**. Files and recordings keep the selected file model. Long-press a name in the picker to see its exact identifier.

With **Auto** selected, the Transcriber keyboard shows a draft as you speak. Gemini Transcribe Live can revise earlier words in that draft when you pause. For example, say “Tuesday” and then “change Tuesday to Wednesday”. Only the current dictation is editable. The floating pill can only append confirmed phrases. GPT Live Transcribe finalizes individual phrases during pauses.

| Model label | When audio is sent |
| --- | --- |
| **Live check on start** | The app checks support before recording. The check sends no audio or personal text. If supported, audio streams while you speak. |
| **Live audio** | The provider accepts streaming audio. The app has yet to observe when this model returns text. |
| **Live audio · Segments** | Audio streams while you speak. Text usually appears when you pause. The pill inserts confirmed phrases only. |
| **Live dictation** | Audio goes to the provider as you speak. With some models, the keyboard updates the text when you pause. The pill inserts each confirmed phrase while you dictate. Cancelling leaves inserted text in place. Discarding cannot recall audio already sent. |
| **Send after recording** | Audio stays in memory until you stop or reach a limit. Discard beforehand to send nothing. |

Dictation ends after eight minutes, one minute paused or one minute without microphone data. No local audio file or summary is created. Passwords and other protected fields block dictation.

### Keep your current keyboard

This option requires **Full** on Android 13 or later. If Google Play Protect blocks Full, use Standard with the Transcriber keyboard.

<img src="assets/pill.png" width="300" alt="Dictation pill setup with microphone permission granted and Accessibility still to enable">

1. On Android 13 or later, open **Settings → Dictation pill**, check the selected model and tap **Allow microphone** if prompted. Choose **While using the app**.
2. Tap **Open Accessibility**. In the installed or downloaded apps list, open the service named on the setup screen, usually **Transcriber · Dictation pill**. Enable the service, review Android’s warning and return to check both green checkmarks. The optional Android accessibility shortcut starts and stops dictation while the pill is visible. If Android restricts a downloaded APK, expand the help below the button and verify the source before allowing restricted settings in App info.
3. Focus an ordinary text field. Drag immediately to move the pill, or use **Settings → Dictation pill → Position** to choose a position or reset it. The pill remembers its position. Tap the microphone and start speaking when the square appears. Tap pause to take a break or the square to finish. If you hold the microphone, slide to the pause icon for a break or release to finish. After any pause, tap or hold the play button to continue.
4. During live dictation, tap **×** to cancel. Edit any text already inserted in the receiving app. For other models, tap the bin before stopping to discard the audio. Switching fields or closing the keyboard cancels the session. To turn off the pill, switch it off in Transcriber or Android Accessibility.

**Hardware keyboard.** Keep the on-screen keyboard visible when a physical keyboard is connected. In Android's [Switch Access settings](https://support.google.com/accessibility/android/answer/6301490), assign separate hardware keys to **Next** and **Select** and enable scanning. Keep the editor active. Start or stop with the existing accessibility shortcut. Use **Next** to highlight the pill's pause, resume or discard control and **Select** to activate it. Discarding live dictation leaves previously inserted words in the editor. Availability and menu names depend on the Android device.

The service checks the keyboard and field type locally. It never reads the existing text or uses the clipboard to insert your words. Some editors do not accept Android’s direct text insertion.

### Use the Transcriber keyboard

1. Open **Settings → Dictation keyboard**. Grant microphone access if needed. Tap **Open keyboard list**, enable Transcriber and return. Then tap **Choose keyboard** and select Transcriber. The app checks each step when you return.
2. Open a supported text field in another app. Switch to Transcriber if needed and tap **Start dictation**.
3. Speak and tap **Stop**, or hold the microphone while speaking and release it to finish. To take a break, tap pause or slide to the pause icon while holding. Tap or hold the play button to resume the same dictation. Review the text before sending it. Use **Previous keyboard** to switch back.

<p>
  <img src="assets/keyboard-ready.png" width="48%" alt="Start dictation on the Transcriber keyboard">
  <img src="assets/keyboard-active.png" width="48%" alt="Pause or stop a live dictation">
</p>

If microphone access is blocked, open **App settings → Permissions → Microphone** and allow access while using the app. You can still read saved notes and import audio without microphone access.

With TalkBack and a hardware keyboard, focus the dictation pill and use the Actions menu to pause, resume or discard. If live dictation loses its connection and the audio buffer fills, recording pauses. After reconnection, resume and repeat any missing words.

## Add names and technical terms

Open **Settings → Cleanup & dictionary → Dictionary**. Type the spelling you want and tap **+** or confirm on the keyboard. To add several terms, paste a list with one entry per line. The dictionary accepts up to 200 entries, each up to 48 characters long. Avoid the angle brackets `<` and `>`. Use the magnifying glass to search, tap a term to edit it or tap the minus icon to remove it. Tap the **Undo** arrow in the notification to restore a removed entry.

The app saves your list on the device. Supported models receive it as a spelling hint for new recordings, imports, shares and dictation. Suggestions can improve recognition, but a model can still mishear a word. Whisper accepts a shorter list. OpenAI diarization models skip hints during recognition.

## Choose how to clean up speech

Open **Settings → Cleanup & dictionary → Text cleanup**. Choose separately for **Recordings and audio files** (including shared audio) and **Dictation in text fields** (the keyboard and, in Full, the dictation pill). Changes apply to the next session. Existing notes keep their text.

| Mode | What happens |
| --- | --- |
| **Off** | Keeps the provider's transcript. This is the default for recordings and files. |
| **Auto** | Removes common filler sounds without an additional request. Supported models can also handle spoken corrections. This is the default for dictation. |
| **AI editing** | Sends the recognized text and dictionary to the extra model shown before you enable it. Cleanup runs before summarization and adds processing time. Long recordings and live turns can incur multiple charges, even with summaries off. |

Enable **AI editing** for at least one group, then open **Settings → Model selection → AI editing**. Choose a text model from any connected provider and confirm. The model applies to both groups if you enable AI editing for both. The picker is disabled when neither group uses AI editing. Your summary model stays unchanged.

If an edit fails, Transcriber keeps the original text for that request. Check names, numbers and corrections before sending a message. Cancelling live pill dictation leaves text already inserted in place.

<p>
  <img src="assets/dictionary.png" width="38%" alt="Dictionary search, term count and removal controls">
  <img src="assets/cleanup.png" width="38%" alt="Independent cleanup settings for recordings and dictation">
</p>

## Choose which tips appear

Once a week the library can show tips for features you have yet to set up. Swipe left or right or use the arrows to switch tips. The left and right arrow keys also work when the stack has focus. Tap the front card to open its settings. A single tip has no page controls.

Open the three-dot menu and choose **Later** to hide the tips for this visit or **Never show again** to hide just that tip. Under **Settings → Feature tips** (on tablets, **Settings → General**), turn all tips off or change them individually. These switches only control tips.

## Change the look and language

Under **Settings** on phones or **Settings → General** on tablets, choose **System**, **Light** or **Dark** under **Appearance**. Under **Accent color & app icon**, choose Violet, Blue, Emerald, Amber, Magenta or Wine red. Android controls the launcher icon shape and may take a moment to refresh it.

<p>
  <img src="../assets/images/launcher/violet.png" width="48" alt="Violet">
  <img src="../assets/images/launcher/blue.png" width="48" alt="Blue">
  <img src="../assets/images/launcher/emerald.png" width="48" alt="Emerald">
  <img src="../assets/images/launcher/amber.png" width="48" alt="Amber">
  <img src="../assets/images/launcher/magenta.png" width="48" alt="Magenta">
  <img src="../assets/images/launcher/wine.png" width="48" alt="Wine red">
</p>

On first use, Transcriber starts in German if German is the primary language on your device. Otherwise it starts in English. You can switch languages during setup or under **Language & region → App language**. The app remembers your choice. **Audio language** is a separate setting for the speech you want to transcribe. Leave it on **Auto** for automatic detection.

## Update Transcriber

Updates keep your installed edition. To switch editions, see [Choose your APK](../README.md#choose-your-apk).

After setup, the main app checks GitHub for stable releases and release notes on launch by default. Opening **Settings → Updates** also checks if there is no result or the last successful check was at least five minutes ago. An ongoing download or installation takes priority. The check runs silently. When an update is available, tap **View update** in the notification. Your installed version appears below the app name.

Tap **What’s new?** or a version in the list to read its release notes before downloading. Transcriber keeps GitHub’s category headings and change titles but hides the author names and pull request numbers GitHub appends to each entry. **View on GitHub** opens the full release in your browser.

1. Tap **Download**. You can switch apps while Android downloads the APK. When you return, Transcriber checks the downloaded file and offers the next step. **Cancel** discards the download.
2. If Android asks for permission, tap **Android settings**, enable **Allow from this source** for Transcriber and return. This permission is separate from permission granted to a browser for your first install. If your device is managed and the control is blocked, ask your administrator.
3. Finish any recordings or dictation. Tap **Install now** and confirm **Update** in Android. Reopen Transcriber to check the installed version. You can revoke the permission in Android’s **Install unknown apps** settings afterwards.

If Android stops the download or you lose your connection, open **Settings → Updates** and tap **Resume download**. Transcriber reuses the saved portion when GitHub supports resuming it. The app can reuse a matching APK from its private cache for up to a day. Android can clear this cache sooner when storage runs low.

Turn off **Check for updates** during setup or on the Updates screen to stop automatic checks. Use **Check GitHub** or the refresh icon to check manually. Sharing, opening audio, dictation and returning to the app from the background do not trigger checks. The installer only accepts official builds. If verification fails, check again before retrying and keep Android’s security protections enabled.
