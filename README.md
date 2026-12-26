<div align="center">
  <h1>kirp</h1>
  <p>[kɯɾp] <b>verb, turk.</b></p>
  <p>to crop - share just the part of your screen that matters.</p>
</div>

---

## What is kirp?

**kirp** is a tiny macOS menu bar app for sharing a section of your screen instead of the whole thing. Drag out a rectangle, and kirp mirrors it live into a regular window, which you can then pick in Discord, Teams, Zoom or any other screen share dialog. Perfect for ultrawide monitors, where sharing the full display leaves everyone squinting.

- Select any region like with `⌘⇧4` and get a live 60 fps mirror of it
- Stream window is a normal window, so every screen share picker can find it
- Dashed border marks the shared region on your screen (color configurable)
- Adjust the region while streaming, without interrupting the share
- Regions snap to app windows and screen edges, or click a window to take it whole (hold `⇧` to place freely)
- Buttons and tools sit right on the region, only visible to you; drag them to any corner
- Draw on the region with pen, eraser and laser pointer
- Magnify the whole stream or just a lens around the mouse
- Pin the stream window so other windows don't cover it
- One-click or hotkey blur to hide the stream when something private pops up
- Hide specific apps from the stream entirely (e.g. your password manager or messenger)
- Notifications stay out of the stream unless you allow them
- Global keyboard shortcuts, customizable in the settings
- Lives in the menu bar, no Dock icon

## Getting Started

### Prerequisites

- macOS 27 or later
- Xcode 27 (to build)

### Building

There are no prebuilt releases yet, so build it yourself:

1. Clone the repository

    ```bash
    git clone https://github.com/enercif/kirp.git
    cd kirp
    ```

2. Open `kirp.xcodeproj` in Xcode, let it resolve the Swift packages, and hit **Run** (`⌘R`).

3. On the first launch, a window helps you grant the **Screen Recording** permission. If you declined it before,
   turn it on under _System Settings → Privacy & Security → Screen & System Audio Recording_ and restart kirp.

### Usage

1. Click the kirp icon in the menu bar and choose **Bereich auswählen**, or press `⌃⌥⇧2`.
2. Drag out the region you want to share. `Esc` cancels.
3. A window mirroring that region appears. Move it wherever you like (another monitor, behind other windows - it keeps streaming).
4. In your call app, share **that window** instead of your screen.

Move the mouse into the region to reveal the buttons for closing, blurring, pinning, drawing and magnifying. Drag them by their grip; they snap to the corners unless you hold `⇧`. While the stream is blurred, the region has a solid orange border.

| Shortcut | Action                                 |
| -------- | -------------------------------------- |
| `⌃⌥⇧2`   | Select a region                        |
| `⌃⌥⇧3`   | Adjust the region, or use the last one |
| `⌃⌥⇧4`   | Draw                                   |
| `⌃⌥⇧5`   | Magnify                                |
| `⌃⌥⇧B`   | Blur                                   |
| `⌃⌥⇧P`   | Pin the stream window                  |

While magnifying, hold `⌃⌥` and scroll to change the level, or move the mouse to move the visible part (if it doesn't follow the mouse by itself). Selecting or adjusting a region reuses the same stream window.

### Settings

| Pane                     | What you can change                                          |
| ------------------------ | ------------------------------------------------------------ |
| **Allgemein**            | Mouse cursor, pinning of new streams, border and its color   |
| **Im Stream anzeigen**   | Notifications and apps that appear in the stream             |
| **Tastenkürzel**         | All global shortcuts                                         |

## Version 1.0 Roadmap

The following features are planned before the `v1.0` release:

- [ ] **Prebuilt releases**: signed and notarized builds on GitHub Releases, maybe a Homebrew cask
- [ ] **i18n**: English UI next to the current German one

## Acknowledgements

- [KeyboardShortcuts](https://github.com/sindresorhus/KeyboardShortcuts) by Sindre Sorhus for the global hotkeys

## Support

If you find kirp useful, consider buying me a coffee ☕

[![ko-fi](https://ko-fi.com/img/githubbutton_sm.svg)](https://ko-fi.com/enercif)

## License

This project is licensed under [MIT](LICENSE).
