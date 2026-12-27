# Using Transcriber

[Make a note](#record-a-note) · [Read a voice message](#read-a-shared-voice-message) · [Dictate](#dictate-into-another-app) · [Improve the text](#choose-how-to-clean-up-speech) · [Manage your data](#keep-or-remove-audio)

[Install Transcriber](../README.md#choose-your-download) and [connect one provider](provider-setup.md). Live transcription sends audio as soon as recording starts. [Check your choices](#choose-what-gets-sent) before recording or opening a file.

## Record a note

1. In **Transcripts**, choose **Record**. Allow microphone access if asked.
2. Speak when the timer starts. Use **Pause** and **Resume** for breaks.
3. Choose **Transcribe**. Your new note opens and appears in the list. You can read it while the summary finishes.

For a short note, hold **Record** and release to finish. Slide to pause if you need more time. Use the trash button to discard the take.

## Import an audio file

Choose **Import** and select one audio file. Processing starts immediately and the original stays where it is. You can import without microphone access.

- **File too large?** Split it into shorter recordings. The app accepts up to 100 MiB. For OpenAI file transcription, the 25 MB limit applies after the app compresses eligible WAV files. Other size and duration limits depend on your provider.
- **File missing from the picker?** Check the format. Supported types include MP3, M4A, WAV, FLAC, MP4, MPEG, MPGA, OGG, Opus and WebM.
- **Android recovered an interrupted selection?** Check the providers shown. Choose **Process audio** to send the file or cancel to leave it untouched.

## Read a shared voice message

1. In the other app, select one audio message. Choose **Share → Transcriber** or **Open with → Transcriber**.
2. The message opens and processing starts. Read **Transcript** or choose **Overview** for the short version.
3. Choose **Save** to keep the note. For a one-time read, close the preview. On Android you can swipe down or use Back.

Closing the preview stops remaining work. It cannot recall data already sent. If saving fails, choose **Save** again. The app can retry the save without resending the audio.

<details>
<summary>Preview a message and save it to your library</summary>

<p align="center">
  <img src="assets/share-note.png" width="36%" alt="Shared voice message with Save below the overview">
  <img src="assets/detail.png" width="36%" alt="A saved note with a checklist you can tick off">
</p>

</details>

## Read, replay and share

Use the magnifying glass in **Transcripts** to search titles. Open a note and choose **Play** to check a name, date or number. Drag along the wave to skip ahead. [No player?](#keep-or-remove-audio)

On a tablet or computer, select a note on the left. Drag the divider to resize the list. Double-tap or double-click to reset it. With the divider focused, use the arrow keys to resize and Enter to reset.

![Tablet showing a list of notes and a selected note with a checklist](assets/split.png)

### Summaries and tasks

- **Overview** shows the AI summary, key points and to-dos. Tick an item in a saved note to mark it done. Check important details against the original.
- **Transcript** shows the full text. If you have started reading, a dot on **Overview** tells you the summary is ready.
- **Summarize transcript** sends the text to the provider shown. You can use it without the audio. If it fails, you keep the transcript. **Retry summary** sends the text again and may cost extra.

### Copy, share and export

| To send… | Choose |
| --- | --- |
| Just the words | **Copy transcript**, then paste into another app. |
| The note with its summary and checklist | **Share note**, then choose a destination. If sharing is unavailable, choose **Copy text**. |
| A text file | **Save as file**, then choose a folder. |

### Delete a note

Choose **Delete** and confirm. You have five seconds to choose **Undo**. This restores up to 20 recent deletions together. Closing the notice makes the deletions permanent. Original imports and exports remain.

## Keep or remove audio

Under **Settings → General → Privacy**, leave **Delete audio copy** off to replay new notes. Turn it on to remove the app’s copy after successful processing. Earlier notes and original files stay as they are.

## Dictate into another app

Use dictation to write a message without saving a note or an audio file. Place the cursor where the words should go, or select the text you want to replace. The selection stays in place until the dictation is ready. Discarding leaves it intact. Protected fields such as passwords can block dictation.

**Keep screen on while dictating** is on by default. Change it during setup or in **Settings → Dictation** on desktop. On Android, **Dictation keyboard** and **Dictation pill** share the same switch. Changes apply to the next dictation.

Transcriber asks the system to keep the screen on through pauses and final processing. The request ends when dictation finishes or is discarded. An idle keyboard or pill does not keep the screen on. Manual locking and device policies still apply. On Linux, support depends on the desktop session.

**On Windows or Linux**, press **Ctrl+Shift+D**, speak, then press it again. You can also hold the shortcut and release to finish. If no field is ready when you stop, you have five minutes to select one and confirm insertion. [Set up desktop dictation](desktop.md#dictation).

### Android dictation

Use the Transcriber keyboard in either [Android edition](../README.md#choose-your-apk). To keep your usual keyboard, choose the floating microphone in Full on Android 13 or later. Keep the field and the selection unchanged while you speak. With just a cursor, the keyboard can show live drafts in the field. With text selected, it waits for the final result.

### Use the Transcriber keyboard

1. Open **Settings → Dictation keyboard**. Allow microphone access. Choose **Open keyboard list**, enable Transcriber in Android and return.
2. Tap **Choose keyboard** and select Transcriber.
3. Tap a text field in another app. Tap **Start dictation**, speak and tap **Stop**. You can also hold the button and release to finish.
4. Check the text. Tap **Previous keyboard** to switch back.

<p align="center">
  <img src="assets/keyboard.png" width="360" alt="Transcriber keyboard while dictating with Previous keyboard at the top left and Stop between discard and pause">
</p>

### Keep your current keyboard

1. Open **Settings → Dictation pill** in Full. Allow microphone access.
2. Tap **Open Accessibility** and find the service shown in Transcriber. If the only switch is **Shortcut**, use it to turn on the service. Read the Android warning before you confirm. This lets the pill detect the field type and insert text.
3. Tap a text field. Tap the microphone above your keyboard, speak and tap the square to insert the final text. Drag the pill to move it.

The pill keeps live drafts above the keyboard. Switching fields or choosing **Discard** cancels the take without inserting it. Hiding the on-screen keyboard also cancels it unless you use a physical keyboard. Audio already sent stays with the provider subject to its retention policy.

<p align="center">
  <img src="assets/keyboard-ready.png" width="36%" alt="Dictation keyboard with microphone, keyboard and selection steps complete">
  <img src="assets/pill.png" width="36%" alt="Dictation pill with Accessibility enabled and controls for its position">
</p>

### What changes while I speak?

With a cursor, the keyboard can show a draft in the field. With a selection, the keyboard waits for the final text. The pill shows drafts in the floating window. With **Live dictation**, words can appear and change while you speak. With **Live audio**, your provider may wait for a pause or the end of the recording to return text. **Send after recording** waits until you finish to send audio.

### If Android dictation stops

- Check microphone access in Android settings. Keep the on-screen keyboard open and the same field selected.
- If the live connection drops during a manual pause, choose **Resume** to reconnect. If any earlier words remained unconfirmed, your selection stays in place even after you dictate more. Start a new dictation to replace it.
- You can pause manually for as long as you need while the session remains open. Resume, stop or discard when ready. Pauses do not count toward the eight minutes of active dictation.
- Dictation still stops after one minute without microphone data during capture or one minute on automatic pause after an audio interruption. If the connection fails at that point, the last draft cannot replace selected text.
- With a screen reader, use the pill’s actions menu to pause, resume or discard.

## Choose what gets sent

Open **Settings → Model selection**. Tap the name under **Speech to text** to choose how the app transcribes recordings, files, shared audio and dictation. **Summary** controls automatic summaries of notes. Turn it off for just the transcript. [AI editing](#choose-how-to-clean-up-speech) has its own setting.

### Transcribe during recording

Live transcription starts automatically on compatible new setups. Your provider receives audio from the start, even if you cancel. Without live transcription, audio is sent when you finish. Files are sent as soon as you select, share or open them.

You can keep recording a note after the live portion ends. The app sends the remaining audio when you stop. If the live transcript is incomplete, retrying sends the entire recording and may cost extra.

### Choose a processing speed

Select the speed beside the model name. **Standard** uses the regular service. **Fast** and **Ultra Fast** may cost more. Tap an unavailable option to see why. Each task and model remembers its own speed.

## Choose how to clean up speech

Open **Settings → Cleanup & dictionary → Text cleanup**. Choose separately for **Recordings and audio files** and **Dictation in text fields**.

| Choose | When to use it |
| --- | --- |
| **Off** | Keep the words returned by the speech model, including any hesitations. |
| **Auto** | Let a compatible model skip filler words and follow spoken corrections, such as “Tuesday, no, Wednesday”. No extra editing request. |
| **AI editing** | Ask a second model to revise the text. It receives the text and dictionary even with summaries off. Each request can cost extra. |

### Format transcripts and dictation

Under **Text formatting**, try the three previews. **Default** keeps the returned layout. **Structured** can split speech into paragraphs and lists. **Markdown** includes symbols such as `##` and `-` in the text you copy or insert. This setting applies to new text only.

### Add names and technical terms

Open **Settings → Cleanup & dictionary → Dictionary**. Choose **+**, type the preferred spelling and confirm with the checkmark or Enter. Select a term to edit it. Use **×** to remove it and **Undo** to restore it.

Supported models receive these terms as spelling hints. Avoid sensitive information. You can save up to 200 terms of 48 characters each.

<p align="center">
  <img src="assets/cleanup.png" width="36%" alt="Separate cleanup choices for notes and dictation with an example of a spoken correction">
  <img src="assets/dictionary.png" width="36%" alt="Personal dictionary with editable names and buttons to add, search and manage terms">
</p>

### Import and export a dictionary

- To add several terms, paste one per line in the add field. For a file, choose **⋯ → Import from file**. Use TXT or CSV without a header, up to 64 KiB. Put quotes around names with commas.
- Review the preview. Use **×** to skip a term, then **Import**. The app skips duplicates.
- Choose **⋯ → Export to file** to save the full list as TXT or CSV. Exports are plain text. Keep them somewhere private.

## Change the look and language

Under **Settings → General**, use **Appearance** for light or dark mode and the app color. Under **Language & region**, choose **App language** for menus and **Audio language** for what you speak. Leave the latter on **Auto** or pick the main language if you mix languages.

### Choose which tips appear

In a tip’s **⋯** menu, choose **Later** or **Never show again**. Manage all tips in **Settings → General → Feature tips**.

## Update Transcriber

Open **Settings → Updates**. Use **Check GitHub** or the refresh button. Finish any recordings before installing. [Windows and Linux updates](desktop.md#updates-and-removal).

### Android updates

Choose **Download**. If interrupted, choose **Resume download**. After verification, choose **Save to Downloads**, then **Open Downloads**. Android opens the folder in a compatible files app or asks you to choose one. If the folder cannot be opened, Transcriber tries the system downloads view. On Android 8 and 9, choose **Choose location** and open that folder in your files app.

Open the APK with the name shown in Transcriber and confirm **Update** in Android. Android may ask whether your files app can install apps. Keep Transcriber installed to preserve your notes. If you need another copy, choose **Save again** from the three-dot menu beside **Open Downloads**. You can delete the saved APK after updating.

## Reset Transcriber

**Settings → General → Privacy → Delete all data** permanently removes local notes, audio copies, keys, terms and preferences. [Export your notes](#copy-share-and-export) and [dictionary](#import-and-export-a-dictionary) first. Original files, exports and provider accounts remain. [Revoke a key with its provider](provider-setup.md#rotate-or-revoke-a-key) if you need to invalidate it.
