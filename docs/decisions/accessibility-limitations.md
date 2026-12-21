# Accepted accessibility limitations

The owner has chosen to retain the following behavior. These decisions apply
only to the controls described here. They do not establish WCAG conformance.

| ID | Decision | Remaining effect |
|---|---|---|
| A11Y-02 | Keep drag-based vertical positioning of the dictation pill, with horizontal presets on Android and six top and bottom positions on desktop. | Users who cannot drag can choose a preset but cannot freely select the vertical position. |
| A11Y-03 | Retain the current unplayed waveform colors in both themes. | The seek track can fall below 3:1 contrast against the player surface. |
| A11Y-05 | Keep the five-minute lifetime of a pending desktop dictation without extension. | Users who need longer must dictate again. |
| A11Y-06 | Keep the current outline on incomplete tasks. | The circle may have insufficient contrast. |
| A11Y-07 | Retain the normal-contrast focus borders for search and API key fields. | The focus border can fall below 3:1. High-contrast mode uses a stronger border. |
| A11Y-08 | Keep white labels and symbols on solid blue controls, including dictation buttons, switch thumbs, step numbers and selected note markers, in both themes. | In dark mode white on `#5B97F8` gives 2.91:1 at rest, below 4.5:1 for regular text and 3:1 for essential icons. When Flutter reports high contrast, the blue fill changes to `#2462C3` for 5.82:1 with white. Other accents retain automatic foreground selection. |
| A11Y-09 | Keep the KDE Wayland clipboard replacement prompt in the non-focusing pill so the editor retains focus. | Keyboard-only users can discard but cannot confirm one-time replacement from the keyboard. |
| A11Y-10 | Keep drag-based pointer resizing of the library and settings sidebars. | Mouse and touch users can reset the width by double-tapping but must drag to set a custom width. Keyboard and accessibility actions remain available. |
| A11Y-12 | Keep only start and stop assigned by default on desktop. | Keyboard users need to configure shortcuts for pause, resume and discard. |
| A11Y-15 | Keep the library title on one line and shrink it when space is limited. | The title may not reflect the full system text enlargement. |
