# Transcriber on Windows and Linux

[Install](#installation) · [Open audio](#audio-and-sharing) · [Dictate](#dictation) · [Fix text insertion](#if-text-does-not-appear) · [Update](#updates-and-removal)

Open the main window to save a note. To write in another app, click in a text field and press **Ctrl+Shift+D**. Press it again to finish. Both use the speech provider you [connect during setup](provider-setup.md).

## Installation

Open the [latest release](https://github.com/boommasterxd/transcriber/releases/latest) and expand **Assets**. Choose the file for [Windows 11](#windows-11) or [Linux](#linux). Desktop packages require a 64-bit Intel or AMD computer.

### Check the download

Download the matching checksum file from the same release. It lists a code for each file. If the code differs or your file is missing, stop. The Windows installer is unsigned, so Windows may warn about the publisher. Keep system protections on.

<details>
<summary>Compare the codes on Windows or Linux</summary>

**Windows**. Save `SHA256SUMS-windows` beside the installer. In PowerShell, replace the example filename with your download’s name and run the command below. Compare the entire result with the line for your EXE.

```powershell
Get-FileHash .\transcriber-VERSION-windows-x64.exe -Algorithm SHA256
```

**Linux**. Save `SHA256SUMS-linux` beside the package. Run this in the download folder. Look for your exact filename followed by `OK`.

```sh
sha256sum --check --ignore-missing SHA256SUMS-linux
```

</details>

### Windows 11

1. Open the **windows-x64.exe** installer. Select **EN** or **DE**, then **Next**.
2. Review **License terms**. If you accept them, choose **Agree and continue**.
3. Keep the suggested folder or select an empty local folder you can write to. Choose **Install**, then **Open Transcriber**.

Updates keep your installation folder and shortcut choices.

<details>
<summary>Choose a folder and desktop shortcut</summary>

![Windows installer with the suggested installation folder and optional desktop shortcut](assets/windows-setup.png)

</details>

### Linux

| System | Download | What to do |
| --- | --- | --- |
| Ubuntu 26.04 LTS or compatible Debian-based systems | DEB | Open the file in your software installer. |
| Fedora | RPM | Open the file in your software installer. |
| Other compatible Linux desktops | AppImage | Move it to a permanent, writable folder. In file properties, allow execution and open the file. |

If secure storage is unavailable, unlock your desktop keyring and choose **Retry**.

### AppImage setup

Under **Settings → Dictation**, choose **Show AppImage in applications menu** for **Open with** and Wayland shortcuts. If another tool manages the menu entry, choose **Register for Wayland shortcuts** instead.

After replacing an AppImage, choose **Use this AppImage** if the old file is still registered. If a shortcut stops working, select it and confirm the same keys to request it again. Before moving or deleting an AppImage, disable registration and [start at login](#start-at-login).

## Audio and sharing

- **Record** starts a note. Choose **Transcribe** to finish. If your microphone disconnects, try **Transcribe** to keep what was captured.
- **Import** saves a note from a local audio file.
- **Open with → Transcriber** opens a preview. Choose **Save** to keep it. On Windows, **Show more options → Send to → Transcriber** does the same.
- **Copy transcript** copies only the words. **Share note** includes the summary and checklist. If the system share menu is unavailable, use **Copy text** or **Save as file**.

Opening a file starts processing immediately. Live recording can send audio from the start. [Check what goes to your provider](provider-setup.md#data-transfer).

## Dictation

1. Place the cursor where you want to insert text, or select the text to replace.
2. Press **Ctrl+Shift+D** to start, speak, then press it again. Or hold the shortcut while you speak and release to finish.
3. Check the result in the receiving app.

The floating **dictation pill** shows the recording time and waveform. Use pause to take a break, the blue stop button to insert the text or the trash button to discard it.

<p align="center">
  <img src="assets/desktop-pill.png" width="480" alt="Desktop pill preview during dictation with discard on the left and pause and stop on the right">
</p>

For emails or lists, [choose a text format](using-transcriber.md#format-transcripts-and-dictation) and optionally enable [AI editing](using-transcriber.md#choose-how-to-clean-up-speech) for dictation.

You can start before choosing a field. Click in one before you stop. If Transcriber cannot verify the destination or the provider leaves a draft unconfirmed, a countdown appears. **Insert draft here?** means the result may be incomplete. Check your cursor or selection, then choose the checkmark or press the shortcut again to insert. **Waiting text expires after five minutes.** Quitting the app discards it.

### Customize the pill

Open **Settings → Dictation**.

- To change a shortcut, select its row, press the new keys and confirm with Enter or the checkmark. Esc cancels the change. The trash button clears the shortcut.
- Turn on **Show pill in text fields** to see a microphone when you select a supported field.
- Under **Dictation pill position**, choose a spot on the active screen. You can also drag the pill for this session.

![Desktop settings with the dictation shortcut, optional pause and discard shortcuts, and pill controls](assets/desktop-dictation.png)

## If text does not appear

### Which fields work?

Use one cursor or one continuous selection in an editable area. Keep it in place until the finished dictation appears. Passwords, read-only areas and some custom editors block insertion. Avoid dictating sensitive information.

Some fields only accept pasted text. On Linux, replacing a selection in another app also requires **Paste via clipboard** and, on Wayland, [permission to paste](#allow-paste-on-wayland). Transcriber sends one paste so the editor can replace the selection in a single step. Other apps can read the temporary text. Turn this option off to require direct insertion.

If the clipboard holds only text marked as private, for example by a password manager, Transcriber replaces it without asking. It skips reading and restoring that text, so you can dictate immediately after copying a password. Transcriber tries to restore other supported contents. Without a privacy marker it treats text as an ordinary copy. Direct insertion leaves the clipboard alone.

Check your selection before stopping in VS Code. This also applies to some formatted web editors on Linux. If the editor hides the exact position, a manual stop or confirmation pastes wherever **Ctrl+V** would. Transcriber cannot detect hidden changes or extra cursors. An automatic stop waits for confirmation in this case. Setting [Editor: Accessibility Support](https://code.visualstudio.com/docs/configure/accessibility/accessibility#_screen-reader-mode) to **on** can expose the position and change other editor features.

### Windows dictation

If the shortcut opens another command, change **Start and stop dictation**. If typing works in a blank document but fails elsewhere, check whether the other app is running as administrator. Try a regular window.

In browsers and Electron apps, try a search box, a text area or a formatted editor. If a browser such as Firefox automatically focused a field when it opened, Windows may still report only the page. Move to another control with Tab, then return with Shift+Tab or click back in the field. Turning on **Show pill in text fields** before opening Firefox can also help.

For Notepad++ and other Scintilla editors, use a writable UTF-8 document with one cursor or one ordinary selection. Dismiss autocomplete and enable **Paste via clipboard**. Multiple cursors, rectangular selections and virtual space are unsupported.

LibreOffice Writer and some Java and Flutter apps can report only the window or the field value to Windows UI Automation. Transcriber cannot verify the cursor in those fields. Dictate in a standard editor such as Notepad and transfer the text yourself.

With **Paste via clipboard**, Transcriber tries to restore ordinary browser copies together with their source address and browser identifiers. If it cannot save a supported copy completely, it leaves the clipboard untouched and skips the paste. Text marked as private follows the [clipboard rules above](#which-fields-work).

### Linux dictation

During setup you can grant access for dictation or come back to **Settings → Dictation** later. Only options available on your desktop appear.

- **Shortcuts**. On Wayland, choose **Allow shortcuts** if offered and confirm the keys in the system dialog. Registering an AppImage can open this dialog directly.
- **Permissions**. On GNOME, choose **Enable accessibility** if apps need it to report text fields. Check what changes before you confirm. A green checkmark means accessibility is already on.
- **Allow pasting in other apps** is a [separate permission](#allow-paste-on-wayland). You only need it for fields that require clipboard paste.

If dictation doesn't start, check the following.

- **No pill?** On Wayland, approve the shortcut in the system dialog. If offered, choose **Change shortcuts in system settings**. On X11, try another combination if the first is taken.
- **Set shortcut** means the desktop has no keys assigned to that action. Choose **Change shortcuts in system settings**, assign the keys and apply your changes.
- **No cursor detected?** Keep Transcriber running. Save your work, fully quit the other app and reopen it. Some apps only report their text fields when they start.
- **A selection stays unchanged in a GTK 4 app on X11?** Release the modifier keys, check the selection and confirm the pending dictation. Some single-line fields cannot be distinguished from masked entries. Choose another field if Transcriber cannot verify it.

### Web pages and other apps

Wait for the page to load. Click inside the field so you can see the cursor. A working address bar does not guarantee that the page exposes its own fields. If the field is still missing, open **Settings → Dictation → Text field not detected?**.

On Linux, use the option that suits you if it appears.

- **Enable system-wide** turns on accessibility for all apps in your GNOME session. It stays on after you quit Transcriber. Save your work, quit the browser or other affected app completely, then reopen it and click in the field.
- **Start from a terminal for one session** leaves your desktop settings unchanged. Save your work and quit the other app completely. In a terminal, put `ACCESSIBILITY_ENABLED=1` and a space before its usual launch command. This works for apps that support the option.

#### Allow paste on Wayland

1. Turn on **Paste via clipboard**. Under **Permissions**, choose **Allow pasting in other apps**.
2. Review the system request for keyboard and clipboard access. Screen and pointer access are not needed.
3. Return to your field. If the countdown is visible, confirm insertion.

On KDE Plasma with Wayland, Transcriber can ask before replacing unsupported or mixed clipboard contents. If you see **Replace clipboard contents?**, choose **Replace once** only if you can lose the current copy. The prompt shows a 30-second countdown. Choose **20 more seconds** up to ten times while the destination and clipboard remain unchanged. This does not extend the five-minute dictation limit. **Cancel** or expiry leaves your copy intact.

To revoke the saved permission, choose **Reset access**. If the desktop does not remember the grant, it can ask again.

### System support

Some older Wayland desktops cannot register global shortcuts. Try **Show pill in text fields** or an X11 session. [More about desktop support](#development).

#### Multiple displays on GNOME Wayland

The pill follows the active field when the desktop reports its position. If the position is missing, it may appear on another monitor. Drag it to the screen you need. No shell extension is required.

## Start at login

Open **Settings → Dictation → Startup and background**. **Start in the background at login** is on by default for new installations. Turn it off if you prefer to open the app yourself.

## Background mode

**Keep running on close** keeps shortcuts available when you close the window. A window closed to the tray stays hidden even if the tray disappears. Reopen Transcriber from the tray or launch it again. If you close during a recording or while the tray is unavailable, the window minimizes to the app switcher.

**Start in the background at login** keeps the window hidden until you open it. To exit completely, press **Ctrl+Q** in the app or choose **Quit Transcriber**.

## Updates and removal

Open **Settings → Updates**. Choose **Check GitHub** or the refresh button. Choose **Download**, keep the window open and finish any recording. Save open previews before choosing **Install now**.

- Windows reopens the app after updating. Linux may ask you to authorize package installation. Keep an AppImage in a writable folder.
- Before a manual update or removal, [quit Transcriber](#background-mode). Remove an installed package in your system’s app manager or delete the AppImage. Local data can remain. To erase it, [reset Transcriber](using-transcriber.md#reset-transcriber) before uninstalling.

## Development

<details>
<summary>Build and package the desktop app</summary>

Use the [pinned SDK](operations.md#local-flutter-sdk) and run `flutter pub get --enforce-lockfile`. Build on the target operating system. [Desktop packages](../.github/workflows/desktop.yml) pins the runner images, build inputs and packaging steps.

- **Linux** needs Clang, CMake, Ninja, pkg-config, `wayland-scanner` and development headers for GTK 3, AT-SPI, X11, Wayland client, GTK Layer Shell, libei 1.2 or newer, libsecret and GStreamer with the base plugins. The audio decoder links the static C++ runtime at build time (`libstdc++-static` on Fedora). Use the workflow's APT list for Ubuntu build and packaging dependencies. Run `flutter run -d linux` under the desktop session being tested.
- **Windows** needs Visual Studio with Desktop development with C++, the Windows SDK, ATL and the Visual C++ x64 runtime redistributable files. Run `flutter doctor -v` and `flutter run -d windows`. Distribution must comply with [Microsoft's runtime terms](https://learn.microsoft.com/en-us/cpp/windows/latest-supported-vc-redist). No certificate or publisher account is configured.

### Linux runtime and integration

Linux packages are built on Ubuntu 26.04 LTS. The DEB accepts either `packagekit-tools` with `pkcon` or `packagekit` 1.3.4 or newer with `pkgcli`. Transcriber passes the verified local package to one system client and leaves authorization to the desktop. It never retries with a second client after a failed or uncertain installation.

Linux uses the XDG FileChooser portal for audio imports, dictionary imports and exports, and transcript exports. The desktop session chooses the dialog. If the portal is unavailable, Transcriber opens a GTK 3 dialog with overwrite confirmation for saves. Cancelling ends the operation. Files must be accessible through a local path.

The AppImage includes Flutter, its plugins and the libei sender library. It has the Ubuntu build’s runtime requirements. It uses system GTK 3, AT-SPI, OpenGL, EGL, OpenGL ES 2, X11 client libraries, libsecret, GStreamer with the base and good plugins and a PulseAudio-compatible server such as PipeWire with pipewire-pulse. If FUSE is unavailable, launch with `--appimage-extract-and-run`.

Replacing a selection in GTK 4 on X11 requires the XTEST extension and the system library `libXtst.so.6`. Checking a separate keyboard window also requires XRes and `libXRes.so.1`. The app loads these libraries on demand. A missing library does not prevent startup.

**Settings → General → Accent color & app icon** changes the window, tray and applications menu icons on X11 and Wayland. DEB and RPM use a launcher for your account with the same desktop ID. Blue removes this override. An AppImage needs an existing menu registration. The downloaded file keeps its original icon.

GNOME may show the old icon in the dock and applications view until you choose **Restart**. Choose **Later** to keep working. Active recordings, pending dictation and unsaved audio block an immediate restart. The tray icon updates right away. On Windows, the accent also changes the matching Start shortcut. Pinned icons can stay cached.

Wayland shortcuts require the [Global Shortcuts portal](https://flatpak.github.io/xdg-desktop-portal/docs/doc-org.freedesktop.portal.GlobalShortcuts.html). GNOME uses XWayland for the pill. On KDE Plasma, the KDE portal handles shortcuts and GTK Layer Shell places the overlay. Field discovery through AT-SPI is independent of paste permission.

If the desktop preferences JSON is malformed, the library can still open. Transcriber leaves that file untouched, defers legacy import and disables automatic update checks, shortcuts and clipboard insertion for that session. Back up the profile before restoring a valid preferences file with the app closed. Settings stored in the damaged file cannot be saved until it is repaired.

### Package locally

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

</details>

## Validation

Double-click Stop and, on a pending dictation, Insert. Use a fast response and keep the compact pill visible. Verify a single insertion with no new recording. After the system double-click interval, click the microphone again and check that recording starts.

On GNOME, open a new X11 or XWayland editor from the overview. Focus a text field without switching windows first. Verify that dictation inserts there exactly once, including when the window manager announces the title bar before the focus change completes.

<details>
<summary>Test installation, dictation and updates in a disposable profile</summary>

Before the first desktop run, isolate app data from existing notes and settings. On Windows, use a separate disposable OS user account. On Linux, launch from a session with an isolated `HOME` and isolated XDG data, config, cache and state directories. Use synthetic data only.

Test field discovery on a private session bus with a separate settings backend. With AT-SPI off on GNOME, open **Enable accessibility** before finishing setup. Cancel and continue. In settings, open **Text field not detected?**, expand the terminal instructions and dismiss the dialog. None of these actions may request a settings change. Choose **Enable system-wide** once, close the dialog before the reply and check that the confirmed state appears. Only `IsEnabled` may change. Reopen the app and check for the green checkmark. A locked, disabled setting or a different desktop must not offer activation.

Restart the browser and check a search field, a multiline editor and a password field. The pill must stay hidden for passwords. On Wayland, accept or decline **Allow shortcuts** during setup and verify that completing setup does not repeat the request. Test clipboard permission separately.

On a disposable Windows 11 account, open the packaged EXE in English and German. Check both system themes, display scaling and keyboard navigation. Cancel before installation and confirm that no installed app or shortcuts appear. Try a nonempty directory, then choose a new local folder containing spaces and a non-ASCII character. Confirm the shortcut choice, Start and Send to entries, and both launch and close on the final page. Verify a second installation preserves the folder and shortcuts. Check that an in-app update bypasses the wizard, reopens the app and preserves local notes. After uninstalling, check that unrelated files are intact.

The desktop workflow builds a separate debug target, `test/desktop/audio_handoff_app.dart`. The driver in `tool/desktop/check_audio_handoff.dart` opens two synthetic files across cold and second launch and verifies their previews, original bytes and process exit. Only the release target is packaged. Windows also runs the native editor test in `test/windows` in a disposable session. It checks insertion, focus changes, selection and protected fields.

Windows exposes visible pill status, draft and waiting countdown through the accessible client description and clears it when hidden. The editor keeps focus. Check this with Narrator while pausing and resuming a synthetic dictation.

In **Set up the dictation pill**, switch between wide and narrow windows. Check that the selected step, visible page and chosen options agree, and that **Next** works without scrolling to the last option.

Open the compact pill, dismiss it and reopen it while it closes. The pill should expand from the center to reveal the waveform, timer and buttons without moving the window or taking focus. Check that clicks outside the visible shape reach the app underneath. A press that starts before the discard button appears must not cancel the take. Turn on reduced motion mid-transition and check that the pill settles immediately.

Dictate enough text to fill at least six lines. Check that the controls stay still and remain clickable, the lines scroll together through a fixed fade below the top margin and the newest words remain readable. Drag the pill by the text. Check that the final insertion includes words that have left the preview.

Start a new take with a short phrase. Inspect the first line frame by frame, including the first pixel of growth. The pill should start compact and grow to one line without briefly returning to the previous height. The first line and each new line should become readable as soon as the full letters fit, while the pill finishes expanding. Repeat with larger type, with reduced motion and immediately after dismissing the previous take.

To isolate preview latency, replay timed synthetic drafts. Measure from receipt of each draft to the first legible frame. Check the first line, words on an existing line and a line break separately. A stopwatch started when speech begins also measures audio capture, transmission and recognition. Delay the first OpenAI correction and check that the next draft appears beside it. Hold insertion open after stop and verify that the pill receives the last revision. Insertion proceeds without waiting for a minimum display time.

The Linux package check runs a GTK editor in a separate process on a private X11 display and accessibility bus. It focuses the field before the listener starts, checks insertion and replacement in the middle of existing text and switches to a password field during the next take. A second fixture checks that a late notification from a different window leaves the active field intact. It then reports simultaneous focus in a web page and the native toolbar. It checks that an old take cannot write, that preview preserves the selected address and that disabling paste leaves the selection intact. It also checks a Qt editor with its own focused viewport, rejects a competing control and verifies that a clipboard manager cannot consume a pending paste on behalf of the target.

On X11, repeat with a GTK 4 text view and search box. Hold Shift during delivery, then release it and verify that confirming with the usual shortcut replaces the selection once. Change the range before releasing the confirmation keys and check that the host refuses the stale destination. With a slow receiver and a separate clipboard reader, check that the receiver gets the dictation and the original ordinary copy is restored afterwards. Repeat two short dictations in quick succession on both X11 and Wayland. If the second selection changes during the clipboard handoff, the text must wait for confirmation.

Repeat the late-start case with an existing Qt field, browser address bar and web-based editor on GNOME and KDE Wayland. Check automatic display and both shortcuts. With the caret in a web field, press Ctrl+L before the first dictation. Check that the selected address survives preview and discard. Dictate again with paste enabled and verify that the finished text replaces the selected address once. The web field must remain unchanged.

Span a browser window across two displays. Focus search fields on opposite sides in turn and move the window while the pill is visible. Check that the selected preset follows the field without stealing focus. On GNOME Wayland, check native and XWayland windows and switch between equal-sized windows on different displays. Test a long page, a restored keyboard grant, an empty clipboard and a protected clipboard. Verify one insertion into the original field and no insertion after switching windows during reconnection.

With an isolated Linux profile, switch off **Start in the background at login** and finish setup. Check that no login entry appears. In a second fresh profile, keep the default and verify that the entry appears only after **Done**. Confirm that settings reflect the choice. With AT-SPI unavailable, verify that completing setup and using the shortcut leave the app running without recording. Start with `--autostart`, verify the window stays in the background, then reopen normally. Test launch with no tray and no shortcuts as well. Turn the switch off and check that a stale login command exits. Test both launch orders with a browser and a web-based editor.

With the main window hidden, trigger dictation before an editor is available. Only the pill should appear. Then focus a verified field that needs clipboard paste on Wayland. Check that **Cancel** dismisses the offer and **Allow** opens the system prompt. The main window must stay hidden on approval, denial and retry. Open it explicitly and verify that the help and setup actions still work.

Install the AppImage with an external AppImage manager in a disposable profile. Check the applications menu, **Open with** and the running window before and after registration. Upgrade a profile with two launchers for the same file and verify that one icon remains and the portal can register the app. Check a separate version, a disabled launcher and a manually edited entry. Verify that disabling registration leaves the external launcher and login choice unchanged.

Move, resize, maximize and restore the window in both layout modes. Check the outline around all four corners on dark and light backgrounds. It should disappear when maximized and return on restore. Check that long titles and dialogs leave the controls usable. Exercise the tray menu with a saved note open, also after a panel restart. Close to the tray, lock and unlock, suspend and resume, then restart the tray host. Verify that the window stays hidden throughout and that the tray and launcher can each reopen it. Repeat with a login launch, including a duplicate login command. Check the quit confirmation during a note recording and verify that cancelling keeps it usable. After quitting, verify that the pill disappears and another process can register the same shortcut.

On Windows, scroll down in Settings, minimize and restore the window. Repeat with **Keep running on close**, then reopen the app. Check that the scroll position and selected section stay in place. A subsequent resize must still update the layout.

Use disposable profiles, a virtual microphone, a synthetic editor and an offline provider fixture. Check a fresh launch, language and theme changes, narrow and wide layouts, tab order, reduced motion, unavailable storage and retry. Open filenames with spaces and non-ASCII characters on cold and warm starts. Confirm that open dialogs, recordings and unsaved results survive a second launch. Compare source hashes after deletion and compare exported text with **Share note → Copy text**. Play a different test tone before, during and after a pause. Only the two unpaused tones may reach the WAV or dictation client.

Resize through 720 logical pixels with search open. Check the model shortcut and its sidebar selection, then close to the tray and reopen from both the icon and the launcher.

Test an assigned shortcut, a rejected binding, tap, hold, pause, discard, active-monitor placement, drag, reset, background close and relaunch. Check both X11 and Wayland with the matching GNOME or KDE portal. On Windows check the actual Copilot hardware if available.

Verify that two takes at the end and one in the middle preserve the original text. Start without a field and focus one while speaking, then repeat after leaving and returning to the original field. Verify direct insertion at the current caret for both tap and hold. Switch windows while speaking and stop with a verified field focused. Check the original field within the active window and the fallback in a different window. Switch again while the provider finishes. Confirm that the result waits for the check mark or dictation shortcut, inserts once and expires after five minutes. An automatic stop must never redirect text.

Check that passwords and read-only fields reject insertion. Select a word in either direction and repeat with the whole field. Verify that previews and discard preserve the selection and the final text replaces it once. Interrupt the connection during stop. If **Insert draft here?** appears, verify that the selection stays intact until confirmation. Repeat and discard the draft. Move either endpoint after stop and confirm that a detectable change prevents automatic delivery. In a formatted web editor, repeat across two paragraphs and change only the start of the selection.

Paste twice with a screenshot on the clipboard, then with mixed LF and CRLF text. Check the restored image, text bytes, formatted text and a copy made during paste. Offer synthetic protected plain text. Check that the host inserts once without prompting, requesting the protected text or restoring it. Repeat with clipboard fallback off and verify the copy remains intact.

On Windows, copy plain and formatted text from a local test page in Chromium, Firefox, WebView2 and Electron. Verify one insertion and compare the restored formatting and browser source data byte for byte. Delay the page's Ctrl+V handler by one second and check that the field receives the dictation exactly once, including when quitting Transcriber during the delay. Repeat with a protected plain text offer and verify that neither text nor source data is requested.

On Windows, start a fresh browser, Electron or WebView2 app and test the first field before opening an accessibility inspector. Check a formatted web editor, a focusable static group, a Windows Forms text box and a WinUI search box. Delay the receiving app's paste handler and check that it receives the draft once. Repeat with a receiver that ignores the shortcut. Verify that cleanup finishes and preserves a newer copy even when the user quits.

The Linux package check runs `test/linux/wayland_paste_test.cc` against a private D-Bus portal to verify protected text replacement and refusal after a target change or permission loss before dispatch. It also checks a Qt editor with its own focused viewport, rejects a competing control and verifies that a clipboard manager cannot consume a pending paste on behalf of the target.

On X11, repeat with a GTK 4 text view and search box. Hold Shift during delivery, then release it and verify that confirming with the usual shortcut replaces the selection once. Change the range before releasing the confirmation keys and check that the host refuses the stale destination. With a slow receiver and a separate clipboard reader, check that the receiver gets the dictation and the original ordinary copy is restored afterwards. Repeat two short dictations in quick succession on both X11 and Wayland. If the second selection changes during the clipboard handoff, the text must wait for confirmation.

On KDE Wayland, check that supported copies survive portal closure and repeated pastes. Cancel a one-time replacement, change the copied item while the question is open, then confirm a fresh request. Only the last case may replace the copy. On GNOME Wayland, repeat after clearing a previous copy. Distinguish an empty selection from an owner that does not respond.

In a sandboxed web editor fixture, test a plain input, text area and editable document. Verify request, rejection, retry, revocation and restart on Wayland. Check that the OS reports keyboard and clipboard access with no screen streams and that a grant never starts recording.

</details>
