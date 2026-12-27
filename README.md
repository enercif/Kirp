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
- Available in 20 languages

## Getting Started

### Installation

kirp needs macOS 27 or later.

1. Download the latest version from [Releases](https://github.com/enercif/kirp/releases/latest), unzip it and move `kirp.app` to your **Applications** folder.

2. Open kirp. The app is not notarized by Apple yet, so macOS blocks the first launch. Go to
   _System Settings → Privacy & Security_, scroll down and click **Open Anyway**.

3. On the first launch, a window helps you grant the **Screen Recording** permission, the only one kirp needs. If you
   declined it before, turn it on under _System Settings → Privacy & Security → Screen & System Audio Recording_ and restart kirp.

### Usage

1. Click the kirp icon in the menu bar and choose **Select Region**, or press `⌃⌥⇧2`.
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
| **General**              | Mouse cursor, pinning of new streams, border and its color   |
| **Show in Stream**       | Notifications and apps that appear in the stream, searchable |
| **Shortcuts**            | All global shortcuts                                         |

### Languages

kirp follows the language of your Mac. To pick another one just for kirp, go to _System Settings → General → Language & Region → Applications_.

Arabic, Chinese (Simplified and Traditional), Dutch, English, French, German, Hindi, Indonesian, Italian, Japanese, Korean, Polish, Portuguese (Brazil), Russian, Spanish, Swedish, Turkish, Ukrainian, Vietnamese

Found a wrong or odd translation? Please [open an issue](https://github.com/enercif/kirp/issues).

## Building from Source

You need Xcode 27.

1. Clone the repository

    ```bash
    git clone https://github.com/enercif/kirp.git
    cd kirp
    ```

2. Open `kirp.xcodeproj` in Xcode, choose your own team under _Signing & Capabilities_, let it resolve the Swift packages, and hit **Run** (`⌘R`).

## Roadmap

- [ ] **Notarized builds**, maybe with a Homebrew cask

## Acknowledgements

- [KeyboardShortcuts](https://github.com/sindresorhus/KeyboardShortcuts) by Sindre Sorhus for the global hotkeys

## Support

If you find kirp useful, consider buying me a coffee ☕

[![ko-fi](https://ko-fi.com/img/githubbutton_sm.svg)](https://ko-fi.com/enercif)

## License

This project is licensed under [MIT](LICENSE).
