# Security and Privacy

## Protected Assets

- personal OpenAI and Gemini API keys
- audio recordings and imported/share working copies
- transcripts, summaries, points, to-dos and personal dictionary entries
- provider and model provenance
- the Drift database and Android signing material

## Trust Boundaries

External URIs, filenames, audio bytes, provider responses, legacy JSON, editor metadata, and model output are untrusted. OpenAI and Google are external API providers selected through the user's own account. Their privacy roles depend on the applicable terms and account. Model selection identifies the recipients of audio and optional transcript text. New file selections, opens and shares start processing automatically. An interrupted picker result requires confirmation after recovery. The share activity rejects restored launches and concurrent shares. Another app with a readable audio URI can still initiate a new transfer and incur provider charges. Each run uses a settings snapshot. Live keyboard dictation adds an Android editor boundary and sends microphone PCM to the selected live transcription provider while recording is active.

Dictionary entries stay in device secure storage between sessions. Compatible recognition requests include spelling hints. AI editing also sends recognized text and the dictionary to the selected cleanup provider, which can differ from both the transcription and summary providers. Users confirm this separately for files and dictation. Terms and model output are untrusted data. Review edited text before relying on it, especially names and numbers.

Dictionary import uses the system file picker and validates up to 64 KiB of UTF-8 text locally before showing new terms for confirmation. It does not start audio processing. Dictionary exports are plain-text copies at a user-selected destination outside managed storage. CSV export is unavailable for terms that begin with spreadsheet formula markers. TXT preserves the original spelling.

## Credentials

