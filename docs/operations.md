# Operations

For everyday use, see [Using Transcriber](using-transcriber.md). For a new installation, start with the [download and setup guide](../README.md#get-started). For Windows and Linux, follow the [desktop build and installation guide](desktop.md).

## Interrupted Android Audio Selection

When Android recreates the app while the system document picker is open, the normal entry point offers the recovered audio once onboarding is complete. Confirming starts processing the validated app-owned copy. Cancelling or dismissing the offer removes that copy and leaves the original with its document provider. A new selection supersedes pending recovery. Recovery errors use the generic import error and permit a fresh selection.

For device verification, open the system picker with synthetic audio and simulate OS process recreation while the picker remains in the foreground. Then select the file and verify that the recreated app offers exactly one confirmation. Verify that cancellation sends no provider request and confirmation processes once. Repeat with microphone permission revoked to verify the picker and recovery remain usable. Use OS process recreation because a force-stop can suppress result delivery.

## Prerequisites

For Android use the following prerequisites. Desktop hosts use [the same SDK and their native build tools](desktop.md#development).

- Flutter from `.fvmrc` and `jq` for the local SDK launcher
- Android SDK and a supported Java runtime
- an arm64 Android device or emulator
- personal OpenAI and/or Gemini API keys for the selected stages

Device-level verification is required for secure storage, recording, file selection, Android share intents, and release signing.

## Local Flutter SDK

From the repository root, run Flutter and its bundled Dart through `bash tool/sdk/run.sh`. The launcher reads the exact Flutter version from `.fvmrc`. It selects the SDK in this order:

1. The project SDK link at `.fvm/flutter_sdk`, including links managed by Flutter Version Management (FVM).
2. The SDK directory set in `FLUTTER_ROOT`.
3. The SDK that provides the Flutter executable on `PATH`.

The selected SDK must report the pinned version before either command runs. To use an existing installation, point `FLUTTER_ROOT` at its SDK directory, which contains `bin/flutter`.

```bash
export FLUTTER_ROOT=/path/to/flutter
bash tool/sdk/run.sh flutter --version
bash tool/sdk/run.sh dart --version
```

With an existing FVM installation, leave `FLUTTER_ROOT` unset and run `fvm use "$(jq -r .flutter .fvmrc)"` to create the project SDK link. See the [FVM command reference](https://fvm.app/documentation/guides/basic-commands).

## Setup

```bash
bash tool/sdk/run.sh flutter pub get --enforce-lockfile
bash tool/sdk/run.sh flutter run
```

1. On **Connect a provider**, expand OpenAI or Google Gemini. The question mark in the key field opens instructions for that provider. See [provider setup](provider-setup.md) for billing and permissions. Tap **Connect** to validate the key with a model-list request. After a successful connection, tap **Next**.
2. On **Choose models**, select a **Speech to text** model. Select a **Summary** model or disable summaries. Tap **Next**.
3. Optionally set up dictation. On Android, choose the keyboard or, when available, the floating microphone. On desktop, check the dictation shortcut. Choose **Next** to continue.
4. On **Customize Transcriber**, check the language, appearance and startup options. Choose **Done**. Recording requires microphone access. Importing and sharing work without it.

Later, use **Settings → Model selection** to change models and **Settings → Providers & API keys** to manage connections. Tap a model or focus it and press Enter or Space to save it. Dismissing the picker without selecting a model preserves the current choice. Use **Refresh models**, F5 or the TalkBack refresh action to reload the list.

Open **Settings → General** to check appearance, language, privacy and feature tips. The settings overview footer shows the installed app version and build number.

Select an icon under **Accent color & app icon** to change the app accent and the Android launcher icon together. The launcher controls the icon outline, refresh timing and optional system tint.

On a test installation, change the color after opening the app from the launcher. Settings must stay open. Check that the selected icon reopens the existing task, survives a cold start and leaves one target for audio sharing. If `flutter run` tries to start the disabled blue alias on a development install, open the active icon and select blue before relaunching with Flutter.

For Android dictation, check **Settings > Model selection > Speech to text**. Open **Settings > Dictation keyboard** and follow **Allow microphone**, **Open keyboard list** and **Choose keyboard**. Test **Settings > Dictation pill** separately and confirm that **Open Accessibility** appears only after granting microphone access. Android owns the input-method picker. The same page displays the current status and offers a collapsible dictation guide.

Check the audio and transcript recipients under **Model selection**. Selecting a file, opening it with Transcriber or sharing it from another app starts processing automatically. Verify that each stage shows its provider and model. Save the finished share result to keep it. With another unsaved result, use Android Back, tap outside the sheet or drag down from the start of the list. Verify that the sheet closes without a prompt and no note is saved. If saving fails, tap **Save** again to retry without resending the audio.

## Validation

Before the first desktop run, use a separate disposable OS user on Windows. On Linux, use an isolated `HOME` and isolated XDG data, config, cache and state directories. Use synthetic data; see [desktop validation](desktop.md#validation).

Run the applicable static and build checks in [code quality](code-quality.md) and the affected critical tests. Exercise each changed flow on its target platform. Use `flutter run` on a supported Android device or emulator for Android changes. For Linux and Windows follow the [desktop validation steps](desktop.md#validation). For a complete Dart run after locked dependency resolution:

```bash
bash tool/sdk/run.sh dart format --output=none --set-exit-if-changed lib test tool
bash tool/sdk/run.sh flutter analyze --fatal-infos
bash tool/sdk/run.sh dart run tool/ci/run_test_plan.dart
bash tool/sdk/run.sh flutter build bundle --debug
```

Use synthetic notes and audio on an isolated test installation. Exercise the relevant phone or tablet layouts, touch or keyboard input, TalkBack, reduced motion, and error recovery for the changed flow. Measure performance when the change can affect it. Record the observed results and any gaps.

For CI automation changes, run the applicable [CI helper regressions](code-quality.md#ci-helper-regressions) and validate workflows with the pinned actionlint and ShellCheck tools from `.github/workflows/ci.yml`. Required PR checks run before squash merge. See [CI test selection](ci-test-selection.md) for local selection commands, full fallback, and the documentation-only path.

Use a full JDK 25 for Gradle, Detekt, Robolectric and APK signing. Set `JAVA_HOME` to its root and prepend `$JAVA_HOME/bin` to `PATH`. Verify `javac -version` and the Java binary in `flutter doctor -v`.

```bash
bash tool/quality/check_kotlin_quality.sh
JAVA_HOME=/path/to/jdk25 android/gradlew -p android \
  :app:verifyAuditedAndroidDependencies :app:testDebugUnitTest \
  :app:compileDebugAndroidTestKotlin
```

For only the manifest-listed pure Kotlin tests, Flutter and an Android SDK are unnecessary:

```bash
JAVA_HOME=/path/to/jdk25 android/gradlew -p tool/ci/jvm test --no-daemon
```

Run instrumented Android tests on an isolated device or emulator with API 29 or later and `arm64-v8a` support. Deny the test installation microphone access and leave another system keyboard selected before starting. If Android detects a physical keyboard, allow the on-screen keyboard as well. The keyboard fixture temporarily selects Transcriber, exercises composing, committing and discarding synthetic text in an external editor, and restores the previous keyboard. It also checks the microphone-denied and protected-editor states. It needs no API keys or provider access.

```bash
JAVA_HOME=/path/to/jdk25 android/gradlew -p android \
  :app:connectedDebugAndroidTest
```

The [local device runner](../tool/ci/run_android_device_tests.sh) creates a disposable, offline Android 17 emulator (`system-images;android-37.2;google_apis;x86_64`). On this emulator only, it enables the on-screen keyboard and disables window and activity transitions so taps reach the correct fields. It runs instrumentation and then the separate picker recovery fixture against the debug APK. That fixture clears its test package data before and after the scenario and requires the designated disposable emulator. For an attached test device, follow the [manual picker recovery procedure](#interrupted-android-audio-selection) separately from the Gradle instrumentation command.

## Android Gradle Migration

The current build uses built-in Kotlin and pins `android.newDsl=false` to match Flutter's compatibility migration. Jetifier is disabled. See [Android Gradle compatibility](configuration.md#android-gradle-compatibility). Before an AGP 10 upgrade:

1. Inspect the exact stable Flutter Gradle plugin and every resolved native plugin for legacy DSL/variant APIs and incompatible Kotlin plugin application. Preserve the current SDK, NDK, Android API, ABI, and signing requirements unless a separate supported change is approved.
2. Resolve any incompatible consumers through supported upstream releases or interfaces. Once the pinned Flutter release and resolved plugins support the public DSL together, verify an ordinary Flutter build with the public DSL before removing the compatibility flag. Leave shared SDK files and compiler warning settings intact.
3. Clean the affected application build output. If the dependency graph changes, regenerate the Gradle locks and verify the locked native test command.
4. Build both debug and release APKs with the pinned Flutter SDK. Verify both resolved runtime dependency graphs use AndroidX and both builds succeed with Jetifier disabled.
5. Verify recording, file import/recovery, and share/open-file flows on a supported Android device or emulator. Hosted unit tests do not establish actual OS or Flutter-engine behavior.

Use the existing local native validation commands above. Adopt AGP 10 after the stable release and compatible versions of Flutter and its native plugins are available.

## Floating dictation verification

Use a disposable emulator or desktop profile with external networking disabled and synthetic audio only. Start the debug fixture with one of these commands.

```sh
flutter run --target test/fixtures/offline_provider_app.dart --dart-define=OFFLINE_PROVIDER=openai
flutter run --target test/fixtures/offline_provider_app.dart --dart-define=OFFLINE_PROVIDER=gemini
```

The app, keyboard and pill each start with independent in-memory settings and a simulated provider. Use the same target for every engine. Never enter real keys. Use small audio samples for file tests. The fixture rejects resumable Gemini uploads and unexpected requests. Dictate until the draft mentions a red notebook, then stop and check that the final text says green. Discard a second take and check that no final text is inserted. Remove the disposable profile afterward because native preferences and files can persist.

On an isolated Android 13+ device with a synthetic editor and an offline provider fixture, enable both dictation options. Open a regular text field with the device’s usual keyboard. Check tap and hold, pause, resume, discard, final insertion, movement over the keyboard and position restoration. Check reduced motion and both themes. Switch to the Transcriber keyboard and verify the floating controls disappear. Switch fields or hide the keyboard during capture and confirm no late text reaches another field. Disable the accessibility service and confirm the keyboard remains available.

Check that unavailable or enabled features are never suggested. Swipe through the tips in both directions and check the same navigation with the arrows. Check that one or two thin edges appear above the front card. Drag the front card partway across the stack and release it. It should settle back over the next card without opening settings. Confirm that the capture dock stays in place, each card opens its own settings and the Standard edition omits the pill. Hide one tip permanently and verify that the others remain available. Check the single remaining card and the individual and global switches independently.

## Keyboard Dictation Verification

Use non-production speech without personal information. Verify the complete matrix on at least one current Samsung device and one current Pixel device:

- enable and select Transcriber. Tap **Previous keyboard** and verify that Android returns to the previous keyboard or opens its keyboard picker if that keyboard is unavailable;
- rotate the device with the keyboard open, then hide and reopen the keyboard in the same field. Verify that dictation still works, existing text is preserved and switching keyboards works without restarting the host app;
- render and operate the 312 dp Flutter keyboard with touch and TalkBack, confirming it never enters fullscreen extract mode;
- repeat the previous-keyboard check with each device’s default keyboard and a keyboard from another vendor;
- dictate in a messaging app, a browser text field and a multiline editor,
- start with a single cursor and verify partial and finalized segments remain one composing transcript without duplication until stop commits it once;
- on both the keyboard and pill, select a word in either direction, then the whole field. Verify that drafts, discard and an interrupted stream leave the selected text intact. Check one replacement on success. Change either endpoint during recording and check that moving it back cannot revive the old replacement;
- tap inside the draft and in earlier text while speaking. Check that the draft keeps updating in place, then stop and start again in the same field. If the editor removes the composing range, verify that a late result cannot overwrite text and that a new take works at a free cursor without switching keyboards;
- discard after multiple finalized segments and confirm the editor clears the confirmed composing region while pre-existing text remains. Check editors that delay or omit composition updates for unexplained changes to surrounding text;
- tap backspace to delete one code point, delete a selected range, and hold it to verify accelerated repeat deletion stops on release or when the pointer leaves the key;
- switch fields or hide and reopen the IME while holding backspace or touching the microphone. Releasing the old press must neither delete text nor start a recording. Check that a fresh tap works in the new field. Repeat the microphone check on the Android pill;
- return the final text immediately and double-tap Stop on the keyboard and pill. Verify a single insertion and no second microphone session. A later tap must start a fresh recording;
- pause and resume dictation within one minute, confirming the timer and waveform freeze, no paused audio is sent, and the existing live session continues;
- pause manually for more than ten minutes with a draft, disconnect the live transport and verify that nothing is inserted automatically. Resume, dictate more and stop. At a caret, check that the retained draft and new speech appear exactly once. With text selected, verify that the original selection survives even if the new speech was confirmed. Repeat with discard instead of resume.
- let active dictation reach its limit or leave an automatic audio-gap pause in place for one minute. Verify that capture stops and available text is committed to the same editor;
- for a live model, block network access before starting and confirm the keyboard leaves the connecting state with a timeout message within the bounded connection deadline;
- stop while a partial segment exists and verify the last segment is finalized;
- change fields, switch applications, hide or replace the keyboard, and confirm recording stops immediately;
- press Home, lock and unlock the display, and immediately reopen the previous editor, confirming the keyboard returns ready instead of showing a stale unavailable surface;
- interrupt and restore the network, then confirm bounded reconnect behavior and no duplicated text;
- terminate the app and keyboard process, then verify that microphone and socket resources are released;
- confirm password fields, PIN fields, and other sensitive editors cannot start dictation;
- inspect light and dark themes, large system text, landscape constraints, visible focus, and TalkBack labels.

Use isolated provider fixtures for both providers’ [default speech models](../lib/data/catalog/remote_catalog.dart), including denied microphone permission, missing or invalid keys, provider rejection, network timeout, explicit cancel, and normal stop.
Switch between two file models with distinct [streaming routes](../lib/data/catalog/dictation_mode.dart). Verify that the keyboard and pill both select the new route on the next session. Confirm microphone frames stream only after setup. In Auto mode, revise an earlier word and verify that the keyboard replaces the draft without duplicating text. Disconnect and reconnect, then check that the next revision preserves previously confirmed text. With a live model that finalizes individual phrases, verify that the live client confirms a phrase during a pause and continues with the next phrase. Files must keep the original file model. The keyboard commits once on stop. The pill shows revisions without touching the field. Check that stopping inserts only the latest text once, including at a moved caret in the same safe field. Discarding or switching fields must insert nothing.

Use synthetic model listings and socket fixtures to check a new snapshot, a same-version alias, ambiguous siblings and explicit refusals. Verify that a neutral setup carries no vocabulary or audio. A successful handshake alone must leave partials, corrections and finals unknown. Check a delayed response after credential or editor rotation and confirm that authentication, rate limits and connection failures never select a cheaper or later upload.

For a new live alias with a dictionary, count model requests and socket setups. Advance the fixture clock by 30 days and reopen the same configuration. Expect one actual connection on the second start, with no catalog request or neutral setup. Refresh the listing with a different revision and verify that the old result is no longer used.

With a file-only model, confirm zero audio traffic during recording and on discard. Stop a new session and verify exactly one audio transfer.

## Database Migration Verification

To verify the SharedPreferences import, start with [Transcriber v1.3.3](https://github.com/boommasterxd/transcriber/releases/tag/v1.3.3) on an isolated Android test installation. Create synthetic settings and notes with points, to-dos, and transcript segments, then upgrade in place to the Drift-backed version under test. Use the same package ID and compatible signing certificates for both builds so Android preserves the app data. Verify:

- all valid legacy records appear once;
- provider selections map to OpenAI or Google;
- historical provider/model labels remain unchanged on notes;
- corrupt legacy values remain available for recovery;
- valid legacy SharedPreferences values are removed only after database commit;
- OpenAI and Google keys remain accessible from secure storage;
- obsolete Hugging Face, Anthropic, and OpenRouter keys are removed.

For subsequent schema upgrades, verify preserved note content after an in-place update. Host SQLite regressions cover failed upgrades, rollback of schema changes and the version marker, reopening the database, and recovery of partially applied older title-search upgrades. They also check foreign-key rejection and cascading deletion. These checks do not replace Android storage and process-lifecycle verification.

On an Android test installation, delete a note with retained audio and terminate the process during the undo window. Reopen the normal app and verify that the queued file is removed. Also verify that successful undo preserves the note and audio and that opening the share activity during undo does not trigger recovery. Startup processes at most 128 candidates; failed attempts move behind other queued files for later starts.

## Provider Smoke Tests

Use non-production audio without personal information. Test all selected combinations:

1. OpenAI transcription and OpenAI summary
2. OpenAI transcription and Gemini summary
3. Gemini transcription and OpenAI summary
4. Gemini transcription and Gemini summary

Also test summary disabled, key replacement failure, provider throttling, network timeout, malformed provider responses, cancellation, and retry.

With a mock provider, paste a list of synthetic names under **Cleanup & dictionary**. Check case-insensitive duplicates, the 200-entry limit and persistence after restarting. Import a list from the empty state and from the menu. Check that cancelling the picker or preview leaves the list unchanged. Round-trip TXT and CSV with accented characters, commas and quotation marks. Verify that invalid or oversized files cannot partially update the dictionary and that no provider request occurs during file transfer.

Exercise live recordings, files, sharing, keyboard and both pills. On speech endpoints with both modes, check that the app uses SMART for Auto and AI editing and VERBATIM for Off. Follow a SMART final with a replacement and a clear. Check that only the latest snapshot survives, including an empty one. Return deliberate fillers and check that local processing preserves them. Verify that only **AI editing** sends an extra text request for cleanup, that live previews never trigger one and that a change of editor requires a new confirmation. Reject a cleanup request and check that the original text survives.

Force a summary failure after successful transcription and verify that the regular screen saves a transcript-only note with a visible warning and immediately readable transcript. In the share popup, verify both explicit save and discard. Reopen a saved note and confirm that the warning and sanitized diagnostic remain, summary sections are hidden, and the full transcript is readable. Check phone and tablet layouts, keyboard operation, and TalkBack. With long transcript text and task lists, verify scrolling and full-text copy. For retained audio, verify play, pause and seeking with touch, keyboard and TalkBack. Transcription failures must still show the processing error screen without creating a note.

## Troubleshooting

- Key validation fails: verify the key, project, API billing, quota, and network connection.
- A model is absent from the live list: the provider must return it for the connected key and its name, description, and available API methods must pass purpose filtering. New versions can work without an app update when the provider keeps a recognizable model family and a compatible protocol. Confirm provider access and choose an available replacement for an unavailable saved model. Provider metadata cannot prove endpoint compatibility; unusually named specialists may require a filtering-rule correction.
- Import is rejected: verify the supported extension and the [size and duration limits](configuration.md#audio-formats-and-limits) for the selected model.
- A shared file is rejected: confirm the source provides a supported filename and a readable audio stream.
- Processing times out: retry on a stable network and inspect provider status without logging credentials or transcript content.
- Processing is interrupted after leaving the app: keep Transcriber visible and retry. Cloud requests intentionally do not run in an Android foreground service.
- Keyboard recording does not start: confirm microphone permission, a valid key for the selected transcription provider, and a normal non-sensitive text field.
- The keyboard does not appear in the picker: open **Settings > Dictation keyboard > Open keyboard list** first.
- Live setup is rejected: follow the keyboard's specific authentication, quota, model-access, configuration, or timeout message. Gemini language hints must use supported BCP-47 values such as `de-DE` and `en-US`; OpenAI live transcription may require billing or model access beyond basic key validation.
- Live setup cannot connect on a proxy-only network: the keyboard uses a direct TLS connection to its provider. Try a network that permits that connection.
- Live text stops updating: stop the session and retry on a stable network. On Android, switching fields or hiding the keyboard ends the session. On Linux and Windows, see [desktop dictation](desktop.md#dictation) if the pill waits for a destination.
- Startup or migration fails: retry from the startup error screen. Preserve the original data if the error persists. The share startup screen also offers a way to close the overlay.

## Release

### Signing prerequisites

The [Release workflow](../.github/workflows/release.yml) checks the source and version once, then schedules Android Standard, Android Full, Linux and Windows in parallel. Signing in `release-signing` waits for both Android builds. Publication in `release` requires both signed APKs and both desktop packages. Desktop builds run with read-only repository permissions and require no Windows signing secret. Configure both GitHub environments to accept only the `main` branch. Keep repository write access exclusive to the owner so GitHub restricts manual workflow dispatch and direct release creation to that account. With this access policy, configure both environments without required reviewers so signing and publication proceed automatically. Store the established Android signing key only in the `release-signing` environment using these secrets.

| Secret | Value |
|---|---|
| `RELEASE_KEYSTORE_BASE64` | Base64-encoded release keystore. |
| `RELEASE_KEYSTORE_PASSWORD` | Keystore password. |
| `RELEASE_KEY_PASSWORD` | Password for the signing key. |
| `RELEASE_KEY_ALIAS` | Alias of the signing key in the keystore. |

Keep secret values out of source, logs, screenshots, and issue reports. The signing job writes the keystore to a restricted temporary directory, aligns and signs the APK, and removes its temporary files. It checks the `com.transcriber.app` package ID and the exact established certificate's SHA-256 fingerprint. Use the established signing key so the public APK can update existing installations. After completing the protected environment migration, retire the former repository-wide `ANDROID_*` signing secrets.

Android Developer Verification uses the packaged `assets/adi-registration.properties` file as part of the proof of signing-key ownership. When the public package name or signing certificate changes, [check registration for the new package and certificate](https://developer.android.com/developer-verification/guides/check-registration-status) before distribution.

### Version and source selection

Release starts only through manual dispatch from `boommasterxd` on protected `main`. The workflow checks the original account ID and the account requesting any rerun. Open **Actions > Release > Run workflow**, select `main`, and enter a stable `version` such as `1.2.3` or `v1.2.3`. A successful run publishes a regular GitHub release even when the version has a prerelease suffix. Use the [preview APK workflow](#preview-apk) for testing before a public release. The Android version code adds 1,000 to the Release workflow run number, with Android's 2.1-billion limit enforced. This puts public releases above earlier test builds that shared the public package ID. See the [source guard](../tool/package/verify_release_source.sh) and [version code calculator](../tool/package/android_release_version_code.sh).

Publication jobs are serialized by the normalized version without interrupting an active publisher. The job targets the exact checked-out build commit. Existing lightweight or annotated remote tags must resolve to that commit, and a failed remote query prevents publication. The job compares the built workflow files with current `main` because GitHub requires a permission unavailable to the workflow token when they differ. If they differ, recover by starting a new release from current `main` with the same unpublished version. See the [version resolver](../tool/package/version.sh), [release-tag and workflow guard](../tool/package/verify_release_tag.sh), and [GitHub release API](https://docs.github.com/en/rest/releases/releases#create-a-release).

### Artifacts and verification

The matrix produces `android-unsigned-standard` and `android-unsigned-full`. Standard sets `--dart-define=STANDARD_EDITION=true` to remove the pill service from the merged manifest and hide its controls. Full sets it to false. The signing job checks both manifests and signs each APK with the established key. The publisher requires exactly the [two APKs](../README.md#choose-your-apk) and both matching checksum files in `android-signed`.

The [desktop workflow](../.github/workflows/desktop.yml) builds Linux and Windows packages in parallel after the Android matrix validates the source and version. The `desktop-linux` artifact contains a DEB, RPM, AppImage, its `.zsync` and `.blocks` metadata and `SHA256SUMS-linux`. The `desktop-windows` artifact contains a per-user EXE installer and `SHA256SUMS-windows`. Only the Android APKs have the project's release signature. Each platform must report a successful verification. The publisher rechecks the exact [desktop file sets](../tool/package/desktop_assets.sh) and the APK files separately. See [desktop filenames and verification](desktop.md#installation).

To rehearse only the desktop builds, use **Actions → Desktop packages → Run workflow** on the desired branch. This entry point uses the version in `pubspec.yaml` and the run number. Leave **Keep installers and checksums for three days** selected to download both artifacts from the run. It does not sign Android builds, create tags or publish a release.

The GitHub CLI then creates a draft with generated release notes, uploads all ten files, and publishes GitHub Release `v<version>`. This order also supports [immutable releases](https://docs.github.com/en/code-security/concepts/supply-chain-security/immutable-releases). An already published version is rejected. The workflow attempts to delete the intermediate Actions artifacts after publication. Any remaining artifacts expire after three days.

Download your APK and its checksum file (`SHA256SUMS-standard` for Standard or `SHA256SUMS` for Full) from the same release into one directory. From that directory, verify the download before installing:

```bash
sha256sum --check SHA256SUMS-standard  # for Full use SHA256SUMS
```

The checksum verifies the downloaded file. The protected signing job verifies the APK's package and certificate. Before release acceptance, install or upgrade on an arm64 Android device and complete the device checks above.

Run the isolated package and signing regressions with Node.js 26.x, JDK 25 `keytool`, Android platform 37.2 and Android build tools 37.0.0. These checks use a synthetic signing key.

```bash
ANDROID_BUILD_TOOLS="$ANDROID_HOME/build-tools/37.0.0" \
  node --test test/tool/ci/release-package.test.cjs test/tool/ci/apk-signing.integration.cjs
```

### Beta Release

Open [Beta Release](../.github/workflows/beta.yml) in Actions as the repository owner. Under **Run workflow**, choose the source branch, then enter its full reviewed commit ID and a version such as `1.10.1-beta.28`. The branch needs the current beta build workflow from main and packaging for all three platforms. Review its build scripts and local actions before dispatch. If the branch moved, review the new commit before trying again.

Builds run on the chosen branch without signing credentials. Download the Linux DEB, RPM and AppImage packages and Windows installer from that run. After all builds succeed, [Sign Android Beta](../.github/workflows/beta-sign.yml) runs automatically on protected main. It checks the original dispatch, owner, workflow revision and APK metadata. Download the signed Standard and Full APKs from the signing run with the matching build ID. If a new public release run or a workflow change invalidates the checks, start a fresh beta build after reviewing the changes.

Keep the checksum files with each download. The finished artifacts expire after three days and unsigned intermediates after one day. Anyone signed in with repository read access can download them. Neither workflow creates a tag or GitHub Release.

Use a test profile. The signed APKs replace the public app and share its data. They reuse the current Release workflow counter so the next stable update can install. Choose a [preview APK](#preview-apk) for separate Android data.

### Preview APK

The manual [Build APK workflow](../.github/workflows/build-apk.yml) builds Standard and Full previews in parallel on separate runners with `TRANSCRIBER_TEST_APK=true`. Like Release, it checks the original `boommasterxd` account ID and the account requesting any rerun. Download `transcriber-preview-standard-android` or `transcriber-preview-full-android` within three days. Each contains the matching APK. It installs alongside the public app as `Transcriber Test` with the separate package ID `com.transcriber.app.preview` and its own local data. It is signed with the runner's debug key. The workflow checks the package ID and validates the APK signature. The runners may use different debug keys. Switching previews can require uninstalling the previous preview, which deletes its local data. Use the protected Release workflow for public releases.

For the historical Full-only candidate, run **Build APK** on protected `main` with **Sign 47677ed** selected. The build checks out only commit `47677edcd7f40f547da7a8f75d5a2ddafd29a38c`. A separate runner uses the signing scripts from the protected workflow revision and the `release-signing` environment. Download the APK and `SHA256SUMS` from `transcriber-signed-47677ed` within one day. The workflow creates no tag or release. Anyone signed into GitHub with repository read access can download the artifacts.

This candidate uses the production identity and shares the installed app’s data. Use a test device or profile. Version `1.7.2-rc.1` reuses build number 1017 from 1.7.1 so the next stable release can still increase the build number.

The Android package remains arm64-only. Preserve release signing, checksum verification, and minimal Android permissions. The active launcher alias opens the main activity through a short-lived launcher activity. The exported share activity imports one URI from audio `VIEW`, `SEND`, and `SEND_MULTIPLE` intents into bounded, sanitized app-private storage. `SEND_MULTIPLE` uses the first URI, so share each file separately to process every file. Explicit media intents to the main activity are forwarded to the share activity. The exported input-method service requires `android.permission.BIND_INPUT_METHOD`.
