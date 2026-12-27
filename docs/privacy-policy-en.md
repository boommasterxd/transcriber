# Privacy policy for Transcriber

## Privacy at a glance

Transcriber is an app for recording, importing and transcribing audio on Android, Linux and Windows. The app stores your notes and settings on your device. For transcription, optional summaries and live dictation, it connects directly to the AI provider you choose. You use your own provider account. BoomApps does not receive recordings, transcripts, API keys or telemetry through the operation of the app.

[Controller and contact](#controller-and-contact) · [Your rights](#your-rights)

## Controller and contact

The controller for the activities of BoomApps described in this policy is BoomApps, Yannick Schäfer, Am Mäuerchen 12, 67591 Mölsheim, Germany. Send privacy and support inquiries to [yannickschaefer@boomapps.de](mailto:yannickschaefer@boomapps.de).

You or your organisation decide why you process content on your device and which AI provider receives it. BoomApps supplies the software and does not receive this content. Where you are the controller for personal data processing, you must determine the applicable legal basis beforehand.

## Data on your device

### Audio, notes and settings

#### Working copies

When you record audio, select an audio file, open one with Transcriber or share one to the app, Transcriber temporarily stores the audio on your device. Your original files stay in their original location. These working copies are used for processing and allow you to retry a failed operation. After 24 hours, the app removes unused working copies the next time it cleans up. If the cache needs more space, the app may remove unused copies sooner.

#### Saved notes

When you save a note, the app stores it and the transcript locally, along with any summary, key points and tasks. By default, it also keeps an audio copy for playback. In the privacy settings, you can choose to have the app delete the audio copy after successful processing for future operations.

If a summary fails, the app stores a local error code with the transcript. Older notes may still contain an error message with personal information from the provider's response.

Saved notes remain on your device until you delete them. When you delete a note, the app also deletes any associated error message. Once the deletion is final, the app removes the audio copy if it is no longer in use. If removal fails, the app tries again during later cleanups.

Choose “Delete all data” in Settings to reset Transcriber on this device. This deletes the app’s notes, transcripts, audio copies, settings, dictionary entries and locally stored API keys, along with local recovery data from older notes. On Android, it also removes older copies of shared audio files that remain in private app storage. Original files outside the app, exported files, external backups and data already sent to providers are unaffected. The keys remain valid with their providers.

#### Backups

The app excludes its data from new Android cloud backups and Android device transfers. Manage existing external copies and older system backups in the service that holds them or in Android.

On Linux and Windows, system backups may include app data. Your backup settings determine which copies are made and how long they are kept.

### Device access and providing data

The app reads and stores the settings, credentials and content it needs for the feature you request. Where section 25 of Germany's TDDDG applies to this device access, the technically necessary access is based on section 25(2)(2) TDDDG.

The app needs microphone access for new recordings and live dictation. On Android, you grant microphone permission for this purpose. You can still use saved notes without microphone access.

#### Providing data

The cloud feature you choose requires your own API key and the relevant audio recording or transcript text. You are under no obligation to provide these. Without them, the corresponding cloud feature cannot run. Summaries and live dictation are optional.

### Clipboard and sharing

When you copy, the app puts the transcript, the selected passage or the note text you chose to share on your device’s clipboard. Other apps with clipboard access can read and store that text.

When you share a note, the app you choose receives the title, transcript and, if available, the summary, key points and tasks, including their completion status. Known AI-generated content is labelled in the Markdown text.

You can also save the note text as a file. This copy stays in the location you chose when you delete the note in Transcriber.

### Dictation

The dictation keyboard and dictation pill use the selected model or a matching live variant from the same provider. When you start dictation, the microphone may begin recording while the app connects to the selected AI provider. The app briefly holds the start of the recording in memory while it verifies the connection.

When checking live dictation support, the app sends no audio, personal text or dictionary entries. It stores supported model features on your device to avoid repeated checks. It uses unconfirmed results for up to 24 hours and confirmed results without a fixed expiry date. Changing or removing the API key clears these details for that provider.

For live dictation, the app streams microphone audio to the selected provider during dictation. For other models, the app temporarily holds the audio in memory and sends it only when recording ends, including when the time limit is reached. If you discard the recording beforehand, no audio is sent in this case. The app does not create a local audio file for dictation. The recognized text appears in the active text field.

If you cancel live dictation, audio already sent may remain with the provider.

The receiving app's settings and privacy information govern what it does with the text after insertion.

#### Dictation keyboard on Android

The dictation keyboard uses cursor and selection positions to insert recognized text or delete a selection at your request. It does not read the contents of the text field when doing so.

If text is selected when you start live dictation, the keyboard replaces the selection only with the final dictation. If you cancel before then, the selected text stays in place.

If no text is selected, the keyboard sends the draft text to the active text field while you are still recording. If you cancel, Transcriber tries to remove its draft. The text may remain in the receiving app if Transcriber can no longer identify its draft reliably or the text field prevents removal.

#### Dictation pill on Android

To use the optional dictation pill, enable Transcriber’s accessibility service in Android. It checks the type of the active input field and whether the keyboard is visible on your device. It does not read existing text from the field.

During live dictation, you see a draft in the pill. The service inserts the text into the active field only after recording ends. If you cancel dictation before then, no text is inserted.

The app stores the pill’s position on your device. You can disable the service at any time in Android.

#### Dictation on Linux and Windows

Transcriber stores your dictation preferences on your device. New setups default to a global dictation shortcut, starting at login and running in the background when you close the window. Shortcuts registered with the operating system stay active until you quit the app. You can change the main shortcut, startup and background settings during setup and later in Settings. The microphone only turns on when you start a recording or dictate.

To deliver dictation to the correct field, Transcriber uses local focus notifications from the operating system while dictation is enabled. The app checks field properties, cursor position and selection without requesting the existing field text.

On GNOME, you can enable field detection across all apps in your user account. This accessibility setting affects other apps and stays on after you quit Transcriber. You can turn it off using GNOME’s “toolkit-accessibility” setting. To avoid a permanent change, you can instead start a supported app with accessibility enabled for one session.

During live dictation, you see the draft in the pill. Dictation continues when you switch windows or text fields.

When you stop, the app tries to insert the text in the original field. It may return focus to that field within the active window. If it cannot do so safely, it uses the eligible text field that was active when you stopped. If dictation stops automatically, the app inserts the text only if it can still confirm the original field and cursor position.

If there is no suitable field or the target changes before insertion, Transcriber keeps the final text in memory for up to five minutes. You can select a text field and confirm insertion or discard the text. Transcriber does not save this text as a note. Quitting the app discards any pending text.

#### Clipboard use when pasting on Linux and Windows

If direct insertion is unavailable, Transcriber can use the clipboard. This feature is on by default and can be turned off under “Dictation”. To restore the previous clipboard contents, the app may read text, formatting or images from the clipboard into memory. It temporarily places the dictation on the clipboard and then tries to restore the previous contents. On Linux, these contents may stay in memory until you copy something else or quit the app. The app does not send the previous contents to the AI provider. Other apps can read and store the dictation while it is on the clipboard.

If Transcriber recognizes a plain text copy as protected, for example from a password manager, it replaces the copy without asking when pasting via the clipboard. It does not read or restore the protected text.

For unprotected copies from a browser, Transcriber on Windows may also temporarily keep the source URL and the browser’s internal source identifiers in memory. The app uses them only to restore the clipboard with this information.

On KDE Plasma with Wayland, Transcriber may ask to replace the clipboard contents once. If you agree, you may lose the previous contents. Cancelling preserves them.

#### System permission for pasting on Wayland

On Linux with Wayland, you can grant keyboard input and clipboard access to paste into certain apps. The system dialog may call this remote control. Transcriber uses this permission only for pasting and requests no screen or mouse access. While permission is active, the system reports changes to the available clipboard formats. When the session ends, Transcriber discards the cached contents. On KDE, the app may keep the restored copy in memory beyond the end of the session until you copy something else or quit the app.

If your system supports it, Transcriber stores a permission token in the local keyring and can reuse it after a restart. If Transcriber saves the permission token, access ends after setup. Transcriber uses the permission again only for each paste operation. Without a saved token, the app waits up to two minutes for one paste. Access ends after pasting and attempting to restore the clipboard, when you quit the app or when you end the session under “Dictation”.

Turning off the feature or deleting all app data removes the local token. You can also revoke permission in system settings if your system supports this.

## AI providers

### Transcription and summaries

The app sends audio and language or model settings to your transcription provider.

Automatic summaries are on by default. After transcription, the app sends the text and selected settings to your summary provider for this purpose. You can turn off automatic summaries in Settings.

When automatic summaries are off, the app sends the text and selected settings to the displayed summary provider only if you request a summary for that individual transcript.

### Dictionary and text cleanup

The app stores your personal dictionary on your device. If the selected model supports it, the app sends the entries to your transcription provider during transcription.

When you import a dictionary, the app reads the words from the file you choose. After you confirm, it adds the new entries to your local dictionary. When you export your dictionary, the app saves the entries to a file in the location you choose. The import file and exported copies remain if you delete entries in Transcriber or delete all app data.

With advanced text cleanup, the provider you select for cleanup receives the recognized text and dictionary entries. You can choose a different provider for cleanup than for transcription or summarization. During live dictation, this may happen in segments. Text cleanup may incur additional charges.

If you choose “Structured” or “Markdown”, Transcriber formats the text on your device. If the model supports formatting instructions, the transcription or AI editing provider also receives a formatting hint as part of the existing request.

### When processing starts

Live transcription is on by default for supported models in new setups. When enabled, Transcriber sends audio to your transcription provider as soon as recording starts. The app may use a live variant of the selected model. If you cancel, data already sent may remain with the provider.

The app continues to record audio locally. The live connection lasts up to eight minutes. If you keep recording, Transcriber sends only the remaining audio as a file after you stop. If live transcription fails, the app sends the entire recording only if you choose to retry. This may incur additional charges.

Without live transcription, the app sends audio only when you choose “Transcribe” or release the button after holding it to record or resume recording. Pausing sends no audio.

When you select an audio file, open it with Transcriber or share it to Transcriber, processing starts automatically. You can see the selected recipients in Model selection. If an interrupted file selection is recovered, processing starts only after you confirm.

### API keys and connections

When you connect a provider, the app sends the newly entered API key to that provider for verification. It saves the key in secure device storage only after successful verification.

The app uses the stored key to authenticate with the provider when you test the connection again, retrieve the model list or submit processing requests. The provider also receives technical information about the connection, such as your IP address and the time of the request.

When you disconnect a provider, the app removes the key from this device. To invalidate the key with the provider, revoke it there as well.

Your agreement with your provider determines the roles and conditions for its processing. If you process other people's data for work, check what is required before recording or sending it. You may only record or share another person's privately spoken words if you have the necessary authority.

### OpenAI

#### Contracting party and data processing

Under its standard API terms, the contracting party for API customers based in the European Economic Area or Switzerland is OpenAI Ireland Ltd., 1st Floor, The Liffey Trust Centre, 117–126 Sheriff Street Upper, Dublin 1, D01 YC43, Ireland. The [Data Processing Addendum](https://openai.com/policies/data-processing-addendum/) applies to customer data that OpenAI processes on behalf of the API customer.

#### Training and retention

By default, OpenAI does not use API data to train its models. This may change if you opt in to sharing in your provider account.

OpenAI's API data controls state that it does not keep abuse monitoring logs for standard audio file transcription. It may keep these logs for up to 30 days by default for live transcription, live dictation, file transcription with certain audio models, summarization and advanced text cleanup. Account settings, legal requirements and specific safety cases can affect retention.

The app disables additional storage of responses by OpenAI for summarization, advanced text cleanup and file transcription with audio models whose responses could otherwise be stored. The rules for abuse monitoring logs still apply.

Depending on the model and account settings, OpenAI may [cache data derived from the beginning of your input for up to 24 hours](https://developers.openai.com/api/docs/guides/prompt-caching#data-retention) to process later requests that start the same way more quickly.

#### International transfers

OpenAI may process the data outside the European Economic Area, particularly in the United States. [OpenAI's privacy policy](https://openai.com/policies/eu-privacy-policy/) and [OpenAI's API data controls](https://developers.openai.com/api/docs/guides/your-data) explain account data, processing and retention. The international safeguards under the API agreement include the standard contractual clauses incorporated in that agreement.

### Google Gemini

For paid Gemini API services, your Google contracting entity depends on the billing address of your cloud project. Under the standard terms for Germany, it is Google Cloud EMEA Limited, 70 Sir John Rogerson’s Quay, Dublin 2, Ireland. For unpaid services, the [general API terms](https://developers.google.com/terms) name Google LLC in the United States unless additional terms specify otherwise.

Google processes account, billing and usage data separately under its [privacy policy](https://policies.google.com/privacy?hl=en).

Under the [Gemini API terms](https://ai.google.dev/gemini-api/terms), Google processes content from paid services under its [Data Processing Addendum](https://business.safety.google/processorterms/) and does not use that content to improve its products.

For users in the European Economic Area, Switzerland and the United Kingdom, Google's paid-service data use rules also apply to unpaid quota. Google requires active billing for API clients offered to users in those regions.

For paid services, Google may also process audio, uploaded files, text and responses outside the European Economic Area wherever Google or its subprocessors operate facilities. Depending on the recipient, a European Commission adequacy decision may apply, for example to transfers to [Google LLC](https://www.dataprivacyframework.gov/s/participant-search/participant-detail?hl=en&id=a2zt000000001L5AAI&status=Active) covered by its EU-US Data Privacy Framework certification. Where no such transfer mechanism applies, Google’s data processing terms provide for EU standard contractual clauses for these transfers. See [Section 10 and Appendix 3A](https://business.safety.google/processorterms/) for details and links to the safeguards.

#### Google abuse monitoring

For safety and abuse checks, Google retains inputs, context and responses for 55 days under its [abuse monitoring policy](https://aistudio.google.com/docs/usage-policies#how-we-handle-data). Authorized staff may review flagged content. Google may also process this data outside the European Economic Area. The terms include standard contractual clauses for relevant international transfers.

#### Temporary audio files at Google

Google says its [Gemini file service](https://aistudio.google.com/docs/files#delete-uploaded) automatically deletes uploaded audio files after 48 hours. Transcriber attempts to delete these files once processing has finished.

#### Google project logs and datasets

The app disables additional logging for each individual request for audio file transcription, summarization and advanced text cleanup. This does not change your Google Cloud project settings. Google’s [abuse monitoring](https://aistudio.google.com/docs/usage-policies#how-we-handle-data) is unaffected. Under [Google's project logging policy](https://aistudio.google.com/docs/logs-policy), entries stored in your project are marked for deletion after a maximum of 55 days, depending on the setting. Entries saved in datasets have no fixed retention period.

If you share such datasets with Google through your project, Google may use their content to improve its products and train its models. Human reviewers may read, annotate and process the shared inputs and responses. Google prohibits sharing personal, sensitive or confidential data, as well as data from apps available to users in the European Economic Area, Switzerland or the United Kingdom.

The [unpaid service terms](https://aistudio.google.com/docs/terms#data-use-unpaid) apply to datasets you voluntarily share with Google. These terms do not guarantee processing only in the European Economic Area.

#### Unpaid Gemini services

If you enrol your project in the [Contributor Tier](https://aistudio.google.com/docs/logs-policy#contributor-tier), the unpaid service rules apply only to participating models in that project. Google prohibits this option for apps available in the European Economic Area, Switzerland or the United Kingdom.

If you use Gemini outside the European Economic Area, Switzerland and the United Kingdom through an unpaid service, Google uses the content you submit and the responses to provide, improve and develop its products and services. Human reviewers may read, annotate and process the content and responses. Google prohibits submitting sensitive, confidential or personal information to these services.

Transcriber’s Gemini API key help explains how Google uses this data and what you can submit.

## Email inquiries

When you write to us, we process your email address, the content of your message and the information you provide voluntarily. We use these data to respond to your inquiry, investigate errors and handle security reports. Our legitimate interest in handling these inquiries is the legal basis under Article 6(1)(f) GDPR.

Providing this information is voluntary. We need a working contact address to reply.

Please do not send API keys, confidential recordings or complete transcripts in support inquiries.

We delete emails once we have finished dealing with the inquiry and no longer need them for that purpose. Where statutory retention obligations apply, we continue to store the data under Article 6(1)(c) GDPR until the applicable period ends.

### Hostinger Mail

We use Hostinger Mail to receive and deliver emails and filter spam. The service processes messages, addresses and technical delivery data.

[Hostinger privacy policy](https://www.hostinger.com/legal/privacy-policy)

#### Contracting party and email processing

For customers based in Germany, the [Hostinger Terms of Service](https://www.hostinger.com/legal/universal-terms-of-service-agreement) identify Hostinger International Ltd., 61 Lordou Vironos Str., 6023 Larnaca, Cyprus, as the contracting party. Hostinger processes customer data on our behalf under its [Data Processing Addendum](https://www.hostinger.com/legal/dpa).

#### Subprocessors, storage and transfers

Hostinger identifies Proofpoint, Inc., Cloudflare, Inc. and MailChannels Corporation as subprocessors for the mail service. According to the [Hostinger Mail documentation](https://www.hostinger.com/support/hostinger-mail-data-location-backups-and-subprocessors/), mailbox data and backups are stored in Germany and France.

Hostinger says it removes messages from the [spam and trash folders](https://www.hostinger.com/support/5240863-what-happens-to-emails-in-the-spam-folder/) after 30 days. Data from [deleted mailboxes](https://www.hostinger.com/support/1583466-how-to-restore-a-deleted-hostinger-email-account/) remains stored for recovery for 30 days after deletion.

For direct and onward transfers to countries outside the European Economic Area that are not covered by an adequacy decision, the Data Processing Addendum provides for the [EU standard contractual clauses](https://eur-lex.europa.eu/eli/dec_impl/2021/914/oj/eng) unless another recognized mechanism makes the transfer lawful.

## Technical logs and downloads

When you use cloud features, the app sends connection data directly to the API providers you choose. See [AI providers](#ai-providers) for information on abuse monitoring logs that can contain content and on the providers' privacy rules. BoomApps does not operate its own application server for these cloud features.

### Updates via GitHub

Automatic checks for new versions and release notes are on by default in new setups. Transcriber may contact GitHub when the app starts or when you open “Updates”. On Linux and Windows, it may also check when it starts in the background. You can turn off automatic checks during setup or under “Settings → Updates” and check manually at any time. GitHub receives technical connection data such as your IP address and the time of the request. Transcriber does not send recordings, transcripts or API keys during this check. The legal basis is our legitimate interest in informing you about available updates and security fixes (Article 6(1)(f) GDPR).

On Android, Linux and Windows, Transcriber downloads an update from GitHub to its local cache only at your request. GitHub receives technical connection data to deliver the update. The legal basis is our legitimate interest in providing the update you selected securely (Article 6(1)(f) GDPR). On Linux and Windows, Transcriber tries to remove earlier update files from its cache when it starts.

For version checks and downloads, GitHub (GitHub B.V. or GitHub, Inc.) processes connection data as an independent controller. GitHub’s [retention criteria](https://docs.github.com/en/site-policy/privacy-policies/github-general-privacy-statement#security-and-retention) also apply to these requests. GitHub processes data in the United States and elsewhere and identifies the [EU-U.S. Data Privacy Framework](https://www.dataprivacyframework.gov/participant/6174) or EU standard contractual clauses as applicable safeguards for [international transfers](https://docs.github.com/en/site-policy/privacy-policies/github-general-privacy-statement#international-data-transfers).

### Public pages on GitHub

When you visit the public repository, download the app or open this policy on GitHub, GitHub processes technical data as the platform provider. Examples include your IP address, the time of access and the pages requested. GitHub uses such data to provide the platform, keep it reliable and secure, and detect abuse, among other purposes. [GitHub's privacy statement](https://docs.github.com/en/site-policy/privacy-policies/github-general-privacy-statement) describes this processing. The [retention period](https://docs.github.com/en/site-policy/privacy-policies/github-general-privacy-statement#security-and-retention) depends on the purpose and any legal obligations. GitHub also retains data as needed to fulfil contractual obligations, resolve disputes or enforce agreements.

## Public bug reports

If you post a public bug report on GitHub, its contents and your account name may be publicly visible. BoomApps uses the information you voluntarily submit to investigate and resolve issues and handle follow-up questions. The legal basis is our legitimate interest in handling bug reports under Article 6(1)(f) GDPR. Public reports can remain in the project history for as long as they are needed to understand how issues were resolved. For confidential inquiries, use [our email address](mailto:yannickschaefer@boomapps.de).

GitHub processes platform data as an independent controller. The [information about GitHub’s international data transfers](#updates-via-github) also applies to public issue reports.

## Security in transit

Connections to API providers are encrypted in transit using TLS. The app protects API keys in secure device storage. Stored notes rely on your device's access controls.

## Your rights

Under applicable law, you have the right to access the personal data we process about you and to request rectification, erasure and restriction of processing. You have the right to data portability under the conditions set out in Article 20 GDPR. Where processing is based on consent, you can withdraw that consent at any time with effect for the future.

For data on your device, you can use the features provided by the app and your operating system. If your question concerns data held by an API provider, contact the controller responsible for your provider account. For data we process, you can reach us at [our contact address](mailto:yannickschaefer@boomapps.de).

### Right to object under Article 21 GDPR

Where processing is based on Article 6(1)(e) or (f) GDPR, you may object at any time on grounds relating to your particular situation. We stop the processing. We may continue only if we can demonstrate compelling legitimate grounds that override your interests, rights and freedoms, or if the processing is for the establishment, exercise or defence of legal claims.

You may object to processing for direct marketing at any time. After you object, the data concerned will no longer be processed for that purpose.

### Right to lodge a complaint

You have the right to lodge a complaint with a data protection authority. This can be the authority in your place of habitual residence, your place of work or the place of the alleged infringement.
