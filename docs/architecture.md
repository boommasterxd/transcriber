# Architecture

## Typography

Use the shared Geist Sans text theme for the app, keyboard and Flutter overlays.
Reserve bold for headings, use semibold for titles and tabular digits for timers.
Flutter registers the local static weights from the font manifest on every engine.
The native desktop pill loads the same assets privately through Fontconfig on
Linux and a GDI+ private font collection on Windows. Neither installs fonts
system-wide. Keep both package checks in sync with the manifest.

## Interface icons

Use `AppIcons` in Flutter. The offline font contains only the required
`lucide-static` 1.94.0 glyphs from the upstream font and codepoint map.
Keep the font, Dart constants and bundled license in sync when adding icons.
The two native overlays draw the corresponding 24-unit Lucide paths from
`desktop/pill_icons.h`. Keep provider logos and launcher artwork separate.
Use [motion_icons.dart](../lib/ui/widgets/motion_icons.dart) for completion
and playback changes. A check draws on confirmation. Pause and play share
one reversible outline in compact controls, the player and native pills.
Render existing states at rest when opening a view. Keep the action's
semantics, focus, hit target and hold gesture independent of its painter.

Render Flutter glyphs with [MotionIcon](../lib/core/theme/hover_icon.dart).
A button or [HoverTarget](../lib/ui/widgets/hover_group.dart) supplies hover
for its full hit area. Nested actions own their feedback. Use one `HoverGroup`
per related set of controls or scrollable list. It moves one painted highlight
between enabled targets while selection and keyboard focus stay independent.
Use the timing values in `AppMotion` and keep pointer animation out of layout.
Respect reduced motion and leave touch actions independent of pointer hover.
The native pills animate their shared contours inside fixed button bounds.

Use [SelectionTrack](../lib/ui/widgets/selection_track.dart) around related
variable-height choices and mark each row with `SelectionTarget`. The selection
travels independently of hover and focus. A second choice redirects it from
its current position. At rest the selected row paints its own background so
scrolling and filtering keep the tint attached to the item. Reserve space in
each row for an optional `trailing` mark, which moves with the background.
Use `SelectionSlide` for fixed cells. Both use the same `AppMotion.selection`
timing and `travel` curve. For swipeable pages,
[PageDots](../lib/ui/widgets/page_dots.dart) follows the page controller.
With reduced motion, show the selected destination immediately.

Use `MotionIcon.action` for interactive delete, backspace and remove buttons.
Its contour listens to the hover state directly so only the glyph repaints
in the context menu's `coralInk` on hover. The menu keeps its
destructive color at rest. Assign window colors by action because restore
shares its glyph with copy. Minimize uses `mintInk`, maximize and restore use
`amberInk`, and close uses `coralInk`. These cues also work with motion disabled.

## Shared interaction rules

- Derive live, paused and busy controls from `DictationState`. The desktop pill sends explicit control flags to both native renderers. Keep field access and focus handling native. Match protected identifiers in Kotlin and C++ using ASCII separators, digit boundaries and camel case, without reading editor contents.
- Keep the microphone and shortcut threshold in `recordingHoldDelay`. A global shortcut begins immediately and uses the threshold on release. A pointer waits for a long press before starting.
- A second tap on Stop must never turn into a microphone tap when a fast result replaces the button. The Android keyboard and pill use Flutter's double-tap time and distance. Both desktop hosts use the system double-click interval after a click on Stop or Insert. A new keyboard shortcut remains independent of the pointer.
- Use the shared `note_actions.dart` and `note_export.dart` paths from the library and detail screens. Swipe deletion retains immediate undo.
- Library search, dictionary editors and the installer path share [`pillInput`](../lib/ui/widgets/pill_input.dart). Disabled fields keep the same outline as unfocused fields. In the dictionary, keep search beside the term count. Place file actions and help next to the add button or the capacity notice. Expose import directly when the list is empty.
- Put horizontal padding inside the interactive surface so hover, focus and activation cover the same area. Use `AppTheme.actionInset` for text actions and a square target for an icon alone.
- `TextDocument` saves notes and dictionaries through the system picker. `DictionaryFile` parses a bounded local preview. Only confirmation submits the batch through `SpeechPreferencesController`, using the same validation and storage as a pasted list.
- `UpdateController` owns the shared release listing and progress. `DesktopUpdates` binds a verified download to its release and, for AppImage, its original digest. Android downloads in the background and exports verified APKs on request.

## Scope

Transcriber is a Flutter application for Android, Linux and Windows. It accepts recorded, selected, opened, or shared audio and produces a `TranscriptNote`. Its dictation keyboard and optional floating pill insert transcription into the active text editor. Batch transcription is required for notes and summarization is optional. Each stage independently selects OpenAI or Google Gemini.

There is no local inference, model download, FFmpeg conversion, or foreground processing isolate.

## Dependency Direction

The dependency direction is:

```text
UI -> Riverpod state -> services and repositories -> models and integrations
```

- `lib/core/` owns localization, theme, and presentation utilities.
- `lib/data/models/` owns framework-independent application values.
- `lib/data/catalog/` owns the two providers and their defaults.
- `lib/data/database/` owns Drift tables, migrations, and the generated schema adapter.
- `lib/data/repositories/` owns typed settings and note persistence.
- `lib/services/` owns audio, provider REST and WebSocket, processing, share, platform-channel, and storage boundaries.
- `lib/state/` owns Riverpod dependency wiring and application state.
- `lib/ui/` renders state and delegates work.
- `android/` owns Android entry points and bounded share-file copying.
- `linux/runner/` and `windows/runner/` own the desktop window, file handoff, shortcut and editor integrations.

`lib/ui/navigation.dart` keeps the app-facing navigator facade. Record and processing screens call focused route functions in `processing_navigation.dart` and `navigation_routes.dart`, respectively, so route construction does not create reverse imports into the facade.

Settings use framework-independent `AppearanceSettings`, `TranscriptionSettings`, and `SummarySettings` values. Flutter theme modes and accent colors are mapped only in `lib/core/theme/`. `TranscriptNote` groups recording metadata, processing origins, and generated content. Drift tables persist notes, and the migration reads the legacy flat JSON format.

## Entry Points and Bootstrap

`lib/main.dart` declares five entry points.

- `main` renders the normal application.
- `installerMain` runs the Windows installer interface without starting the main app. The VM retains the named entry point on all platforms. It returns before Flutter initialization outside Windows so release builds can omit the installer implementation.
- `shareMain` delegates to `lib/share_entrypoint.dart` for the translucent Android share target.
- `keyboardMain` delegates to `lib/keyboard_entrypoint.dart` for the Android input method.
- `pillMain` uses the same lightweight entry point for the optional Android 13+ accessibility overlay.

The main and share entry points mount a startup view before loading dependencies. On the main entry point, Android 12 and later animate a waveform on the system splash screen. Earlier versions show the same artwork as a static drawable. Flutter continues the artwork in the system light or dark appearance while dependencies load. The ready app mounts immediately and the startup artwork fades over it. With system animations disabled, the artwork stays static and disappears as soon as the app is ready.

`loadAppBootstrap`:

