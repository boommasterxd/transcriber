# Windows and Linux

[Windows setup](#windows-11) · [Linux setup](#linux) · [Recording and files](#audio-and-sharing) · [Dictation](#dictation) · [Browser help](#browsers-and-electron-apps) · [Updates](#updates-and-removal)

You can use Transcriber two ways on your computer. Open the main window to make and search notes. For a quick reply, click in another app and press **Ctrl+Shift+D** to speak directly into its text field.

## Installation

Choose one package under **Assets** on the [releases page](https://github.com/boommasterxd/transcriber/releases). The desktop packages are for 64-bit Intel or AMD computers. If you see only APK files, that release is for Android. In the filenames below, replace `<version>` with the release number without the leading `v`.

### Check the download

Download the matching checksum file from the same release and save it alongside the installer. A checksum lets you compare the file with the published download. Stop if the values differ or the file is missing from the list.

- On **Windows**, download `SHA256SUMS-windows`. In PowerShell, run `Get-FileHash .\transcriber-<version>-windows-x64.exe -Algorithm SHA256` using your actual filename. Compare the entire hash with the line for that EXE. The installer is unsigned, so Windows may warn about the publisher. Keep system protections enabled.
- On **Linux**, download `SHA256SUMS-linux`. In the download folder, run `sha256sum --check --ignore-missing SHA256SUMS-linux`. Look for your exact filename followed by `OK`.

### Windows 11

1. Open `transcriber-<version>-windows-x64.exe`. Choose **EN** or **DE** in the assistant and select **Next**.
2. Read **License terms**. If you accept the MIT license, select **Agree and continue**.
3. Keep `%LOCALAPPDATA%\Programs\Transcriber` or use the folder icon (**Browse**) to choose another location. Picking `C:\Apps`, for example, fills in `C:\Apps\Transcriber`. The final folder must be new or empty, local and writable. If the path is too long, choose a folder closer to the top of the drive.
4. Select **Create a desktop shortcut** if you want one, then choose **Install**. The button fills with blue as setup checks the folder, copies the files and finishes setting up the app for your Windows account. You’ll find shortcuts in Start and **Send to**.
5. Choose **Open Transcriber** or close the assistant and use Start later. To keep it on the taskbar, right-click the running app’s icon and choose **Pin to taskbar**.

<p align="center">
  <img src="assets/windows-welcome.png" width="49%" alt="English Transcriber setup welcome page with the four installation steps">
  <img src="assets/windows-setup.png" width="49%" alt="Installation path with a folder icon, an optional desktop shortcut and the Install button">
</p>

If the app is already installed, setup keeps its current folder and shortcut choices. To move it, uninstall the app first. An update started inside Transcriber skips the wizard. [Connect a provider](provider-setup.md) when you first open the app.

### Linux

| Desktop | File | Install |
| --- | --- | --- |
| Ubuntu 24.04 or newer, Debian 13 | `transcriber-<version>-linux-x86_64.deb` | Open the local file in your software installer so it also installs the required libraries. |
| Fedora | `transcriber-<version>-linux-x86_64.rpm` | Use Software or DNF to install the local RPM. |
| Other compatible Linux desktops | `transcriber-<version>-linux-x86_64.AppImage` | Move it to a permanent, writable folder. In file properties, allow execution and launch the file. |

Use DEB or RPM when available for automatic menu and file integration. All three builds need an unlocked **Secret Service keyring** to store keys. If the app cannot reach it, start or unlock the keyring and choose **Retry**. Then [connect a provider](provider-setup.md).

For an AppImage, turn on **Show AppImage in applications menu** during setup or under **Settings → Dictation** to use **Open with** and Wayland shortcuts. This adds a launcher, icon and link for your account. Before moving or deleting the file, disable registration and any [login entry](#start-at-login). If FUSE is unavailable, run the file with `--appimage-extract-and-run`.

<details>
<summary>AppImage libraries and desktop icons</summary>

Linux uses the XDG FileChooser portal for audio imports, dictionary imports and exports, and transcript exports. The desktop session chooses the dialog. If the portal is unavailable, Transcriber opens a GTK 3 dialog with overwrite confirmation for saves. Cancelling ends the operation. Files must be accessible through a local path.

The AppImage includes Flutter, its plugins and the libei sender library. It has the Ubuntu build’s runtime requirements. It uses system GTK 3, AT-SPI, OpenGL, EGL, OpenGL ES 2, X11 client libraries, libsecret, GStreamer with the base and good plugins and a PulseAudio-compatible server such as PipeWire with pipewire-pulse.

**Settings → General → Accent color & app icon** changes the window, tray and applications menu icons on X11 and Wayland. DEB and RPM use a launcher for your account with the same desktop ID. Blue removes this override. An AppImage needs an existing menu registration. The downloaded file keeps its original icon.

GNOME may show the old icon in the dock and applications view until you choose **Restart**. Choose **Later** to keep working. Active recordings, pending dictation and unsaved audio block an immediate restart. The tray icon updates right away. On Windows, the accent also changes the matching Start shortcut. Pinned icons can stay cached.

</details>

### Gear Lever

If Gear Lever already manages your AppImage, choose **Register for Wayland shortcuts** under **Settings → Dictation**. Gear Lever keeps the visible icon and **Open with** entry. Turning registration off leaves that launcher in place. Starting at login is a separate choice.

After an update, choose **Use this AppImage** if the launcher points to a different file. Registering the current AppImage asks Wayland to bind your configured shortcuts again, including during setup. If a shortcut appears assigned but does nothing, edit it and confirm the same combination to request a fresh binding. If the request fails or you dismiss the prompt, use **Retry** under **Shortcuts**. A normal restart can reuse an existing assignment without another prompt.

To upgrade, [quit Transcriber](#background-mode) and replace the image in Gear Lever. Give GNOME a few seconds to refresh before launching it. If the running indicator is missing, reopen the app.

If two launchers point to the same file, Transcriber hides its duplicate at startup. Reopen search after a few seconds. If the files differ, choose **Use this AppImage** in Dictation settings. Manage the other copies in Gear Lever. For matching entries, Transcriber checks the command and target before updating the main icon outside the temporary mount. Other launchers stay untouched.

### Updates and removal

Open **Settings → Updates → Check GitHub**. Automatic checks start enabled for new setups. You can turn them off here. Choose **Download**, keep the window open and wait for verification. Finish recording, save any previews you need and choose **Install now**.

- **Windows** installs the update for your account and reopens Transcriber.
- **DEB and RPM** use the format of your installed package. The system’s package service, PackageKit, may request authorization. If it cannot install a local file, use the [manual steps](#linux).
- **AppImage** updates replace the file in place. Keep it in a writable folder. Transcriber downloads changed parts when available or the entire file otherwise. It checks the complete result before replacement. Gear Lever can discover updates from the embedded GitHub source and the accompanying `.zsync` file. External updaters follow their own schedules.

**Before a manual update or removal**, [quit the app](#background-mode). Deleting an AppImage leaves a running process and its shortcuts active. Remove installed packages with the system’s app manager. Uninstalling can leave local settings, keys and notes behind. To remove those too, [reset Transcriber](using-transcriber.md#reset-transcriber) before uninstalling. The desktop notes database is unencrypted and may be included in system backups.

## Start at login

On **Customize Transcriber**, new installs have **Start at login**, **Keep running on close** and automatic update checks selected. Review them before **Done**. To change login startup later, use **Settings → Dictation → Startup and background**. An upgrade keeps your existing choice.

At your next login, Transcriber starts in the background. Use the tray icon or notification to open it. If neither appears, launch the same app again to bring the window forward. A Wayland login launch has no task-switcher window until opened. X11 starts minimized.

Turn off **Start at login** to remove the entry without quitting now. Windows uses the current user’s Run entry. For an older AppImage entry, disable it or choose **Start this version at login** in the new version. A reset disables Transcriber’s login entry, leaving external launchers and system permissions alone. If a reset was interrupted, it resumes before the app opens its database or imports older settings.

## Background mode

Closing the window normally leaves shortcuts and file handling available. Turn off **Keep running on close** in **Settings → Dictation** to exit when you close it.

- **Reopen the window** from the tray with **Open Transcriber**. Windows may place the icon in the overflow area. On Linux the panel needs StatusNotifierItem support.
- **No tray icon?** The app minimizes during a note recording or if no tray is available. Look in the app switcher or GNOME Activities. Linux also requests an open/quit notification. If the tray disappears, the window returns to the switcher.
- **Quit completely** with **Ctrl+Q** in Transcriber, **Quit Transcriber** in the tray or **Settings → Dictation → Quit Transcriber**. The app asks before interrupting an unsaved note, active dictation or pending insertion. Quitting discards pending text and releases shortcuts until the next launch.

## Audio and sharing

[Connect a provider](provider-setup.md) and review **Settings → Model selection** first. Selecting or opening audio starts cloud processing after setup. Your provider may charge for each request.

| Action | How it works |
| --- | --- |
| **Record** | Allow desktop microphone access. Click to start, then **Transcribe** to finish. Or hold for at least 350 ms, speak and release. Slide to pause. Hold **Resume** to continue the same way. Finish or discard the note recording before dictating. |
| **Import** | Select one local audio file. The app saves the resulting note automatically. |
| **Open with → Transcriber** | Opens a [preview](using-transcriber.md#read-a-shared-voice-message). Choose **Save** to keep it. The original stays in place. |
| **Send to → Transcriber** | Windows Explorer also offers this under **Show more options**. Use it for the same preview. The EXE does not add a Windows Share target. |
| **Copy transcript** or **Share note** | Copy just the text or share the whole note. Windows opens the system share menu when available. Linux and the Windows fallback offer **Copy text** and **Save as file**. |

The wide layout keeps your library beside the open note. Narrow the window for one pane. Drag an empty part of the top toolbar to move the window, double-click to maximize or restore, or right-click for the window menu. [File limits](configuration.md#audio-formats-and-limits) and [audio retention](using-transcriber.md#keep-or-remove-audio) apply to the working copy. Replay depends on installed system codecs.

If the microphone disconnects, choose **Transcribe** to use the part recorded before the interruption. This works only if at least one complete audio sample was saved and the WAV file closed successfully.

If the desktop preferences JSON is malformed, the library can still open. Transcriber leaves that file untouched, defers legacy import and disables automatic update checks, shortcuts and clipboard insertion for that session. Back up the profile before restoring a valid preferences file with the app closed. Settings stored in the damaged file cannot be saved until it is repaired.

## Dictation

1. Open **Set up the dictation pill** during setup or **Settings → Dictation** later. Keep **Ctrl+Shift+D** or choose **Start and stop dictation**, press a new combination in the row and confirm with **Enter** or the checkmark. Press **Esc** or click outside the row to cancel. Choose the bin to clear the shortcut.
2. Tap the shortcut once to start and again to finish. For hold-to-talk, hold it for at least 350 ms and release to finish. You can start before choosing a field. For direct insertion, click in an editable field before you stop and leave no text selected.
3. Watch the floating pill. A live model shows the latest five lines and can revise earlier words. A file model may wait until you finish. Pause and resume as needed. The bin discards the take. It cannot recall audio already sent.
4. If you started without a field, a manual stop uses the eligible field you focused while speaking. If you started in a field, Transcriber tries the original field in the active window first. Otherwise, a manual stop can use the supported field focused when you stop. An automatic stop can only use the verified original field.

**If you see a countdown**, click where the words belong and choose the checkmark or press the shortcut again. You have **five minutes** before the text expires. Choose the bin to discard the waiting text.

Moving the cursor or editing the field after you stop can trigger the countdown. On Linux, this can also happen if the editor takes too long to confirm which field is active, even when you can still see the cursor.

[Text cleanup](using-transcriber.md#choose-how-to-clean-up-speech) defaults to **Auto** for dictation, recordings and audio files. With Gemini Transcribe Live, the draft can change from “Tuesday” to “Wednesday” when you correct yourself. **AI editing** asks a second model to check the text, which can delay insertion and cost extra.

![Desktop dictation settings with the start and stop shortcut, pill and insertion options](assets/desktop-dictation.png)

### Customize the pill

- **Pause or resume dictation** and **Discard active dictation** can each have a shortcut. They keep the editor focused. Discarding an active take leaves any earlier result waiting for insertion available.
- **Dictation pill position** defaults to the bottom center of the display containing the focused field. This can differ from the display containing most of the window. Choose a top or bottom preset or drag outside the controls to fine-tune the position for this session. Choose the preset again to restore it.
- **Show pill in text fields** displays the microphone when you focus a supported field. You can also assign **Show or hide the pill**. The pill stays visible while you dictate or a result is waiting.
- Close an error with **×** or focus another field. Most notices fade after 2.5 seconds. An outside click that keeps the same focus may go undetected. Permission requests and waiting text have their own controls.

### Windows dictation

For a first test, open a blank document in Notepad. Click in the document, press **Ctrl+Shift+D**, say a short sentence and press the shortcut again. The text should appear at the cursor. [Change the shortcut](#dictation) if another app uses it.

Windows uses UI Automation to check the focused field. An app running as administrator or a custom editor may refuse insertion. Click again to clear a selected address in a browser. Select the keyboard icon in the shortcut row to assign the **Copilot key**. It works only if Windows forwards Shift+Windows+F23. The installer does not register as a [Copilot key provider](https://learn.microsoft.com/en-us/windows/apps/develop/windows-integration/microsoft-copilot-key-provider).

### Linux dictation

Try [the shortcut](#dictation) in an empty document in your desktop text editor. If the pill opens there but your browser does not accept text, check [browser permissions](#browsers-and-electron-apps). If the pill never appears, check your desktop session first.

- **Wayland** asks you to approve the shortcut in a system dialog. The displayed system assignment takes precedence. [Pasting into some browsers](#browsers-and-electron-apps) needs a separate permission.
- **X11** registers the combination directly. If it is already taken, free it or choose another.
- **AT-SPI** is the Linux accessibility service that tells Transcriber which editor has focus. It can check the active window even when a field was focused before you enabled dictation. No shell extension or virtual keyboard is needed.

### System support

| Environment | Where to look |
| --- | --- |
| GNOME Wayland | A [Global Shortcuts portal](https://flatpak.github.io/xdg-desktop-portal/docs/doc-org.freedesktop.portal.GlobalShortcuts.html), such as the one in [GNOME 48](https://release.gnome.org/48/), handles shortcuts. The pill uses XWayland. Older versions including stock Ubuntu 24.04 can use the idle pill or an X11 session. |
| KDE Plasma Wayland | Use the KDE desktop portal and GTK Layer Shell. Choose **Open system settings** when the portal supports editing assignments. The compositor chooses the display when the field has no usable screen coordinates. |
| Windows 11 and X11 | The pill follows the focused field and falls back to the active window when field geometry is unavailable. |

#### Multiple displays on GNOME Wayland

Some native Wayland apps report field coordinates relative to the window. Transcriber uses the window positions reported by GNOME through AT-SPI to locate the center of the field. It accounts for differences between the scale of the web page, the browser window and the XWayland desktop used by the pill. This needs no extra installation or screen capture permission.

Placement is approximate when windows overlap or report incompatible sizes. If the desktop does not expose a matching window, the pill falls back to the focused X11 window, the pointer or the first monitor. Browser paste permission is separate.

### Which fields work?

Place the cursor in an editable field without a selection. Numeric mode alone does not block dictation, but a field can limit the characters it accepts. Passwords, read-only fields and ambiguous editors can prevent recording or insertion. PIN and two-factor code detection depends on what the other app reports. Avoid speaking secrets into any field.

Transcriber’s own search and dictionary fields accept text directly after another check of focus, selection and cursor position. The API key field is excluded. On Linux, supported GTK 4 search boxes, multiline GTK editors and compatible Qt controls also allow direct insertion. Some single-line fields look identical to masked inputs, so Transcriber skips them.

**Paste via clipboard** starts enabled. If direct insertion fails and the destination is still verified, it permits a single paste. Other apps can read the temporary text. Transcriber tries to restore the previous text, formatting or image from memory and leaves a new copy alone. File lists, protected or unknown formats and large items can prevent pasting. Turn the option off to require direct insertion. See [desktop safeguards](security.md#desktop-dictation-and-sharing).

### Browsers and Electron apps

Web search fields and editable page content can use a different input path from the address bar. Transcriber checks the browser controls and the focused document separately. When a page is still loading, wait for the cursor to appear before dictating.

On Linux, assigning a dictation shortcut also enables field detection when **Show pill in text fields** is off. Transcriber renews its registration if the accessibility service reports that discovery is disabled. Browser paste permission is independent of this registration. A browser that started while discovery was disabled may need one full restart after Transcriber is running.

**If the field is missing**, click inside an editable area with a visible cursor. On Linux, some browsers select the entire address on the first click. For a recognized address bar, starting dictation puts the cursor at the end. Click again to choose a different position. Clear other selections first.

1. Assign a shortcut or enable **Show pill in text fields**. Finish setup and keep Transcriber running.
2. Save your work and quit the browser or Electron app completely, including background processes. Some apps decide which fields to expose to [accessibility services](https://www.electronjs.org/docs/latest/tutorial/accessibility) only when their first process starts.
3. Reopen it and try again. If this helps, consider [starting Transcriber at login](#start-at-login). Login order can vary. For more help, open **Settings → Dictation → Text field not detected?**. If a menu opens on the shortcut, try a combination without Alt.

**If the field is detected but pasting fails**, check **Paste via clipboard**. Some editors expose the cursor but cannot accept direct insertion. X11 sends one paste command to the verified X11 window. Some apps ignore it. On Windows, check that the app exposes a suitable editor and is running with ordinary permissions.

#### Allow paste on Wayland

1. Enable **Paste in browsers and Electron apps** in setup or **Settings → Dictation**, or choose **Allow** on the pill when prompted. This optional permission starts off. The main window stays in the background.
2. In the system dialog, approve keyboard and clipboard access. On GNOME these are **Allow Remote Interaction** and **Allow Clipboard Access**. Transcriber uses the Remote Desktop and Clipboard portals without requesting screen or pointer access.
3. Return to the field. Begin a new take or confirm the destination again if you see the countdown. Granting access alone does not record or insert anything.

Choose **Remember** if offered. With a saved grant, the session ends after setup and after each paste and clipboard restoration attempt. The system can ask again. Otherwise it stays ready for one paste for up to two minutes. Reset access in Dictation settings. Disabling clipboard paste or resetting local data removes the saved token.

Some Electron apps copy their own text before the first interaction. Check the result before sending. If older text appeared, undo that paste. When you can replace the clipboard, copy a short piece of plain text with **Ctrl+C** inside the same app, place the cursor and start a fresh take.

## Development

Use the [pinned SDK](operations.md#local-flutter-sdk) and run `flutter pub get --enforce-lockfile`. Build on the target operating system. [Desktop packages](../.github/workflows/desktop.yml) pins the runner images, build inputs and packaging steps.

- **Linux** needs Clang, CMake, Ninja, pkg-config and development headers for GTK 3, AT-SPI, X11, GTK Layer Shell, libei 1.2 or newer, libsecret and GStreamer with the base plugins. The audio decoder links the static C++ runtime at build time (`libstdc++-static` on Fedora). Use the workflow's APT list for Ubuntu build and packaging dependencies. Run `flutter run -d linux` under the desktop session being tested.
- **Windows** needs Visual Studio with Desktop development with C++, the Windows SDK, ATL and the Visual C++ x64 runtime redistributable files. Run `flutter doctor -v` and `flutter run -d windows`. Distribution must comply with [Microsoft's runtime terms](https://learn.microsoft.com/en-us/cpp/windows/latest-supported-vc-redist). No certificate or publisher account is configured.

To package a clean source version locally, choose a fresh output directory and use the same version as the app. For Linux run the following at the project root.

```bash
set -eu
out=$(mktemp -d)
trap 'rm -rf -- "$out"' EXIT
version=$(bash tool/package/version.sh)
flutter build linux --release --no-pub
bash tool/package/linux/package.sh "$version" "$out"
bash tool/package/linux/verify.sh "$version" "$out"
bash tool/package/desktop_assets.sh "$version" linux "$out" create
```

For Windows use PowerShell in the checkout.

```powershell
$version = ((Select-String '^version: ' pubspec.yaml).Line -split ' ')[1].Split('+')[0]
$out = [IO.Directory]::CreateTempSubdirectory().FullName
try {
    flutter build windows --release --no-pub
    if ($LASTEXITCODE) { throw 'Windows build failed.' }
    ./tool/package/windows/package.ps1 -Version $version -Destination $out
    bash tool/package/desktop_assets.sh $version windows $out create
    if ($LASTEXITCODE) { throw 'Asset verification failed.' }
} finally {
    Remove-Item -LiteralPath $out -Recurse -Force
}
```

Run these checks in PowerShell 7.3 or later with Git Bash on PATH. Copy any packages you need before cleanup. The release workflow obtains a validated version from the protected Android job, stamps both desktop builds and verifies the exact files and hashes again before [publication](operations.md#release). The Windows installation test is restricted to disposable GitHub-hosted runners.

## Validation

Before the first desktop run, isolate app data from existing notes and settings. On Windows, use a separate disposable OS user account. On Linux, launch from a session with an isolated `HOME` and isolated XDG data, config, cache and state directories. Use synthetic data only.

On a disposable Windows 11 account, open the packaged EXE in English and German. Check both system themes, display scaling and keyboard navigation. Cancel before installation and confirm that no installed app or shortcuts appear. Try a nonempty directory, then choose a new local folder containing spaces and a non-ASCII character. Confirm the shortcut choice, Start and Send to entries, and both launch and close on the final page. Verify a second installation preserves the folder and shortcuts. Check that an in-app update bypasses the wizard, reopens the app and preserves local notes. After uninstalling, check that unrelated files are intact.

The desktop workflow builds a separate debug target, `test/desktop/audio_handoff_app.dart`. The driver in `tool/desktop/check_audio_handoff.dart` opens two synthetic files across cold and second launch and verifies their previews, original bytes and process exit. Only the release target is packaged. Windows also runs the native editor test in `test/windows` in a disposable session. It checks insertion, focus changes, selection and protected fields.

Windows exposes visible pill status, draft and waiting countdown through the accessible client description and clears it when hidden. The editor keeps focus. Check this with Narrator while pausing and resuming a synthetic dictation.

In **Set up the dictation pill**, switch between wide and narrow windows. Check that the selected step, visible page and chosen options agree, and that **Next** works without scrolling to the last option.

Open the compact pill, dismiss it and reopen it while it closes. The pill should expand from the center to reveal the waveform, timer and buttons without moving the window or taking focus. Check that clicks outside the visible shape reach the app underneath. A press that starts before the discard button appears must not cancel the take. Turn on reduced motion mid-transition and check that the pill settles immediately.

Dictate enough text to fill at least six lines. Check that the controls stay still and remain clickable, the lines scroll together through a fixed fade below the top margin and the newest words remain readable. Drag the pill by the text. Check that the final insertion includes words that have left the preview.

Start a new take with a short phrase. Inspect the first line frame by frame, including the first pixel of growth. The pill should start compact and grow to one line without briefly returning to the previous height. The first line and each new line should become readable as soon as the full letters fit, while the pill finishes expanding. Repeat with larger type, with reduced motion and immediately after dismissing the previous take.

To isolate preview latency, replay timed synthetic drafts. Measure from receipt of each draft to the first legible frame. Check the first line, words on an existing line and a line break separately. A stopwatch started when speech begins also measures audio capture, transmission and recognition. A final result received after stopping can reach the editor without appearing in the live draft.

The Linux package check runs a GTK editor in a separate process on a private X11 display and accessibility bus. It focuses the field before the listener starts, checks one insertion in the middle of existing text and switches to a password field during the next take. A second fixture checks that a late notification from a different window leaves the active field intact. It then reports simultaneous focus in a web page and the native toolbar. It checks that an old take cannot write, that preview preserves the selected address and that a fresh take appends to it.

Repeat the late-start case with an existing Qt field, browser address bar and Electron editor on GNOME and KDE Wayland. Check automatic display and both shortcuts. With the caret in a web field, press Ctrl+L before the first dictation. Verify that the entire address survives the insertion and that the web field is unchanged. An unverified target must never receive a draft.

Span a browser window across two displays. Focus search fields on opposite sides in turn and move the window while the pill is visible. Check that the selected preset follows the field without stealing focus. On GNOME Wayland, check native and XWayland windows and switch between equal-sized windows on different displays. Test a long page, a restored keyboard grant, an empty clipboard and a protected clipboard. Verify one insertion into the original field and no insertion after switching windows during reconnection.

With an isolated Linux profile, switch off **Start at login** and finish setup. Check that no login entry appears. In a second fresh profile, keep the default and verify that the entry appears only after **Done**. Confirm that settings reflect the choice. With AT-SPI unavailable, verify that completing setup and using the shortcut leave the app running without recording. Start with `--autostart`, verify the window stays in the background, then reopen normally. Test launch with no tray and no shortcuts as well. Turn the switch off and check that a stale login command exits. Test both launch orders with Brave and an Electron editor.

With the main window hidden, trigger dictation before an editor is available. Only the pill should appear. Then focus a verified field that needs clipboard paste on Wayland. Check that **Cancel** dismisses the offer and **Allow** opens the system prompt. The main window must stay hidden on approval, denial and retry. Open it explicitly and verify that the help and setup actions still work.

Install the AppImage with Gear Lever in a disposable profile. Check the applications menu, **Open with** and the running window before and after registration. Upgrade a profile with two launchers for the same file and verify that one icon remains and the portal can register the app. Check a separate version, a disabled launcher and a manually edited entry. Verify that disabling registration leaves the external launcher and login choice unchanged.

Move, resize, maximize and restore the window in both layout modes. Check the outline around all four corners on dark and light backgrounds. It should disappear when maximized and return on restore. Check that long titles and dialogs leave the controls usable. Exercise the tray menu with a saved note open, also after a panel restart. Disable the tray host while minimized and recover through the app switcher. Check the quit confirmation during a note recording and verify that cancelling keeps it usable. After quitting, verify that the pill disappears and another process can register the same shortcut.

Use disposable profiles, a virtual microphone, a synthetic editor and an offline provider fixture. Check a fresh launch, language and theme changes, narrow and wide layouts, tab order, reduced motion, unavailable storage and retry. Open filenames with spaces and non-ASCII characters on cold and warm starts. Confirm that open dialogs, recordings and unsaved results survive a second launch. Compare source hashes after deletion and compare exported text with **Share note → Copy text**. Play a different test tone before, during and after a pause. Only the two unpaused tones may reach the WAV or dictation client.

Resize through 720 logical pixels with search open. Check the model shortcut and its sidebar selection, then close to the tray and reopen from both the icon and the launcher. Test an assigned shortcut, a rejected binding, tap, hold, pause, discard, active-monitor placement, drag, reset, background close and relaunch. Check both X11 and Wayland with the matching GNOME or KDE portal. On Windows check the actual Copilot hardware if available. Verify that two takes at the end and one in the middle preserve the original text. Start without a field and focus one while speaking, then repeat after leaving and returning to the original field. Verify direct insertion at the current caret for both tap and hold. Switch windows while speaking and stop with a verified field focused. Check the original field within the active window and the fallback in a different window. Switch again while the provider finishes. Confirm that the result waits for the check mark or dictation shortcut, inserts once and expires after five minutes. An automatic stop must never redirect text. Exercise a password, read-only field and selection. Paste twice with a screenshot on the clipboard. Check the restored image, formatted text, a protected offer and a copy made during paste. Repeat with clipboard fallback off. In a sandboxed Electron fixture, test a plain input, text area and editable document. Verify request, rejection, retry, revocation and restart on Wayland. Check that the OS reports keyboard and clipboard access with no screen streams and that a grant never starts recording.