Keys are stored only in `FlutterSecureStorage` and authenticate requests in headers. Configured API endpoints use HTTPS. The provider-supplied Gemini upload URL has a separate validation boundary. Validation happens before persistence, and replacement preserves the previous key on failure. See [network controls](#network-and-resource-controls).

Capability checks run only at dictation start and exclude microphone samples, test audio, personal prompts and dictionary entries. Secure storage holds up to 256 model hints and 48 observed configurations per provider within 192 KiB. Each observation applies to the file and endpoint IDs, catalog revision, language, cleanup, surface and presence of vocabulary. No credential digest, transcript, editor ID or dictionary content is cached.

Confirmed capabilities and their endpoint mappings have no time limit. A refreshed listing invalidates observations for missing or changed routes. An explicit stream rejection clears that configuration's earlier stream observations. On read, explicit refusals expire after one hour and unverified catalog hints after 24 hours. At capacity, newer observations replace the oldest entries. Replacing or removing a key resets that provider's record and rotates a random generation token to reject late writes. Saving the same key preserves the record.

Live WebSocket handshakes authenticate through headers. The Dart controller releases the key-bearing configuration when a session ends. Keys are not placed in WebSocket URLs, events, logs, or editor content.

Provider response bodies are bounded and error messages are normalized, whitespace-limited, truncated, and redacted. For failed HTTP requests, the recording, import and share views show local guidance based on the status code. They do not display the provider's error body. The application does not log request headers, credentials, transcript bodies, or raw provider responses.

New summary failures retain the local `summary_failed` code alongside the transcript in the note database. Older notes may contain provider diagnostics, which can include personal information and receive the same local protection as transcripts. These details are removed with the note.

### Historical Scanner Exceptions

The historical exceptions for Google keys detected in `app/google-services.json` rely on the project owner's confirmation that the keys are no longer usable.

[`.gitleaksignore`](../.gitleaksignore) contains exactly three fingerprints, each bound to the complete immutable commit ID, path, `gcp-api-key` rule and line 18. These exceptions apply only to those historical findings. Default detectors still cover every path, including tests and Firebase configuration; later commits, other locations and current files receive no exemption. Do not replace these entries with path, rule or credential-pattern allowlists. Reassess them if the confirmation changes or scanner fingerprint semantics change.

The pinned Gitleaks release scans history and the current tree with these exceptions. Pull requests use the manifest, scanner policy, fingerprints, and regression suite from their exact base commit. Inline suppression comments are disabled. Scanner regressions check that the exact historical fingerprint is ignored and that the same synthetic credential in a later commit still fails. See [code quality](code-quality.md#ci-helper-regressions) for scanner commands.

### Repository Security Controls

GitHub repository secret scanning and push protection are enabled. Public fork workflows require maintainer approval for all external contributors; approval does not grant secrets or write permissions to untrusted code. The required Gitleaks workflow remains a separate tree/history control.

External pull requests are accepted. Before approving an external workflow run and before merging, maintainers must review changes to workflows, classifiers, scanner download manifests and checksums, detector configuration, and exclusions. The Gitleaks workflow loads the scanner version, checksum, detector configuration, exceptions, and regression suite from the exact PR base commit. It scans the merge checkout and the PR commit range. GitHub runs the PR's workflow definition, so review changes to that definition even when the scan succeeds. Keep this targeted control review separate from the zero-required-reviews ruleset.

The repository-owned CodeQL workflow prepares the pinned Flutter/Android environment and explicitly compiles Kotlin for analysis, alongside JavaScript and GitHub Actions. It replaces default setup, whose Kotlin autobuild could not create the required `android/local.properties`. Keep one active configuration. The PR's matching analysis results establish hosted extraction; local compilation alone does not.

## Files and Cache

External originals are never deleted. Destructive operations require explicit app ownership and a path inside a known app-private directory. Share filenames are sanitized, stream copies are limited to 100 MiB, symlinks are not followed during cleanup, and partial copies are removed after failures.

The Android process-wide cache reserves space before temporary picker, share and recording writes. Engine leases protect active files and restrict access to completed copies. The 24-hour expiration rule applies during cleanup to eligible files. Deleting a note queues its retained audio, and startup retries recorded candidates after checking note references and storage ownership. The queue also tracks unreferenced promotion destinations after save failures or process death. See [audio lifecycle](cache-lifecycle.md).

## Database

Drift uses typed tables and transactions. Queries are parameterized. Foreign-key enforcement is enabled before normal queries, rejecting child records without a note and cascading parent deletion. Notes and transcripts are stored in SQLite without app-level encryption. Privileged debugging or a compromised device can expose that content.

Schema upgrades commit their changes and version marker atomically. An older partially applied title-search upgrade can resume safely. The optional FTS5 index uses secure deletion. Short title fragments are maintained in a separate SQLite table and removed in the same transaction as the note. Interrupted legacy imports retain staged content in the private database until publication or replacement of the source. Legacy migration preserves existing notes and settings. It archives conflicting notes and bounded rejections from mixed lists in the private SQLite database before removing eligible preference values. The archive survives preference-file damage and is deleted with the database on desktop reset. Larger rejected sets keep the original preference. Unreadable or wholly rejected note values remain at their original key. Failed writes or removals can leave the original temporarily in place until a later startup retries cleanup. Database failures exposed to callers omit SQL details and bound values. See [persistence architecture](architecture.md#persistence).

## Network and Resource Controls

- configured API endpoints use fixed OpenAI and Google HTTPS origins; Gemini resumable uploads additionally use the provider-supplied URL described below;
- request timeouts prevent indefinite hangs;
- deadlines and local user cancellation abort supported HTTP transports and cancel response consumption;
- response size is capped;
- audio size and extension are validated before upload, with endpoint-specific limits and a duration check for native Gemini transcription. Remote file names use neutral labels;
- OpenAI file transcription checks the 25 MB limit on the selected audio before sending it. Lossless compression runs locally with bounded memory. If neither format fits, the client sends no audio. It never resends the original after a failed transfer.
- Gemini inputs up to 4 MiB after any lossless compression stream directly into the transcription request. An inline transfer that fails never triggers a second upload. Larger Gemini inputs use streamed Files uploads. Each isolate allows up to four outstanding upload or cleanup slots. For a known file, a bounded best-effort deletion attempt runs independently of the processing result.
- OpenAI Chat Completions and Responses requests, including inline audio, and Gemini transcription Interactions and summary requests send `store: false`. Provider handling and any separate retention remain subject to the applicable service terms.
- Gemini file polling uses one deadline across wait and status requests;
- provider output is parsed defensively before it reaches application state.

The Gemini Files client validates the resumable URL from `x-goog-upload-url` before reading the audio stream. The URL must use HTTPS at the configured Gemini host on port 443, with no user information or fragment. It may contain the opaque upload identifier. Credential query fields and the API key itself are rejected, and redirects are disabled. The initial request authenticates in a header. The subsequent upload uses the validated session URL. See [the upload implementation](../lib/services/remote/google_client.dart) and [URL validation](../lib/services/remote/gemini_upload_uri.dart).

The application does not pin TLS certificates. HTTPS connections rely on the host's trusted certificates.

## Desktop dictation and sharing

Desktop storage is scoped to the current user. Windows uses the secure-storage plugin's DPAPI backend. Linux requires an unlocked Secret Service. The app does not fall back to plaintext credentials. System backups and other programs with the same account access can see local files.

An external open requests processing of a local audio file. The app checks paths, extensions, file size, ownership and the working copy's container signature. These checks do not decode the entire recording. Only app-owned working files enter the deletion lifecycle. A user-selected text export outlives the source note.

New desktop setups propose Ctrl+Shift+D. Users can change or clear it before finishing setup. The system can reject a shortcut or require separate approval. The app uses the desktop shortcut portal, focused X11 key grabs or Windows hotkey registration. The Windows host checks the assigned key for release. No global keyboard hook is installed. While a shortcut or pill is enabled, the Linux host tracks accessibility focus. Windows watches the active target during a take and observes focus while the automatic pill or a visible overlay needs it. The app asks for editor identity, state and selection coordinates without requesting text content. It rejects unverified and protected targets. Losing focus revokes permission to write through the previous binding while recording continues. Selections block recording with one narrow exception. On Linux, an explicit start can collapse the full selection in a [recognized native address bar](../linux/runner/editor_field.cc). The host checks the active window, role, native class and range, moves the caret to the end and rechecks the field and collapsed caret. A web page or partial selection does not qualify. Availability depends on the target application's metadata.

New desktop setups preselect start at login. Linux writes `$XDG_CONFIG_HOME/autostart/com.transcriber.app.desktop` only when the user finishes setup with the option enabled or enables it in settings. It uses the current executable or the permanent AppImage path. It rejects links and unmanaged entries at that path. The login command exits if the entry is missing, disabled or points elsewhere. During an accepted login launch, a temporary AT-SPI registration signals demand for application availability on the desktop root. It requests no field contents, caret or focus events. It ends on handoff, setup detection or a 15-second timeout. The normal editor listener still requires an enabled dictation control.

If the Linux listener missed a focus event, it can check application and window states to locate the active window. It looks for a focused control only within that window and applies the same checks as for a focus event. Requesting the window's accessibility relationships can activate a browser’s accessibility tree for other local assistive tools as well. The lookup requests no field contents. A web caret signal alone cannot identify the target. Transcriber checks for competing browser controls before capture and insertion, and blocks insertion on conflicting focus changes or unresolved ambiguity. A stalled or incomplete accessibility bridge can still report stale information.

While a Linux editor listener is active, Transcriber watches AT-SPI `IsEnabled`. A disabled status triggers a registration for application arrivals on the desktop root. The extra connection ends with the listener. It supplies no field contents and grants no paste permission. [Newer AT-SPI services](https://github.com/GNOME/at-spi2-core/blob/2.62.0/bus/at-spi-bus-launcher.c#L506-L553) can enable accessibility themselves when a listener registers.

During [dictation setup and in settings](desktop.md#linux-dictation), Transcriber queries the running accessibility service without starting a field listener. If accessibility is off on GNOME and the setting is writable, the user can choose **Enable system-wide**. Only this confirmation requests a change. Transcriber rechecks the setting, sets `org.a11y.Status.IsEnabled` on the session bus and verifies the result with the same service. The setting can persist across app restarts. It does not enable the screen reader or grant clipboard access.

On multiple displays, the desktop client uses field geometry for pill placement only. For window-relative coordinates on [GNOME Wayland](desktop.md#multiple-displays-on-gnome-wayland), it checks the visible window bounds exposed by GNOME Shell through AT-SPI, starting with the frontmost window. It compares document and viewport bounds to account for browser scaling. These checks read no titles or editor text and cannot authorize insertion. Focus and destination validation remain independent of placement.

A restored Wayland keyboard can generate a brief deactivation followed by activation of the same browser window. During reconnection the host allows one such pair within 75 milliseconds. Delivery stays blocked during the gap. A different field or window revokes the target. The host checks focus, caret, length and selection again before dispatch.

Revisions stay in the overlay. An explicit stop can return focus to an unchanged native editor in the same active window, or bind the verified current field. The host never activates a different window. It does not attempt to focus an inactive browser field or collapse a selection at stop or confirmation. A stop at a limit can only use the original binding. The destination is rechecked before delivery. A different field gaining focus during provider finalization cannot receive the result automatically.

If delivery has not started, the app can hold one final transcript in memory for up to five minutes. Confirmation checks the current field again. Neither choosing a field nor granting access inserts text. The app drops its reference on discard, expiry, exit or a possibly successful send. It does not save waiting text to the note database or a file. Clipboard fallback requires a supported target, user preference and an empty clipboard or a restorable selection. File lists, private markers and unknown formats block the fallback. It uses a short-lived text copy and platform privacy hints. Clipboard managers and other applications can still read it. Restoration is best effort and stops when the app loses ownership. Explicit **Copy text** and **Copy transcript** keep their result on the system clipboard.

In a verified browser field eligible for clipboard insertion without the editable text interface, X11 directs a paste request to the bound window. Under Wayland this fallback requires a separate opt-in. The [Remote Desktop portal](https://flatpak.github.io/xdg-desktop-portal/docs/doc-org.freedesktop.portal.RemoteDesktop.html) can authorize broader keyboard and clipboard access than a single paste. The host checks for keyboard-only input, explicit [clipboard access](https://flatpak.github.io/xdg-desktop-portal/docs/doc-org.freedesktop.portal.Clipboard.html) and no screen streams. It binds a libei sender to the keyboard alone and sends only the paste shortcut. Only the local keyring stores the renewable portal token across launches. A saved token authorizes a request, never a target. Each restored session rechecks the verified destination before paste. The host closes the session after setup or clipboard handoff. A temporary grant waits at most two minutes for a single paste. Resetting access removes the local token. The desktop controls revocation of its own permission.

Linux inspects format names before reading data for a paste. It skips source metadata and saves at most one raster image (preferably PNG, up to 32 MiB), one UTF-8 text representation (1 MiB) and HTML and RTF (4 MiB each). The app keeps the raw bytes in memory without decoding images or following markup. X11 limits each property read to the remaining budget, including incremental transfers. An oversized or incomplete snapshot stops the paste. Wayland portal reads enforce the limit while streaming and check the target between representations. Restoring an empty Wayland clipboard can leave an empty text offer. Restored data can stay in memory while Transcriber owns the selection, until another copy, session closure or exit.

Wayland clipboard checks run only after the user grants access. On GNOME, a cleared selection can leave a stale XWayland owner. The [GNOME check](../linux/runner/gnome_selection.cc) requires an explicit negative response to a format query from the verified compositor bridge. On KDE, XWayland can report no owner even while another app has copied data. The [KDE check](../linux/runner/wayland_selection.cc) inspects native offer names only during a granted paste. It ignores the primary selection. Missing or unreliable ownership information stops the paste.

The [KDE portal](https://github.com/KDE/xdg-desktop-portal-kde/blob/v6.8.1/src/clipboard.cpp#L243-L247) clears its own selection when the session ends. A [separate source](../linux/runner/wayland_copy.cc) serves restored bytes from memory until another owner takes over or the app exits. It cannot observe or read other selections. A new copy cancels pending restoration. Wayland has no atomic check-and-set, so a change between the final check and compositor delivery can still race the handoff.

For protected or unsupported offers, Transcriber requests no bytes. The pill asks once whether to discard the current copy. Approval applies only to this insertion. A different offer, a failed target check, cancellation or a 30-second timeout prevents replacement. After approval, the temporary dictation expires with the session. No copy can be recovered through Transcriber.

Windows reserves restoration memory before emptying the clipboard. It accepts known memory-backed image, text and formatting representations up to 64 MiB combined, including at most 8 MiB of Unicode text. It checks the clipboard sequence, owner and temporary marker before restoring. Neither host sends previous clipboard data to a provider. Restoration may preserve the image or text without every alternative encoding or application-specific attribute.

A target that changes between the last check and OS delivery, a clipboard reader racing the target, or an editor reporting incomplete sensitivity metadata remains a risk. A web-based desktop app can hold a private copy before its first input event without offering it to Wayland. Such an app may paste that copy even after the compositor announces a new selection. Transcriber cannot inspect the target's private clipboard. Transfer completion cannot prove that the target accepted the edit. The host never retries an uncertain paste.

The desktop release jobs need no Android signing keys. The per-user Windows installer has no publisher signature. [Desktop checksums](desktop.md#installation) identify the files published by the workflow.

## Android

The Android manifest disables backup and supplies explicit exclusion rules for owned storage, including app files, databases and preferences. The legacy rules cover Auto Backup. The Android 12 and newer rules cover cloud backup and device transfer. These rules apply to current app data. Existing exported copies and backups from earlier versions have their own lifecycles.

The transcript copy action marks the Android clipboard item as sensitive so supported systems can hide its text in the clipboard preview. The contents still go to the system clipboard. Pasting or sharing transfers the contents to the chosen destination, where that application's handling applies.

The exported launcher aliases target `LauncherActivity`, which starts `MainActivity` without forwarding any external data, extras or grants. Icon selection accepts only the built-in accents and changes only those aliases. Audio `VIEW` and share filters target the translucent `ShareActivity`. Fresh explicit media intents addressed to `MainActivity` are forwarded to the share activity, which is the sole native share importer. It validates schemes and MIME type, sanitizes names, bounds copies, and stores data in application cache before processing.

Document-picker and share imports use one background slot, one bounded waiting slot and a 60-second readiness deadline. Before native content reads, Android must grant temporary access and resolve the URI to a foreign provider. Foreign metadata, MIME-type, open, read and close calls run in a non-exported bound service in the private `:audio_import` process. That process shares the app UID so existing URI grants apply. It holds no cache files or reservations and sends bounded audio through a reliable pipe. The main process enforces cache ownership and quota limits. Cancellation unbinds the service, whose main looper terminates its own process without waiting for provider callbacks. A bounded cleanup executor discards incomplete local files; pipe errors prevent handing off truncated audio.

The exported input-method service is protected by Android's `BIND_INPUT_METHOD` permission. It records only while its keyboard window is visible and a supported editor is active. Password types (including numeric passwords), identifiable PIN and one-time-code fields and unsupported editors are rejected before recording. The no-personalized-learning flag does not block dictation. Neither input surface learns from typed text. An app that exposes a code as an ordinary number without any security metadata cannot be reliably distinguished from a normal number field. Each editor transition invalidates the previous session and discards late events.

A cursor move within the same field can leave the keyboard's composing range intact. The keyboard checks the connection, range start and known draft lengths before accepting a moved cursor. It finalizes identical text in place and commits revised text once. Only a confirmed draft with no selection can be cleared. A lost or shifted range blocks edits to that draft, even if a later callback appears to restore it. Editors that omit confirmation may retain draft text. The service does not request surrounding text.

The optional Android 13+ pill service requires the system-only `BIND_ACCESSIBILITY_SERVICE` permission. It requests the input method flag, subscribes to no accessibility events and does not request window contents or the global overlay permission. The service checks the active field metadata, keyboard visibility and keyguard. A valid session is required for capture and final insertion. The pill holds revisions in memory and shows a bounded preview. Stopping commits once to the same eligible field. Discarding before stop leaves the field untouched. The pill uses no clipboard, surrounding-text calls or simulated keystrokes. Host applications control their field metadata and can reject a commit.

Keyboard and pill audio remains in memory and is never written to application storage. Manual pauses can keep the in-memory draft, buffered audio and an existing provider connection alive until the session ends or the connection closes. Live sessions stream after setup. A reconnect uses the same negotiated route and only sends queued, previously unsent audio. The app never replays uncertain deliveries through a file upload. Other models buffer at most eight minutes of PCM16 in 64 KiB pages. Only stop or expiry creates a provider transport for this audio. Cancelling beforehand releases the pages without uploading them. Cancelling an upload aborts pending requests and suppresses late text. Provider retention can still apply to audio already sent. Stopping, reaching an app session limit, cancelling, hiding the keyboard, changing editor, unbinding the input connection, losing the active session, or destroying the service ends capture and releases the connection and queued audio. Session-checked stop calls prevent stale Flutter cleanup from stopping a newer recording. No foreground service is used because background dictation is intentionally prohibited. On hard process termination Android reclaims native resources, and the provider connection expires without preserving the active dictation session.

Live WebSocket payloads are limited to 5 MiB before JSON decoding, with compression disabled and a separate transport read budget. Invalid JSON or event fields terminate the session through a controlled error path. Native PCM handoff, provider partials and item IDs, the complete transcript and pending composition updates are bounded. Newer composing text replaces an older waiting update, while final writes complete in order.

## Update verification

Desktop downloads require the GitHub asset digest and a matching binary SHA-256 checksum line for the exact package. These checks detect corruption but provide no independent publisher signature. AppImage range downloads also check a bounded block manifest. The app verifies the full package again before installation, leaves operating system prompts intact and never requests an administrator password itself. The next launch cleans managed downloads. Android retains its separate signing checks.

Version checks send no credentials, installed version, audio or note data. GitHub receives the request and network metadata. Release descriptions are untrusted plain text. The app does not load their images or follow embedded links. Download URLs are built from the fixed repository and numeric stable tags. Redirects are restricted to HTTPS on GitHub and its release asset hosts. The 2 MiB metadata, 4 KiB checksum and 150 MiB APK limits apply to received bytes.

Only a foreground user action starts the private download service. Each attempt has a five-minute deadline. The app caches one checksum-addressed artifact with bounded release metadata. A resume checks the checksum again and appends only an exact HTTP 206 range through the expected last byte. A full HTTP 200 response replaces the partial file. The worker checks size and hash before atomically promoting a completed file. Cancellation discards the transfer. On main activity startup, the worker prunes orphaned files and artifacts older than a day.

Standard uses `SHA256SUMS-standard` and Full uses `SHA256SUMS`. Each file’s single entry must name the exact APK and match GitHub’s SHA-256 digest when supplied. Neither GitHub value establishes publisher identity. Android must find exactly one current signing certificate on each package matching the release workflow’s pinned fingerprint. The updater checks that the floating service declaration matches the installed edition. The APK must match the installed application ID and advertised version, and increase both the version and Android build number. Signing key rotation requires explicit review and a separate migration plan.

Before export, Transcriber verifies the cached APK again and hashes the bytes while copying. On Android 10 or later the Downloads entry stays pending until the copy passes verification. On Android 8 and 9 the user selects a document and a failed write may leave a partial file. Exported files remain outside cache cleanup. Transcriber requests neither installation permission nor general storage access. Users open the saved file themselves. Android controls installation and any permission prompt for the file manager.

## Residual Risks

- provider retention, regional processing, billing, quotas, and account controls remain governed by each provider;
- transcription and summary output may be inaccurate or maliciously structured;
- a rooted or otherwise compromised device can bypass application storage protections;
- device-level secure-storage and share-intent verification cannot be fully represented by unit tests;
- third-party editor implementations can vary in their `InputConnection` and composing-text behavior, so release testing must cover supported Samsung and Pixel applications;
- direct mobile BYOK exposes provider credentials to the application process during an active request even though storage and transport avoid plaintext URLs;
- active cloud processing is not guaranteed to survive Android process suspension or termination because no foreground service is retained;
- deleting a Gemini Files resource is best-effort if the cleanup request itself cannot reach Google;
- custom injected HTTP transports must support abortable requests to terminate their own I/O, although response consumption is cancelled independently.
- a cancelled live connection can occupy the sole handshake slot while the platform's native TLS attempt settles. The editor session and microphone can release independently.

Do not claim complete confidentiality or correctness. Release review must verify the actual provider terms, privacy disclosures, Android behavior, and data flows.