1. opens the Drift database;
2. atomically imports legacy SharedPreferences data once;
3. checks ownership of [legacy recordings](cache-lifecycle.md#lifecycle) in batches after the import;
4. loads settings and provider connection state without historical transcripts;
5. supplies the initialized dependencies to the startup gate, which injects them into Riverpod and mounts the app surface.

A startup failure closes any database opened by that attempt and shows a retry action. The share startup view also supports dismissal. Orderly share shutdown drains current processing, waits for startup maintenance, closes the owned database and then finishes the native activity. Detachment requests cleanup without waiting for another native finish call.

After the app surface mounts, maintenance runs cache cleanup and removes obsolete credentials that still need cleanup. The regular app also retries the durable retained-audio deletion queue. Both entry points use the [shared quota at reservation time](cache-lifecycle.md#limits).

SharedPreferences holds local feature-tip preferences, the last suggestion and its display time. The legacy migrator also uses SharedPreferences to read the old payload and remove eligible source values after the Drift commit. See [persistence](#persistence) for the cleanup and retry behavior.

On Android the normal entry point opens Android's Storage Access Framework through `AudioImportPickerService` and the native `AudioDocumentPicker`. The picker accepts one openable `audio/*` content URI with a temporary read grant. Android activity state retains only the pending document request code. After system recreation, the normal entry point checks once for the returned document and offers it after onboarding. An explicit confirmation starts cloud processing. A new pick supersedes an unfinished recovery, and dismissing the offer deletes the app-owned copy. The original stays with its document provider.

Android text imports and exports time out after 30 seconds. Cancellation closes an open descriptor and signals the provider off the main thread. If a provider stalls, one other document can proceed. Two stalled operations exhaust the bounded pool until one finishes. A timed-out export can leave partial content in the selected document.

The document picker and native share activity copy external audio once into app cache through the same process-wide single-worker executor, with one bounded waiting slot. `RemoteAudioImportSource` binds the non-exported `AudioImportService` in the private `:audio_import` process. Asynchronous Binder requests and replies keep foreign-provider calls off both main loopers. A reliable pipe relays bounded audio to `ShareAudioCache`, which keeps cache writes, quotas and ownership in the main process. Descriptor lengths travel separately for quota reservation; pipe reads continue through EOF to check errors. Releasing the binding terminates the helper process on its provider-independent main looper. The deadline is 60 seconds from the document result or share import start. Dart registers the validated copy in place. The native share activity is the media-sharing entry point and uses the first URI for `SEND_MULTIPLE`. Audio `VIEW` and share filters enter through that path, including explicit media intents forwarded from the launcher. An early `getInitialSharedPath` call waits for a completed import. Activity destruction, explicit finish, or the deadline cancels pending work. Native code owns descriptors, streams, cancellation signals and incomplete files until handoff. Late handoffs after dismissal are discarded. Process cancellation runs independently of the bounded file-cleanup queue. No provider API keys, transcript state or Flutter engine are passed to the helper process.

The keyboard entry point deliberately loads only the database, settings repository, active settings, and secure credential boundary. It does not load notes or run cache cleanup. `TranscriberInputMethodService` owns a dedicated `FlutterEngine`. When Android recreates the input frame, the service detaches the old Flutter view and connects a fresh view to the same engine. The input container measures up to 312 dp high. Fullscreen extract mode is disabled so Android cannot expand the dictation surface over the application.

Native Android code owns the editor lifecycle, microphone capture and `InputConnection`. Flutter owns the session controller and keyboard presentation. The Standard manifest removes the pill service. Flutter and Android use the same `STANDARD_EDITION` build definition for settings, tips and update selection. In Full the pill has its own engine, which Android releases after the overlay stays hidden.

Dictation is optional. The keyboard and pill use the shared **Speech to text** selection. The keyboard setup covers microphone access, enabling the input method and selecting it. The pill setup covers microphone access and enabling its Android accessibility service. Both offer an expandable guide for the available controls.

### Windows installer

The [Windows installer](../tool/package/windows/installer.nsi) extracts a temporary copy of the bundled app and starts it as `TranscriberSetup.exe`. The Windows runner selects `installerMain` for the wizard and skips desktop host initialization. The [installer UI](../lib/ui/desktop/installer/installer_app.dart) shares the app window, theme, language switch, navigation rail and transitions with setup. It does not open the notes database, load saved API keys or register dictation shortcuts.

[WindowsSetup](../lib/services/desktop/windows_setup.dart) validates the chosen folder and publishes the folder and shortcut choice by renaming a completed UTF-16 file in the temporary directory. NSIS monitors the child process, checks the destination again and installs from the original archive. The [installer footer](../lib/ui/desktop/installer/installer_progress.dart) shows completed stages as a blue fill behind the current step. An optional `copied` marker tells Flutter that extraction finished and Windows registration is next. Only the `installed` marker confirms success. The `failed` marker or a timeout ends the wait with an error.

Only an explicit launch choice opens a fresh install. Silent installs and in-app updates bypass the wizard. In-app updates require an existing installation and reopen the app on success.

### Desktop host

Linux and Windows use `main` and the same providers, database and routes. Platform-specific assets load the tablet typeface locally. A single GTK application or a per-session Windows instance forwards file paths to one host. The `app/desktop` channel returns pending paths when `DesktopGate` announces readiness and delivers subsequent requests as events. Both queues are bounded at eight. The gate waits for setup, an available page and any running import, recording or processing. A saved processing result can be replaced. Dialogs, errors and unsaved results remain in place.

`WindowFrame` paints one set of window buttons in the page toolbar. A thin outline separates the restored window from the desktop. Both hosts take the color from the app palette and strengthen it when Flutter reports high contrast. Maximizing removes the outline.

GTK draws the outline in the existing shadow or solid resize grip, preserving the rounded corners and matching input region. Install the frame style before realizing the Flutter view so the first Wayland buffer already has the final size. Windows 11 uses the Desktop Window Manager (DWM) border to follow the system corner shape.

Each page reserves the button width in its toolbar and uses the same top and side insets. Desktop tooltips wait 600 ms on hover. Resizing through 720 logical pixels adds or removes the reader beside the same library, keeping search and scroll state. Settings shortcuts open the requested page with the sidebar whenever it fits. Desktop dialogs use equal top and bottom insets of `AppTheme.captionHeight` to stay centered and clear the window controls. The navigator retains the system's actual safe area. The separate `app/window` channel connects move, resize, system menu and window-state handling to GTK and Win32, including during startup and recovery. Closing follows the configured [background behavior](desktop.md#background-mode).

Background mode owns a Windows notification icon or a Linux StatusNotifierItem and a two-action D-Bus menu. The Linux item uses a private session-bus connection so turning the option off removes it without terminating the app. Tray registration changes never show a hidden window, including after a shell restart or session unlock. With a tray host, closing to the background hides the main window and keeps the engine available for shortcuts and audio handoffs. On Wayland, GTK remaps the children before the new parent surface exists. A fresh allocation after mapping lets Flutter reattach its subsurface even when the window size is unchanged. An active note recording keeps the window reachable in the task switcher. If the panel has no tray host, Linux also requests an actionable notification during background operation and withdraws it on return, tray availability or exit. The tray, settings, local quit shortcut and ordinary foreground close share one exit handler. It checks for unsaved audio and revokes live dictation before shutdown. Destruction of the native host releases hotkeys and closes portal sessions.

Fresh desktop setup suggests Ctrl+Shift+D on the pill step. The final step groups start at login, background operation and update checks. All three default to on. The login choice stays in memory until setup is saved. The host checks ownership before applying it. The default shortcut is bound only after setup. An explicit shortcut change can open system configuration earlier. The desktop gate synchronizes clipboard preferences so users can request or revoke the separate Wayland grant. Recording and automatic field observation stay inactive until setup is complete. On Linux the editor checks that the AT-SPI bus is available before registering focus listeners.

On Linux the per-user [XDG autostart entry](https://specifications.freedesktop.org/autostart/latest/) is the single source of truth for **Start in the background at login**. A verified login launch keeps the main window unmapped on both X11 and Wayland until explicit activation. A duplicate login launch leaves the existing window alone. A regular launch still presents it. Login and closing to the background are independent.

Desktop import uses the system file picker or the open-file handoff. Both paths use the [working-copy boundary](cache-lifecycle.md#lifecycle) before processing. In-app imports save automatically. External handoffs use the shared preview and require Save. The streaming writer checks the model budget before queuing each PCM write, bounds its backlog to three seconds and finalizes a WAV header before retention. A single microphone owner prevents simultaneous note and dictation capture. Linux pulls bounded mono PCM chunks from a GStreamer appsink on a worker. Pause closes the source so queued speech cannot reappear on resume. Windows uses the recording plugin. The desktop playback adapter uses GStreamer or Windows Media Foundation. **Share note** supplies plain text to the Windows share sheet with copy and file export available when the sheet is unavailable.

The Linux AppImage offers a per-user launcher during setup and under **Settings → Dictation**. A fixed link points at the selected executable so its filename never appears in the desktop entry's command. When a session address is available, Linux registers its installed desktop id on a fresh D-Bus connection before requesting shortcut access. This also handles terminal launches and AppImages registered after startup. GNOME and KDE still own the shortcut assignment.

For [externally managed AppImages](desktop.md#appimage-setup), the Linux runner checks a bounded set of user launchers off the UI thread. GIO checks visibility. The command and `TryExec` must agree and identify the running AppImage. Only an unmodified Transcriber registration for that file can switch automatically between a visible launcher and a `NoDisplay=true` entry without MIME associations. This keeps `com.transcriber.app` available to the shortcut portal while the external manager owns the visible launcher. Discovery never runs a launcher command or changes login settings.

## Adaptive Presentation

From 720 logical pixels, recording and processing routes leave the library visible. For automatic saves, the unfiltered sidebar mirrors the reader's preview at the top of the history while summarization runs. The preview has no actions and does not change stored counts or pagination cursors. Cancellation or failure removes it. The saved row replaces it by ID when history refreshes. The processing route selects the saved ID in the existing library and returns control to its reader. Widening a standalone note follows the same path. Narrow windows retain a single reader with Back navigation. Settings keep the selected section inside the adaptive layout across width changes.

The app, installer, startup screen and keyboard share [`AppTheme.forView`](../lib/core/theme/app_theme.dart). It keeps the current light and dark themes for the platform, accent and contrast setting. Rebuilding the same screen must not restart a theme transition. Choose a control's role in the widget and define its appearance in the theme. Keep content layout, gestures and animation progress in the widget.

- [`AppPalette`](../lib/core/theme/app_palette.dart) supplies the neutral `controlOutline` for text fields, tabs, inactive switches, unchecked tasks, chips and pills. It measures 0.75 logical pixels in normal contrast and 2 in high contrast. Dividers, focus, validation errors and gesture progress have separate roles. The native GTK and Windows pills receive both the color and the width from Flutter.
- [`AppFields`](../lib/core/theme/app_fields.dart) defines all input border states explicitly. A generic border alone lets Material substitute its own stroke on disable. The API key field uses the same states with a smaller corner radius. Apply platform density only once. The horizontal dictionary editor sits inside an outer decorator, so its inner field uses standard density to keep the caret and text centered.
- [`AppButtons`](../lib/core/theme/app_buttons.dart) provides button variants, label metrics and selection styles. [`AppSurfaces`](../lib/core/theme/app_surfaces.dart) supplies cards, pills, menus, tooltips and dialogs. Segmented controls use the same fill and outline as neutral cards, with smaller corner radii and a sliding accent highlight. The install button and its progress fill share the same button surface and label geometry.
- [`AppRows`](../lib/core/theme/app_rows.dart) sets the spacing and typography for preferences and navigation. The expansion tile theme keeps the same shape when opening and closing help. [Field actions](../lib/ui/widgets/pill_input.dart) use the same icon size and switch to a static Lucide glyph when disabled.

Solid controls use `controlFill` and `onControlFill`, including the native desktop pill. Blue buttons use white content with a [documented contrast exception](decisions/accessibility-limitations.md). An off switch uses the same `body` color as a settings action icon for its thumb. Disabled controls dim their content while retaining the inactive outline.

[`AppCanvas`](../lib/core/theme/app_canvas.dart) defines the soft accent gradient shared by pages, dialogs and bottom sheets. The selected accent fades to white in light mode and black in dark mode. High contrast removes the tint. Reserve backdrop blur for floating controls. Floating messages are centered within the safe area and limited to 480 logical pixels. They enter and leave with a short fade and slide while retaining Material's action, swipe and timeout behavior.

**Use one card per task or result.** Group settings people change together or related controls in a setup step. For example, a model and its processing speed share a card. Setup and settings share the same model cards. Group transcripts by time period in one card per period, including in the sidebar. Keep headings above the cards and extend inset dividers beneath the source icons. Selection belongs to one transcript. Keep sidebar navigation, tabs and recording controls on the canvas. Place collection tools above the results. In the dictionary, left-align each row of individual term cards directly on the canvas. Keep the heading, count and controls above the terms. Inside a group, separate rows with spacing or dividers. Avoid nested cards and show hover feedback only on interactive targets.

Show empty states, permission requests and errors directly on the page or pane background. Keep the illustration, message and recovery actions together without a surrounding card. Use [`StateMessage`](../lib/ui/widgets/state_message.dart) for short messages. Keep field-specific feedback next to its control inside the existing group.

Use [`SurfaceCard`](../lib/ui/widgets/surfaces.dart) for content and `SurfaceCard.sliver` for long transcripts, lists and dictionaries so rows stay lazy. [`PreferenceLayout.card`](../lib/ui/widgets/preference_layout.dart) accounts for the padding already included in row targets. [`SettingsRows`](../lib/ui/screens/settings/widgets/settings_rows.dart) adds dividers and optional expansion. Use `SettingsRows.embedded` for steps within an existing card. Settings and onboarding share the same groups.

`AppSurfaces` paints white cards in light mode and charcoal cards in dark mode. Both use a fine outline. Reserve the accent tint for a primary preview or summary, with at most one highlighted card per setup step. High contrast uses a solid fill and a stronger outline. `AppTheme` sets the corner radius, content inset and gap in logical pixels (16, 16, 12 on desktop and 24, 20, 20 on mobile). Keep focus rings and touch targets intact.

Use [`DialogFrame`](../lib/ui/widgets/app_dialog.dart) for dialogs and [`showAppBottomSheet`](../lib/ui/widgets/app_bottom_sheet.dart) for sheets. Both paint the themed canvas through `AppModalSurface`, beneath focus and press feedback. The theme supplies one neutral outline and a 45% black backdrop. Only the top corners of a docked sheet are rounded. System dialogs retain the platform layout.

Use [`DialogHeading`](../lib/ui/widgets/dialog_heading.dart) for app dialogs and modal sheets. Pair the localized heading with a decorative action icon or provider logo. Use the destructive color for irreversible actions. On narrow screens the title can move below the symbol and controls to keep words together. Blocking operations use [`AppProgressDialogRoute`](../lib/ui/widgets/app_dialog.dart), which reads the dialog theme directly and shows a live status without a close button.

The frame reserves the same top and side inset, including space for the mobile drag handle. `DialogHeading` centers the outer circles on the same horizontal line and keeps each circle as far from the top as from its nearest side. Keep this spacing in the frame when adding a sheet. Phone and tablet sheets use a drag handle, Android Back and an accessibility dismiss action. Keep the header close button exclusive to dismissible desktop dialogs. Use `AppBottomSheetFrame.scrolling` for short forms so the title scrolls with the content on mobile.

Use `FadingScrollView` for vertically scrolling content and `FadeEdges` around lists and slivers. Each viewport fades only the edges with more content, including in dialogs and bottom sheets. Place fixed controls outside the fade. Keep horizontal pagers and text editing independent of these overlays.

The app and installer share the scrollbar style in `AppSurfaces`. Let Flutter supply desktop scrollbars. Explicit scrollbars such as the Android privacy reader inherit the same pill shape, width and state colors. The theme keeps the thumb 12 logical pixels from each end without reducing the scrollable area.

`canvasFades` aligns the top and bottom fade strips with the gradient on all modals and on desktop and tablet pages. Sampling in surface coordinates keeps the gutters continuous across independently scrolling columns. The strips interpolate at most 129 pairs of vertices each, avoiding a mask over the full viewport. Solid surfaces can supply their own color. Phone pages and high-contrast layouts keep the single-color fade.

`AppMotion` in [app_theme.dart](../lib/core/theme/app_theme.dart) sets timing by action across phone, tablet and desktop. Use `travel` for changes in size or position that start and end at rest, `enter` for short reveals and `fade` for complementary opacity changes. During route transitions the incoming page becomes available to touch and screen readers together at half opacity. Keep gesture tracking and audio feedback independent of these transition durations.

| Action | Duration |
|---|---|
| Press, hover, feedback | 90, 120, 160 ms |
| Move the hover highlight between controls | 185 ms |
| Reversible icon motion, one-shot icon gestures | 300 ms, 600 to 900 ms |
| Replace a symbol or view, change selection | 200, 220 ms |
| Expand, collapse | 260, 220 ms |
| Enter, exit a page | 300, 240 ms |
| Open, close a sheet or recording surface | 340, 280 ms |

Respect `MediaQuery.disableAnimationsOf` for transitions and continuous motion. The desktop window combines Flutter's preference with GTK's `gtk-enable-animations` or Windows' `SPI_GETCLIENTAREAANIMATION`, including runtime changes. The pill receives the combined value. Its native painters share [pill_motion.h](../desktop/pill_motion.h) for reversible visibility, 200 ms layout and playback transitions, and the same 3.6 s waveform and 1.15 s progress cycles as Flutter. Keep the control row anchored as captions arrive. Revising a caption must preserve the wave's phase and level.

`VoiceRibbon` draws a common, illustrative waveform. Recording, keyboard, pill and playback views share a visual response curve for RMS levels (average signal energy, expressed in dBFS). It rises immediately above the noise floor, eases into loud peaks and reacts faster to rising than falling levels. Compact views use more vertical space inside the existing bounds. This changes neither microphone gain nor layout. Processing uses a repeating animation and staggered dots. `MotionLoop` stops when the subtree is inactive or the user requests reduced motion. Reduced motion keeps the waveform still and shows a static hourglass in Flutter or static dots in the native overlays.

The main and share engines synchronize the saved accent with Android through `LauncherIconChannel`. The allowlisted launcher aliases target a short-lived `LauncherActivity`. It opens the stable `MainActivity` task with a fresh intent and finishes. This keeps Android from closing the current screen when the running alias is disabled. Changes run serially off the UI thread, in one package-manager update on Android 13 and later. Earlier versions enable the chosen alias first. Startup reconciles the saved preference with the enabled alias. Android controls the adaptive icon mask and system theming.

At 720 logical pixels the library and settings switch to adjacent navigation and content panes. The setup rail also requires enough height and space for scaled text. Desktop setup fades between the selected forms in place, skipping unrelated steps. The library fades over the final setup canvas. Android retains its paged setup. Compact screens use a single column and push detail routes. Full-page navigation to settings, processing and the reader uses the shared transition in [`route_motion.dart`](../lib/ui/route_motion.dart). The library keeps import and record within reach while scrolling, and hides the floating controls during text entry. The setup header yields space to the credential editor when the software keyboard opens.

`AppTheme` selects control sizes by platform. Resizing a window changes the layout while preserving the platform's input targets. All dimensions below are in logical pixels. Keep text scaling enabled and allow controls to grow for larger type or longer labels.

| Platform | Toolbar target | Icon | Gap between groups | Minimum primary action height |
| --- | ---: | ---: | ---: | ---: |
| Android phone and tablet | 48 × 48 | 24 | 8 | 54 |
| Linux and Windows | 32 × 32 | 18 | 6 | 36 |

Compact Android keyboard actions use 48. Desktop note and window actions share the same toolbar geometry. `WindowHost.configure` reports the maximize button's position and size to the native host so the Windows snap target tracks the visible control. The reader uses the same base text sizes on all platforms, 16 for summaries and 17 for transcript paragraphs.

### Loading and refresh

The share sheet uses the same bounds for processing, preview and result. The processing view crossfades into the reader. Both the sheet and the full-screen reader reserve the audio player during automatic summarization only when the app will keep the audio. The player stays disabled until the result supplies a path and the file check succeeds. The progress card fades out and its slot resizes to the tabs. Touching the transcript during the outgoing fade keeps it open and preserves the space above the touched paragraph until the reader opens the overview. The overview fades in as one unit. Only AI-generated titles include the AI label in the header layout.

The compact reader keeps a single transparent pinned header. Flutter clips the scrolling content at the header's lower edge using the actual overlap, including when the tabs stack at larger text sizes. A tab change reads the header offset on demand. Scrolling does not swap backgrounds or rebuild the controls.

The reader's “Processed with” section draws its rounded surface around the visible height of the expanding body. The chevron and model rows share the expansion animation. The rows fade in as space opens, and their tooltips stay inactive until the labels are legible.

Keep controls and headings in their final positions from the first frame. Use `ReservedSpace` for small, passive layout samples when a control or label depends on the system text size. Keep samples out of focus traversal and accessibility announcements. Let long notices grow and keep the page scrollable. Use size transitions for explicit interactions such as opening a form.

The library mounts its first page with the rows in place. Optional tips form a stack above the capture dock, outside the scrolling history. The front card slides over the card beneath it. The pager reverses its layout and indices together to keep the visual order and swipe direction aligned. A local focus scope keeps repeated arrow keys working while allowing Tab to leave the stack. The first eligible tip sets the seven-day interval. Paging keeps the selection in memory and reuses the loaded settings. Passive samples match the page width and insets to keep all tips the same height, with vertical scrolling for large text. Opening a note carries the known title into the reader while the body loads. The processing view publishes the stage list once credentials and optional cleanup have been resolved. Keyboard setup reads microphone and system keyboard status in parallel and presents the steps together. Keyboard and pill settings size the default model row to the active delivery notice and animate changes in its height. The model picker keeps its height during refresh.

## Provider Boundaries

Settings provide direct access to provider credentials, model selection and dictation setup. General groups appearance, language, privacy and feature tips on every platform. It opens as a page on narrow screens and is the default pane beside the sidebar on wide screens. Model selection shows separate speech-to-text and summary sections with their purpose, current API model and provider. The summary switch belongs to its section heading.

The Text cleanup tab owns the shared AI editing model and speed. It shows the picker when at least one group uses AI editing and a provider is connected. Changing the editing model requires confirmation before saving.

The task-specific picker shows the connected provider or a segmented switch when both are available. A checkmark identifies the selected model in the live catalog. Keyboard navigation moves focus. Activating a model by touch, Enter or Space closes the picker. Each confirmed choice saves the provider and model identifier together. Browsing providers or dismissing the picker preserves the saved choice. The header refresh action, F5 and a screen-reader action reload the catalog. If the catalog fails, each affected task shows a brief status. The picker groups recovery guidance and a retry button, while an empty catalog has a distinct refresh action. Loading, errors, missing credentials, and unavailable saved models cannot be selected. The provider connections page manages the credentials shared across processing stages and keyboard dictation. The overview reads the installed version and build number through `AppVersionService` and caches the result for the application lifetime.

Opening the settings overview clears focus from an active text editor. Desktop pickers and readers open in centered dialogs with a close button and keyboard dismissal. Recording and history use explicit controls on desktop. On Android the model picker, privacy reader and share preview use `app_bottom_sheet.dart` for route options, width, surface, drag handle, barrier and a maximum height of 92% of the viewport. A downward drag beginning at the top moves the sheet. A drag starting farther down the list only scrolls, even if it reaches the top. Short pulls snap back. Closing the share preview discards the unsaved transcript without a prompt. Dismissal stays blocked while saving. The model list builds rows lazily within a stable viewport. A fresh catalog from a successful key check supplies both setup cards synchronously. A refresh keeps existing choices visible and disables activation until validation finishes. Share progress, errors and results use the same available sheet height. A failed save keeps the result visible for another local save attempt.

`PreferenceLayout` sets the shared insets, line spacing and interaction states for setup, settings and related dialogs. Group related controls on the page under a `PreferenceHeading`. `SettingsRows` inserts one quiet `SettingsDivider` between visible rows using the theme's `outlineVariant` (`AppPalette.line`). Leave space between sections. Keep the keyboard and pill illustrations as distinct guides.

First-run setup reuses the provider cards, model sections, dictation previews, appearance and language controls from settings. Keep the top of each step fixed as its content changes. The text formatting card shares its example layout with text cleanup. `MotionSwap.resizing` measures only the incoming result so the card can shrink while the old text fades. The spoken example stays in place. Reduced motion shows the new result immediately.

Use a single target for a row that performs one action. `PreferenceIcon` aligns the action glyph with the trailing edge of the switch track. A separate action, such as deleting a dictionary term, keeps its own focus and hit area. `PreferenceField` places labels beside their controls when the available width and text scale permit. It stacks them on narrow screens. Setup and settings use `PreferenceDestination` to highlight the active pane.

`DecisionActions` divides the dialog content width equally when the labels fit. Longer labels can use extra room. If the combined labels and spacing exceed the available width, the buttons stack at full width.

Phones open a new settings page on the navigation stack. When a tablet or desktop switches to a single pane with an editor open, keep that editor mounted. Resizing must preserve the draft and the masked state of key fields without persisting an unsubmitted value.

`AppSwitch` uses Flutter toggle semantics and keyboard activation. A drag moves the thumb directly. Taps and releases follow `AppMotion.travel` without overshooting, and cancellation restores the saved selection. Use `AppSwitchTile` for one focusable row with a shared label and switch.

[AnimatedSegmentedControl](../lib/ui/widgets/segmented_control.dart) uses the same minimum height as back buttons and search fields (`AppTheme.controlExtent`). At the default text size, both regular and compact horizontal tracks are 48 logical pixels tall on Android phones and tablets and 32 on Linux and Windows. The selection, hover and keyboard focus indicators sit inside the track. Larger text can expand the track or move choices into full-width rows.

Pointer feedback stays local to the enabled control. Hovering another tab tints that option while keeping the accent on the selected tab. `AppSwitch` highlights the track and slightly enlarges the thumb. Both controls show feedback immediately when reduced motion is enabled.

Shared pressable controls expose localized semantic names, selected state where applicable, visible keyboard focus, and Enter/Space activation. A short scale animation acknowledges touch and keyboard activation while the control keeps its hit target. The search and credential fields share an accent-tinted outline and focused icon. High-contrast mode uses an opaque field outline. Library and dictionary counts are vertically centered against the full heading line. The dictionary count can wrap below the label when space is limited. The audio retention switch and its label form one accessible control. Shared navigation, presses, notices and sheets honor the system reduced-motion setting.

Short notices appear below the status bar and expire after five seconds, including notices with actions. Users can swipe up, left or right to dismiss them or use the close button on desktop. The scaffold messenger keeps action results and timeouts across navigation. Transcript and dictionary deletions use a curved undo arrow with a localized tooltip. The transcript deletion notice stays with the library so it cannot block the next reader’s toolbar. Confirmation dialogs use a shared scrollable layout and stack actions when space is limited.

After model selection, first-run setup offers `KeyboardSection` on Android or `DesktopSetupSection` on desktop. These controls reuse the respective settings and request access only on an explicit action. Users can continue to preferences without configuring dictation.

Setup and settings share a privacy entry that keeps the cloud disclosure visible. It opens the bundled German or English policy without a network request. The sheet presents the complete policy as one scrollable document with semantic headings and selectable text. Inline references to other sections move to the corresponding heading in the same document. On phones and tablets, drag the handle down or use Android Back to dismiss the sheet from any reading position. Sheets also expose a dismiss action to assistive technology. Desktop opens a dialog with a close button. The GitHub action and external links open the system application for HTTPS or email.

The main app and Android share overlay initialize the interface language from the system's primary locale. German (`de`) selects German and all other locales select English. Saved preferences, including choices imported from older versions, take precedence on subsequent launches. The keyboard and pill use the same locale rule when settings are unavailable. Audio language is independent.

First launch takes users through connecting a provider, choosing models, configuring optional dictation and setting startup, language and appearance preferences. Android shows the keyboard steps. Where the floating pill is available, users can choose the keyboard, the pill or both. The combined path asks for microphone access once and numbers only the applicable steps. The compact DE/EN switch changes the interface language in place at every step. Each option retains its full language name for assistive technology. Provider rows reveal one credential form at a time and require at least one verified provider. Expanding a credential editor creates its controller and reads the stored key for its masked field. Collapsing clears that value and removes the field from focus, semantics and hit testing. An explicit replacement draft can be reopened while its provider row remains mounted. The help button inside the field opens instructions for the chosen provider. Successful verification collapses the first-run editor. Editors use the shared size transition and honor disabled system animations. The next screen offers connected providers and replaces disconnected selections with a connected provider. Progress requires a model from the current catalog for transcription and, when enabled, summaries. Disabled summaries require no catalog. Going back preserves credentials and model choices. Settings use the same task sections.

The provider card checks the stored key only while it matches the field. Edits invalidate the previous test result. Startup and the card distinguish keyring failures from connection errors, including a failed key lookup during parallel startup.

Provider behavior is split into small contracts:

- `TranscriptionProviderClient` uploads audio and returns a transcription.
- `SummaryProviderClient` turns transcript text into a structured summary response.
- `ModelCatalogClient` lists selectable models.
- `RemoteProviderClient` composes the three contracts for the factory.

`OpenAiClient` and `GoogleClient` implement direct REST requests with the existing `http` stack. Provider model catalogs are loaded dynamically and filtered by `ProviderModelCapabilities` because neither catalog exposes complete audio-input and text-output modality metadata. Dedicated transcription models use provider-native transcription payloads, while compatible multimodal models receive audio plus a plain-text transcription instruction. Provider-specific payloads and errors remain behind those clients. API keys are transmitted in headers and are never placed in URLs, database rows, logs, or user-visible error details.

`ProviderModelCatalog` orders each task's choices after collecting all pages. Gemini uses descending numeric major and minor versions from the model ID, base model ID or a dotted version field. OpenAI uses descending creation timestamps. Entries without usable metadata follow the ranked entries. The model ID breaks ties and remains the selection key.

Duration probing, waveform sampling and lossless conversion share [one PCM16 parser](../lib/services/audio/wave_header.dart). For complete mono WAV files it checks the first 4 KiB for the sample offset, allowing padded `JUNK` and `LIST/INFO` chunks. RIFF and sample lengths must match the file. Other layouts keep the decoder path. Live recording tails still require the recorder's exact 44-byte header.

A worker isolate tries lossless FLAC for finalized 16 kHz mono PCM16 WAV files and verified recording tails from 128 KiB. It also handles buffered dictation after Stop from 256 KiB of samples. A tail excludes the confirmed live prefix. The source file or memory pages remain available until the upload format is chosen. The encoder allocates output in pages of up to 64 KiB as needed. Compression normally needs to save at least 12%. The client makes this choice before sending audio and never retries a request in a different format.

- OpenAI audio transcriptions accept a single multipart file up to 25 MB. For WAV sources over this limit, any lossless result that fits is useful. If neither version fits, processing stops before upload. OpenAI audio chat keeps its original WAV or MP3 and streams Base64 into a JSON body of known length.
- Gemini tries FLAC for WAV inputs up to 8 MiB and sends up to 4 MiB inline. Larger uploads stream the original through the Files API. Gemini transcription Interactions omit continuation IDs, and transcription and summary requests send `store: false`. Uploaded files are separate resources. A bounded best-effort deletion attempt for a known file runs independently of reporting the processing result.

An empty or whitespace-only transcription raises `EmptyTranscriptException`. A silent tail preserves the confirmed prefix. Without an earlier transcript, processing ends before summarization or saving. A missing or malformed OpenAI text field remains a provider error.

Each REST request owns an abort trigger, deadline, and bounded response subscription. A processing run shares its cancellation signal across upload, transcription, optional summary and file polling. Supported transports abort I/O, including stalled uploads and late headers. The SDK stream closes on cancellation, and subscription cleanup waits at most one second. Processing stages, catalog loading and credential checks close the clients they own in `finally`. Injected clients remain caller-owned and must support abortable requests to terminate their own I/O.

Keyboard dictation uses the separate `LiveTranscriptionClient` contract. `DictationCatalog` keeps capability hints alongside the filtered file list. `DictationPlan` combines these with documented routes. `DictationEvidence` supplies the same ordered candidates to the UI and session controller. A process-wide lease prevents concurrent checks for the same provider across Flutter engines. The controller checks the editor before capture, revalidates the model and credentials before sending audio and freezes the transport for reconnects. Recordings, imports and shares bypass this negotiation. OpenAI uses 24 kHz PCM and Gemini uses 16 kHz PCM. Language hints are normalized per protocol, including `de-DE` and `en-US` for Gemini. With a known capture format, microphone startup runs alongside fresh settings and credential reads. Unknown routes without a format hint still require successful negotiation before capture. Native `AudioRecord` emits mono PCM16 through an event channel. Android requests the first 10 ms of audio followed by 40 ms reads. The native handoff queue holds at most 30 chunks of 1,920 bytes and stops capture on overflow. Capture and editor transitions discard queued audio from the previous session.

The live connector uses a direct TCP/TLS connection with certificate and hostname validation. A single application deadline covers DNS, TLS, WebSocket upgrade and provider setup. Cancellation closes available HTTP and socket handles and rejects late results. The connection gate holds an unfinished native TLS handshake until it settles, so another attempt cannot stack behind it. Sanitized failures distinguish authentication, quota, model access, configuration, timeout and transient disconnects.

Connected live uploads use a FIFO capped at 256 KiB of UTF-8 messages, including the in-flight write. `WebSocket.addStream` propagates transport backpressure instead of accumulating unchecked `add` calls. Each write has a five-second deadline; overflow or a stalled/failed write ends the session with a sanitized connection failure and drops queued audio. Setup, audio, and finalization use the same ordered sender. Transport completion is not provider acknowledgement.

When stopping an established live stream, the controller stops accepting audio and requests provider finalization while the recorder releases the microphone. The native stop must succeed before the final write. Buffered uploads and reconnects wait for that confirmation before sending audio. The controller invalidates callbacks and starts closing the completed stream immediately. Up to two connections per isolate can still be closing when a new take starts.

OpenAI live transcription opens a dedicated Realtime session with `intent=transcription`. It disables server-side turn detection and commits audio at speech pauses, a bounded turn limit and stop, following the [Realtime transcription protocol](https://developers.openai.com/api/docs/guides/realtime-transcription). Digital silence can end a spoken turn after 250 ms of silence once the turn reaches one second. At stop, a strictly zero-valued suffix needs no additional commit if the text is confirmed or the entire take is silent, with no draft or pending turn. For an all-zero suffix with an outstanding turn, wait for that result before deciding. A late draft or missing confirmation still requires a commit. For non-silent audio, the final buffer can be committed once the previous buffer has an acknowledged item ID. At most two turns can be outstanding, with one awaiting acknowledgement. Each has a four-second deadline. Results are matched to acknowledged IDs and published once in speaking order, even when the last turn finishes first.

Gemini sends the end-of-stream marker through the audio queue. A final received while speech is still queued cannot confirm those unsent frames. A fresh final received during the marker write can finish the session as soon as the queue drains if no draft, audio or processing is pending. When a SMART snapshot repeats the previous text after new speech, the client leaves time for a revision even if the next draft has not arrived yet.

After editor and microphone permission checks, the Android keyboard and pill start local capture in parallel with settings and credential reads, as on desktop. The idle provider and delivery mode determine the initial sample rate. While the idle label is still loading, a known streaming model in the launch settings can supply this rate. An unknown model still requires configuration and any applicable probes first. Missing credentials or an editor change on Android discard the local prefix without sending it. The app converts samples to the negotiated rate when necessary. Up to 15 seconds of PCM stays in memory until the final destination checks pass. The sender drains this prefix in order. Stopping during setup still finalizes a short take. Cancellation discards the buffer.

Android requests 5 ms of audio for the first read of each segment, then 40 ms per read for both dictation and WAV recording. These intervals describe requested buffer sizes. Device startup and actual delivery times vary.

Live transcription starts enabled for compatible models in new setups. The recording controller follows complete samples in the existing WAV and converts 16 kHz audio to 24 kHz for OpenAI. The local recording keeps its original byte limit. One reader follows the writer from connection until stop, cancellation or failure. It checks for new data every 100 ms, leaves incomplete samples for the next read and validates the final header before sending the rest. Releasing to transcribe starts finalization as soon as the WAV writer closes, even during navigation. A complete confirmed result skips file transcription. After confirmation, the listener detaches and bounded socket shutdown runs independently of the result. Cancellation and failure still wait for cleanup.

At the eight-minute session or audio limit, the controller finishes the stream at the last source byte sent, even during a pause. After stop, `RecordingTail` checks the final WAV header, size and sample boundary. It streams a new header and only the remaining samples from the original recording. `ProcessingInput` takes the original settings and speech preferences from the live recording. The pipeline combines both results before cleanup, formatting and summary. It never trusts a draft or automatically replays uncertain audio. An unconfirmed live result or backlog over 15 seconds requires explicit file retry.

After a confirmed Gemini transcript, the client normally allows 250 ms for revisions when only digital silence follows a completed turn, or 550 ms for a quiet tail or missing turn boundary. After a completed turn with at least 250 ms of digital silence or 400 ms of steady noise following the final, that audio counts toward the interval. At least 150 ms remain for digital silence or 250 ms for steady background noise. A conclusive response can end the wait sooner, even if it arrives while the transport is writing the end marker. The client waits for queued writes to finish and checks for a newer draft, outstanding speech or ongoing processing before accepting the response. The timer only runs while the server is idle and can restart after processing ends. A late turn boundary can shorten a provisional wait. Repeated idle signals cannot extend it. The measured time from possible speech to a completed response, or setup time when unavailable, can extend these intervals to 1.2 seconds within the four-second overall deadline. The silence check is a heuristic and never filters sent audio. A local detector learns steady low-level noise over at least one third of a second. Possible speech or an interim transcript restores the full wait for confirmation. A processing status alone cannot confirm a draft. A fully silent Gemini take allows 150 ms for an incoming draft or processing signal.

Empty dictation ends without inserting text. A confirmed empty recording or file result skips note creation and summarization and offers an explicit retry. Malformed responses, failed uploads and incomplete live recordings retain their separate failure paths. Debug and profile builds expose local DevTools spans for dictation stop, transcription, cleanup and insertion without audio, text or identifiers. Overlapping spans are not additive.

## Processing Flow

```text
record, import, or share
  -> app-owned temporary audio or validated external reference
  -> selected transcription provider and model with supported spelling hints
  -> optional AI editing, then requested text formatting
  -> optional selected summary provider and model
  -> Drift note transaction and optional staged audio promotion
  -> app-owned working-copy cleanup
```

`ProcessingPipeline` receives an immutable settings snapshot and the credentials for the active stages. While the controller loads the current settings, speech preferences and approved credentials, the pipeline validates the audio and then probes its duration when unknown. It waits for the selected route and file checks before uploading. Gemini native transcription also requires a valid duration before upload. Other routes may transcribe while the probe finishes. The controller reads a provider's key once per run. A separate editor key can load alongside the other keys as soon as the speech settings authorize it.

Native Gemini transcription requires a known positive duration of at most one hour before upload. For an exact mono PCM16 WAV layout, the app verifies the header against the file length and computes duration from the sample count, rounding up to microseconds. Other layouts use the native reader. For models without a duration prerequisite, local probing overlaps transcription, cleanup and summarization. The working copy stays active until both tasks finish. Gemini Files checks a processing upload after 125 ms by default, then waits 500 ms, one second and finally two seconds between checks within the same 30-second deadline.

Cleanup precedes summarization, and a failed edit preserves the original transcription. Before requesting an automatic summary, the pipeline publishes an in-memory transcript preview with the final note ID. The controller keeps that preview separate from the result eligible for saving. New notes record provider and model origins, and legacy origin fields remain readable. The controller uses the request's settings snapshot to select upload targets and decide whether to retain audio when saving the note. When saving automatically with audio retention enabled, the controller stages a private copy of temporary audio during summarization. It waits for both operations before committing. A staging failure keeps the completed overview available for a local retry. Shared previews wait for an explicit save before staging.

Leaving a running processing view cancels the run's local provider request or poll and prevents subsequent processing stages. Abortable transports stop local I/O and response consumption. A provider can still process a request it already accepted. The controller cleans up its owned staging and temporary files on cancellation and preserves the original external source.

Processing routes carry distinct ownership tokens. A pop requests cancellation immediately, and a result from an exiting route cannot replace the current page. The controller allows one pending replacement while the cancelled operation drains; dismissing that replacement discards its owned input. An already accepted note save completes before the replacement starts and keeps its persisted audio.

Tapping **Record** opens the recording view and starts checking microphone permission and the saved recording budget in parallel, before the first frame. Closing the route before it mounts cancels its pending launch. Local recording controls become available while speech preferences load. If the take ends before live eligibility is known, only the file path handles transcription. Holding **Record** starts a preview that keeps the pointer in the library route. Sliding to Pause opens the paused recording view. A normal release after capture starts, including after holding **Resume**, stops capture and starts processing. Both gestures use the same local recording and processing route as tapping **Transcribe**. The phone transitions from the record button to the recording sheet. Wide tablets keep the library visible while the recording view replaces the reader pane.

Discarding a captured recording from the recording view requires confirmation. Cancelling the initial hold discards it. When native recording stops at the limit or after an interruption, the recorder hides the live indicator and resume action. The captured audio remains available to transcribe or discard. Model selection shows the configured recipients. Selecting, opening or sharing a new audio file starts processing once the processing view is visible and the app is in the foreground. Only a recovered picker result requires a separate confirmation showing the applicable recipients. A retry uses those settings again or asks for confirmation of current recipients after reopening Settings. The processing view identifies the provider and model for each stage. A new run reads the current settings. Local save retries reuse the completed result. Import and navigation failures show a localized error, and cancellation discards the app-owned working copy.

For notes without an overview, **Summarize transcript** explicitly sends the existing text to the displayed summary model. `NoteSummaryController` reads speed preferences alongside the current selection, checks the displayed model before reading its credential and cancels pending requests when the reader closes. One request returns the summary, key points and tasks. Only automatic summaries for new notes request a title. A transaction attaches the overview and its provenance to the matching saved transcript without replacing the title, recording or transcript. A local save retry reuses the result while the reader stays open. Shared previews keep the result in memory until **Save**. Neither path changes the automatic summary setting.

After successful transcription, a summary failure produces a transcript-only note with empty summary fields and a nullable `summaryError` diagnostic. Transcription failures still abort processing. Empty summary responses and Gemini token-limit truncation count as summary failures. Detail views and the share preview display a localized warning and the stored diagnostic above the full transcript. The regular flow saves the note; the share preview retains its existing explicit save/discard boundary. Audio retention and cleanup follow the same transaction rules as fully summarized notes.

## Dictation Flow

Both pills keep showing provider revisions while stopping. When OpenAI identifies a pending turn, the pill can show the next draft beside it before the first correction arrives. This extra text is for display only. Each turn still enters the transcript in speaking order. The Android keyboard stops sending nonempty composing updates when stop begins.

### Desktop

While a shortcut field has focus in the foreground app, the native host routes a registered key press to that field and consumes its release. This applies during setup and later changes. On Wayland, an unassigned action offers a link to the desktop's shortcut settings when supported. If GNOME reports both a binding error and an assignment change for the same candidate session, the host rechecks that session's shortcuts. Only a matching assignment can complete setup. Cancellation stays final.

The global shortcut and pill both create a native editor session before microphone capture. `DesktopDictation` distinguishes a toggle from a hold using the native release duration. It gives each take its own `DictationController` and `DesktopDictationPlatform`. The app uses the same live or buffered provider and cleanup policy as Android.

Desktop controls do not generally offer a reversible composition range. Keep drafts inside the pill, send a bounded preview and allow exactly one final insert. The idle pill follows eligible field focus. The recording remains active when its initial field loses focus. Ignore late replies from cancelled takes. A shortcut press with no focused editor creates a recording without a native target. A manual stop prepares the current field using `unbound` as the origin. Both hosts check for an active take before looking up the field. An automatic stop without an initial target leaves the text in `PendingDictation` for explicit confirmation. Use one editor operation to insert at the caret or replace a single selection. Never delete first or reconstruct text around the range. Opted-in Flutter fields apply the replacement to the unchanged editing value and place the cursor after the result. See [desktop safeguards](security.md#desktop-dictation-and-sharing) and [host requirements](desktop.md#system-support).

Linux follows AT-SPI focus, caret and selection events. If the listener missed the current field, it can query focus when starting dictation, showing the pill, enabling automatic display or activating a window. It prefers the active window's [Collection interface](https://gnome.pages.gitlab.gnome.org/at-spi2-core/libatspi/method.Collection.get_matches.html). For GTK and Qt windows without that interface it checks a bounded set of native widgets, skipping web documents. Qt 6 can report focus on both a multi-line editor and its viewport. Only an immediate, non-interactive filler child with no text interface or children can be treated as part of that editor.

GNOME can announce its shell stage or an X11 decoration after the client receives focus. The host excludes the stage from the active-window cache. It treats a second frame as a decoration only after [checking its relationship to the focused X11 client](../linux/runner/editor_decoration.cc). If X focus settles after activation, the next field lookup checks the pair again, rediscovers the active window and verifies that the field belongs to its client. On KDE Wayland, when field coordinates are window-relative, the pill can follow the active output reported by KWin. This changes placement only.

If a supported browser frame exposes no focused control, the host requests its accessibility relationships to [discover controls on demand](../linux/runner/editor_focus.cc). The automatic pill follows the resulting events. An explicit command can wait once for up to 450 ms without blocking GTK. A field signal brings the query forward. A focus loss or window change during this initial lookup cancels the pending start. A quick tap retains its original duration.

A browser can report a page field and the address bar as focused at the same time. Even a fresh caret event can come from the page behind the toolbar. For a known web field the host checks the branches outside its document, avoiding a search through every paragraph. Chromium and Firefox can expose a rich editor as a section. It must be editable, have selectable text and belong to the active web document. Two competing browser controls are accepted only when they identify a native address bar over its own web page. An inactive dialog inside a web document is traversable only when the document leads to the active frame. Focus, sensitivity and selection checks still apply to the editor. Before insertion, the same check must confirm the original control.

Windows checks the focused window handle and asks [UI Automation for the focused element](https://learn.microsoft.com/en-us/windows/win32/api/uiautomationclient/nf-uiautomationclient-iuiautomation-getfocusedelement) for non-native editors. A browser can initially expose only its host or document. During discovery the automation worker can check again up to three times within a 350 ms retry budget. A focus announcement from the same browser or its child can accompany provider startup. Activation still verifies the field and caret. Destination binding and insertion never use these retries.

Windows Forms subclasses of Edit and RichEdit use `EM_GETSEL` to verify both offsets and `EM_REPLACESEL` to insert or replace once. The size check accounts for the text being replaced. Other editors must expose one supported text range. UI Automation checks both endpoints. A web editor exposed as a group must provide a focused, enabled element and an explicit writable attribute. A read-only value pattern vetoes insertion.

Some [Scintilla controls](https://www.scintilla.org/ScintillaDoc.html) expose only a pane to Windows. For that exact window class, Transcriber verifies the focused handle and uses numeric editor queries to check one caret or linear selection in a writable UTF-8 document. Those queries share a 350 ms budget per check. The host compares the document token, anchor and caret again before pasting. It never restores focus to a Scintilla window because the same window can host different tabs.

At an explicit stop, `DesktopInsertion` binds a destination before the provider finishes. Returning focus to the original native control requires the same active window, visible field, caret and selection. Otherwise the host can use the current verified field. Time limits never request another field. The host checks the binding again at delivery. A final result can enter `PendingDictation` only if dispatch never started. An unconfirmed draft goes directly there without an insertion attempt. The pill identifies it as a draft. A shortcut or check mark captures a fresh destination for one attempt. Merely changing fields cannot send text. Discard, a five-minute timeout, quit or an uncertain result ends recovery.

For a single caret, GTK and Qt receive one AT-SPI insertion when available. Qt counts UTF-16 code units where GTK expects UTF-8 bytes. For a selection, the host requests only its offsets and validates both endpoints and the character count. AT-SPI insertion cannot replace a range. A single paste lets the app replace the selection without a separate deletion. In a web editor with nested content the offsets may identify paragraphs. Transcriber leaves exact placement to the browser and requires an explicit stop or confirmation. A subsequent caret or selection event in the editor or one of its paragraphs invalidates that destination, even when the editor reports unchanged offsets. All such pastes require clipboard access and either a verified X11 window or a separate Wayland portal session.

Desktop shortcut activation skips idle model discovery. The controller validates the editor before capture and rechecks the current provider before transmitting audio. Windows prepares the recorder and checks access without prompting while validating the editor or creating a WAV file. Only a successful start request opens the device.

For in-app desktop recording, Transcriber first reserves a new WAV file exclusively. It then starts the microphone while writing the header. A bounded queue keeps early samples in order behind the header. If either operation fails, capture stops and the incomplete file is discarded.

Linux preloads GStreamer plugins at app startup without opening a device. Capture requests 2 ms fragments. It returns the first available samples immediately, even when the initial poll was empty. Subsequent reads target 10 ms packets and spend at most 9 ms waiting for extra fragments. Actual startup and delivery depend on the device and audio server. Stop and pause interrupt a pending pull and wait for it to finish before a new segment can start.

The pill crossfades connection dots into the waveform, timer and pause control. GTK and Win32 reserve space for five lines and restrict input to the visible outline. The 44-unit control bar keeps a 44-unit hit target around each 32-unit disc. The shared `PillPreview` opens upward over 200 ms. The first line stays anchored to the controls until its top inset opens. Additional rows expand independently so an early wrap cannot restart the first transition.

Pango and GDI+ wrap the bounded draft when its text or font size changes. All lines scroll upward together through a stationary fade below the top margin. Shorter revisions keep the current row capacity. On Android, Linux and Windows, an empty revision during a live take holds the previous line for 400 ms and then fades it over 200 ms. Replacement text reverses the fade. This affects only the display, never the text inserted into the editor. Status messages stay centered on one line. Reduced motion skips the transitions.

A Wayland permission request at activation ends that attempt before capture. Settings export the mapped main window as parent. The pill offers permission inline and requests a system dialog without a parent. A saved grant is dormant until a verified field needs a paste. The portal can rotate the restore token on each use. The user returns to the field to start a new take or explicitly confirm pending text. The host checks clipboard ownership and sends Ctrl+V in order over one libei sender connection.

The desktop hosts inspect clipboard formats before requesting content. A protected plain text copy yields an empty restoration plan. The host can paste immediately without reading or restoring the protected text. An unsupported combination blocks automatic replacement. For ordinary browser copies, the [Windows host](../windows/runner/clipboard.cpp) keeps the supported source metadata separate and restores it before publishing the saved content.

The [Linux host](../linux/runner/desktop_insertion.cc) can defer its reply while a previous clipboard transfer finishes. The destination stays bound and Dart keeps the draft until delivery. [X11](../linux/runner/clipboard.cc) prefers `UTF8_STRING` to preserve line endings and distinguishes editor requests from clipboard managers. A new paste can reuse the original snapshot after the first editor reads its text. On GNOME Wayland, XWayland can supply format names missing from an approved portal. On KDE the host checks the native offer, reads supported formats through the granted portal and uses a separate Wayland source for restoration. Replacing an unsupported offer needs explicit consent for that offer and field. See [clipboard safeguards](security.md#desktop-dictation-and-sharing).

### Android

For a supported editor, the controller resolves cached evidence and validates live setup before transmission. It streams session-scoped `AudioRecord` PCM chunks over WebSocket or buffers them for a WAV upload at stop. Pause releases the microphone and retains the session. Discard clears any confirmed keyboard composition and pending audio and text. Changing editors, hiding the keyboard or failing a take closes its session resources.

Android can reuse the Flutter view across editors. `EditorGestures` cancels outstanding presses when the field changes, becomes unavailable or the surface goes inactive. Opening the keyboard picker also ends the gesture. This keeps a held backspace or a delayed microphone tap from reaching the next field, even when both transitions happen within one frame. A refresh of the same supported, visible session preserves the press.

`EditorFieldPolicy` accepts text, search, numeric, phone and date/time editors, including those that opt out of personalized learning. Password variations and recognizable PIN or authentication code identifiers block dictation. `EditorSessionGate` assigns a new identifier on every editor transition and rejects late platform calls and provider events from stale sessions. An Android restart in the same visible editor can retain capture before the first composition if the field metadata and both selection offsets still match. A replacement connection requires a single caret, a stable package and a positive field ID. Once a draft exists, a restart invalidates the session because Android does not identify the composing span.

When a take starts with a selection, the keyboard and Android pill track its endpoints on the same connection. No draft reaches the field. A changed endpoint or another composing span invalidates the replacement for that take. A successful stop sends a single final commit. A failed stream cannot substitute a recovery draft for the selected text.

With a single caret, the keyboard keeps one composing range until stop. A single tap can move the cursor anywhere in the same field while Android still reports that range on the original connection. The keyboard tracks its start and the lengths of outstanding revisions independently of the cursor. Only confirmation of the latest revision permits clearing the draft on discard or a field change. A selection, a missing or displaced range, or a different connection blocks further writes to that draft. Rejected writes report an editor error and are never retried. A free cursor reported during cleanup remains available for the next take without a keyboard switch. Editors that omit or delay confirmation may leave draft text in place.

The service never reads surrounding text. Editor writes and visibility transitions are serialized, preventing late partials and cleanup from overwriting newer state. A failed take shows the error immediately. The retry button becomes available once the recorder and editor are free. The controller detaches the old provider callbacks before closing the connection in the same bounded queue used after a successful take. Explicit cancellation still waits for the connection to close.

The session-gated backward action deletes an active selection or one code point, with a delete-key fallback for incompatible editors. Holding it repeats and accelerates until release.

The Android pill and desktop pill share a bounded preview of the current draft. On Android a fixed overlay surface lets the pill grow above the controls to show up to five lines. Reserve room for one scaled line in landscape. The setup and settings illustrations use the same draft layout with a localized example. The overlay checks editor metadata and keyboard visibility locally. The accessibility input connection receives a single commit at stop. Cancellation or an editor change before insertion discards the draft.

For [optional formatting](configuration.md#dictionary-and-cleanup), the controller keeps provider drafts and offsets in the original text. Both pills and the Android keyboard format the whole text once at commit. Formatting does not read the destination or start a separate request.

A new session reads shared speech preferences alongside current settings and credentials. When AI editing is enabled, live models that return separate turns batch confirmed speech while an edit is pending. At stop, two short final batches can run together. Long batches use at most two concurrent chunk requests. Results are joined in source order. A failed chunk cancels its siblings and preserves the original batch. The limits remain 64 requests per cleanup instance, six seconds per live batch and 90 seconds per recording batch. Interim text never starts a cleanup request.

On disconnect, the live editor returns queued source text to the controller before reconnecting. The Android pill keeps that text in its draft. Buffered dictation applies any requested AI editing once after transcription. Both Android surfaces use the same controller and discard results when the editor changes or the session is cancelled. Desktop and both Android surfaces resolve the selected transcription and approved cleanup credentials concurrently when they use different providers. A shared provider needs one credential read per session.

On routes with SMART recognition, Auto and AI editing receive a full revision on every finalized turn for dictation and app recordings. Interim speech extends the visible draft temporarily. Each final replaces the active connection's draft, including spoken deletions. A reconnect keeps earlier text as a local prefix. No existing field content is read or sent. Only Off requests verbatim segments. Once dictation finishes collecting revisions, it detaches the live stream before editing and formatting. Late messages cannot change which text was confirmed. AI editing uses the last confirmed SMART document and excludes any pending draft. Dictation skips that edit when recovering an interrupted draft. Recordings use their own cleanup choice and apply AI editing only after combining any remaining audio with the live transcript.

A bounded in-memory queue holds at most 1.2 seconds of source PCM and at most 120 chunks during reconnect. Waveform updates combine peaks over 32 ms without delaying audio delivery. On overflow, the controller pauses capture and reports an audio gap. The user can resume after reconnection. Stopping during reconnect drains unsent frames once on the same route. A terminal connection failure can preserve the last keyboard draft only in the same editor. Discarding clears the queue. The target editor renders recognized text. The keyboard reuses recording controls and the 42-bar perceptual dBFS waveform with reduced-motion support. The top bar places the provider between the keyboard switch and backspace. The live timer sits above the recording controls. Connecting shows progress and cancellation. Live capture starts after the provider acknowledges setup. Buffered dictation opens its upload client at finalization. Both text and binary WebSocket messages are supported.

Keyboard and pill dictation share an eight-minute active time limit and a PCM byte budget across reconnects. A manual pause suspends the timer without resetting either budget. If the live transport disconnects during a manual pause, the controller preserves the latest draft and reconnects on resume before restarting capture. The new connection can confirm only the audio it receives. If the retained prefix includes a draft, the combined result remains unconfirmed for the rest of the take. The controller stops after one minute on automatic pause with a full reconnect queue or one minute of active capture without PCM. At a limit, the controller stops capture and attempts normal finalization for the active editor. Android can keep a recovered draft at a caret. It cannot replace a selection with that draft. Desktop holds the recovered draft for explicit confirmation. Blank results never replace a selection.

The WebSocket connector resolves omitted ports before the HTTP upgrade so the custom dialer and same-origin check use the same port. Live WebSocket compression is disabled. The transport reads at most 5 MiB plus 64 KiB of protocol overhead between completed messages and feeds the parser in slices of at most 16 KiB. Message payloads have a separate 5 MiB limit before JSON decoding and schema validation. The controller caps the complete session transcript at 250,000 characters and coalesces waiting composition writes while preserving serialized final commits.

## App updates

All platforms share stable release discovery. Desktop builds select the installed package locally and use [desktop updates](desktop.md#updates-and-removal). Desktop downloads use a bounded cache and require an explicit install action. The following service and APK checks apply to Android.

The onboarded main entry point schedules one update check after the first frame of a launcher start. The switch is available before the first check on the preferences step. Opening Updates after setup can run the first check without restarting. The check runs silently by default. A foreground notice is shown only for a newer installable release or a verified download. With automatic checks enabled, the screen reuses a successful check for five minutes in the main engine. An active transfer or verified download takes precedence. Manual refresh bypasses the time limit.

`UpdateController` shares a release list between the launch notice and the Updates screen. `GitHubReleases` fetches metadata and release notes together using a separate unauthenticated client. During a refresh, the previous result remains visible with transfer actions disabled. If the check fails, the controller retains the last history for reading across screen visits and offers a retry in the header. Only live state can authorize a download, export or desktop installation. The release sheet renders plain text and opens only a link built from the repository and version.

After a download request, the main activity starts the private `UpdateDownloadService` with the Android data sync foreground service type. Its worker streams one APK independently of the Flutter engine. The Updates screen reads progress while visible. On return it can recover the transfer, public release details and a completed APK from `UpdateCache` even if an online check fails or is disabled. A stopped service requires an explicit resume. `UpdateChannel` rechecks the APK before `UpdateExport` saves it to Downloads on Android 10 or later or to a user-selected document on older devices. See [update verification](security.md#update-verification).

On Android, verification keeps the compact download layout and saving keeps the current instructions. The verification indicator appears only after 350 ms. Verification and its result are never delayed. Once the file is in Downloads, the overflow menu holds the repeat export action. After export, a directory view intent targets the primary Download folder without granting folder access. Android resolves the handler. If no handler accepts the request or access is denied, the app requests the system downloads view.

## Persistence

Drift tables store singleton settings, notes, ordered key points, ordered to-dos, ordered transcript text segments, and migration markers. Transcript segments store text and order. Settings updates apply the user's change to the current row in a write transaction. The main app refreshes persisted settings on resume, and the controllers read current settings at processing boundaries. API keys remain exclusively in `FlutterSecureStorage`.

Ordinary note operations insert, restore, delete, or toggle one persisted item. A detail query reads metadata, key points, tasks and transcript segments in one SQLite statement. A history page includes its revision in the same statement, even for an empty result. A later count only applies to that revision. Multi-statement reads compare connection-local changes and external database revisions before and after the read. A concurrent change triggers a single retry in a Drift transaction. Targeted mutations remain transactional, and each controller serializes state publication after successful commits. Whole-snapshot replacement is reserved for explicit import or test setup. Failed saves retain the finished note and audio for idempotent persistence retry without another provider call. Share commit and discard coordinate ownership so dismissing a saving preview preserves committed audio. An undoable deletion captures the current note and its children in the delete transaction. Undo restores that snapshot, and a failed restore offers a retry before retained audio is finalized.

Schema version 3 adds the nullable `notes.summary_error` column. Existing notes and legacy JSON default to no summary failure. The diagnostic survives note reloads and JSON round trips.

SharedPreferences supplies one legacy JSON string. A worker validates individual records and retains source offsets and IDs. The importer stages up to 32 notes or 512 Ki UTF-16 code units per transaction, allowing one larger note alone. Each commit advances a checkpoint in the same private database. After interruption the worker validates the source again. A matching SHA-256 digest lets the importer skip completed batches. A changed snapshot invalidates the staging tables. Publication rechecks the markers and live rows in one transaction. It keeps existing settings and their legacy source when settings already exist. For each matching note ID it preserves the live note and its children and archives the original incoming record under `conflict:<id>`. Only missing note families are inserted. A failed publication rolls back the archive, live changes and completion markers together. The staged data remains available for retry.

Schema version 12 adds nullable `other_asr_model` and `other_summary_model` columns for the inactive provider. Switching providers swaps the active and inactive selections for that task. Legacy imports retain supported selections for both providers. Values already discarded by an earlier import cannot be recovered. Library search uses the first 1,024 Unicode code points before escaping SQL pattern characters.

Schema version 11 adds the private SQLite table `note_import_recovery`. Mixed lists store rejected records together with prior recovery data under `legacy_unimported_notes_v1`. A prior recovery string larger than 512 Ki UTF-16 code units is stored verbatim under `previous`. Unreadable or wholly rejected lists and lists exceeding 512 rejected records or 512 Ki rejected code units stay at their original preference key. Separate markers let startup retry eligible preference removals after commit. Obsolete credential cleanup runs after startup with a separate completion marker.

History loads metadata and a one-line transcript preview in batches of at most 50 entries using a cursor based on creation date and ID. The same query reads up to 160 characters from each of the first four ordered segments per entry. The list retains at most 160 characters after whitespace normalization. The phone list and tablet sidebar append older entries while scrolling and render rows lazily. The controller publishes the first batch before loading an uncached exact total. It reuses the total for the same normalized filter and database revision, ignores stale results, and keeps the loaded entries usable if counting or loading more fails. A changed search or history revision reloads from the newest matching entry. Resume checks the revision before reloading. The share entry point loads no history.

Selected details load by primary key with ordered, note-scoped child queries. Active detail providers dispose their data with their consumers. The mutation controller retains at most eight recently changed notes. Resume checks for peer-engine edits before invalidating detail consumers. The database interceptor exposes a generic typed error and keeps driver messages and SQL arguments out of UI errors.

Phone and tablet details and the share result use a lazy `NoteReader`. With enough pane width at the current text size, the overview and transcript scroll independently side by side. Compact readers keep **Overview** and **Transcript** within reach as the reader scrolls. A newly available summary opens on **Overview** if the transcript is untouched. Once reading has started, the reader keeps the transcript open and marks **Overview** as ready. A compact notice appears when summarization fails. Tasks are interactive only in saved notes. Saved notes also expose processing metadata on demand. Long single-block transcripts can wrap across grapheme-aligned display segments. Copy and share use the original transcript text.

The audio player checks source availability asynchronously and initializes the decoder on the first play or seek action. The waveform stays vertically centered. Its elapsed section uses the active accent and the remaining section stays neutral gray in every playback state. The underlying slider accepts touch, keyboard and accessibility adjustments.

During playback, `PlaybackLevels` reads the local file independently of the audio output volume. Canonical PCM recordings use eight-second windows starting near the playhead, read on a worker isolate. Other files use `audio_decoder` to obtain absolute RMS values from the local decoder. The target resolution is 40 ms, capped at 60,000 values for a compressed file. Levels stay in memory for the current player only. Playback never waits for the meter.

`PlaybackMeter` follows the native position stream between updates for at most 200 ms. Its ticker stops during pause, scrubbing and reduced motion. A missing level leaves the progress fill and seek controls available. Only the ribbon repaints as its height changes. During rapid scrubbing the slider follows the latest target immediately. The desktop player waits for native seek completion before applying that target because GStreamer can ignore overlapping requests.

Note details and shared notes mark generated titles separately. A single **AI summary** heading covers the overview, including **Key points** and **To-dos**. When the prose summary is empty, the heading precedes the lists. Older summaries without established provenance display an unknown-origin label. Sharing uses a single Markdown string sent as plain text through the Android share sheet. It includes a bold title, available overview sections, numbered key points, task checkboxes and transcript paragraphs. Failed summaries, diagnostics, provider details and technical metadata stay out of the export. Copying a transcript or selection sends only the original text to the sensitive clipboard.

Schema version 4 adds the `(created_at DESC, id DESC)` history index and a `title_search` value normalized with Dart lowercase for consistent Unicode search. Upgrade normalizes existing titles in batches of 128 rows without reading transcripts. Literal `%`, `_`, and backslash search characters are escaped as data.

Schema creation, upgrades, and their version marker commit in one SQLite transaction. The version 4 step also recognizes a `title_search` column or history index left by the older non-atomic migration and finishes the backfill safely. Foreign-key enforcement is disabled before schema upgrades and enabled before normal queries on every connection, preserving child references and cascading deletion. Schema version 5 adds a durable queue for retained audio pending deletion; a deleted note's audio path enters that queue in the same transaction as the note removal.

Schema version 6 adds a history revision and an optional FTS5 trigram index over normalized titles. Triggers update the revision and index on note insertion, deletion, and title updates. When the index is available and a bounded set in the page query contains at most 512 candidates, title search narrows the candidate set and applies the exact literal substring match. FTS5 secure deletion removes obsolete index entries.

Schema version 7 adds a nullable title provenance flag. Existing notes keep an unknown title source unless that information was already recorded in the imported legacy note.

Schema version 8 adds a nullable promotion deadline to pending audio deletions. Database opening rechecks the schema version after obtaining the writer lock so a second engine can skip work already completed by the first.

Schema version 9 indexes distinct single characters and adjacent pairs of Unicode code points in normalized titles. The primary key orders matching note IDs by timestamp and ID. Short searches page directly through the matching range and count it on demand without reading note bodies. Longer searches with more than 512 FTS candidates or without FTS use the first pair and verify the full literal against matching titles. Common pairs can still have many candidates. The upgrade processes 128 titles at a time. Triggers maintain postings on insert, update and deletion. This trades extra storage and write work for indexed lookups. Older app versions reject the newer schema.

Schema version 10 repairs title search keys containing embedded NUL characters and refreshes the corresponding search indexes. Display titles remain intact. Writes and queries use the same search normalization.

On desktop, a confirmed reset creates a separate marker in the app support directory. Startup checks it before reading preferences. Deletion removes the marker last, so a failed reset resumes on the next launch. A confirmed legacy preference is still honored.

## Audio Ownership

Android upgrades check legacy shared notes against the private cache directory and historical filename pattern. Eligible copies use the existing staged promotion and pending deletion mechanism. The migration does not claim matching filenames in external directories.

`ManagedAudioFile` carries explicit `external`, `temporary`, or `retained` ownership. Destructive operations validate that a path belongs to the corresponding app directory. External originals are never deleted. See [cache lifecycle](cache-lifecycle.md).


### Shutdown and history work

The Android IME and dictation pill request a Drift disconnect before destroying their Flutter engines. Teardown waits asynchronously for acknowledgement with a 2.5-second fallback. The main and share engines retain independent lifetimes.

The desktop app has one Drift client with a dedicated database worker. On a confirmed quit, it stops processing, waits for queued note and settings writes and closes its database connection before the native host exits. Closing the window to the background keeps that connection open.

The library requests an exact total only for the unfiltered heading. Search replaces that heading with the editor, so filtered pages use a lookahead row for navigation and retain exact counting on demand.
