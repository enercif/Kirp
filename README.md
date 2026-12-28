<div align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/media/logo-dark.png">
    <img src="docs/media/logo.png" width="128" alt="Kirp logo">
  </picture>
  <h1>Kirp</h1>
  <p>[kɯɾp] <b>verb, turk.</b></p>
  <p>to crop - share just the part of your screen that matters.</p>
  <a href="docs/media/demo.mp4"><img src="docs/media/demo.gif" width="880" alt="Demo: select a region, share its window in a call, drag another window into it, draw on it, magnify it and blur it"></a>
</div>

## What is Kirp?

**Kirp** is a tiny menu bar app for your Mac. Drag out a region, and Kirp turns it into its own window that you can share in Discord, Teams, Zoom or any other call. Perfect for ultrawide monitors, where sharing the full screen leaves everyone squinting.

## Features

<table>
  <tr>
    <td width="50%"><img src="docs/media/select.png" alt="Selecting a region of the screen"></td>
    <td width="50%"><img src="docs/media/draw.png" alt="Drawing on the shared region"></td>
  </tr>
  <tr>
    <td><img src="docs/media/magnify.png" alt="Magnifying a detail with the lens"></td>
    <td><img src="docs/media/blur.png" alt="Blurring the stream while a private message is open"></td>
  </tr>
</table>

- ✂️ **Select** - drag out any region, or click a window to take it whole
- 🔄 **Adjust** - move or resize the region while you're sharing
- ✏️ **Draw** - pen, eraser and laser pointer
- 🔍 **Magnify** - the whole stream, or a lens at your mouse
- 🫣 **Blur** - hide everything with one click or shortcut
- 🔒 **Stay private** - keep notifications and chosen apps out of the stream
- 📌 **Pin** - keep the stream window in front of other windows
- ⌨️ **Shortcuts** - for everything, and you can change them all
- 🌍 **20 languages** - Kirp follows the language of your Mac

## Pricing

|                     | Kirp Free | Kirp Pro | Kirp Ultra Max Enterprise |
| ------------------- | :-------: | :------: | :-----------------------: |
| Share a region      |    ✅     |    ✅    |            ✅             |
| Draw, magnify, blur |    ✅     |    ✅    |            ✅             |
| Hide private stuff  |    ✅     |    ✅    |            ✅             |
| Price per month     |  **€0**   |  **€0**  |          **€0**           |
| Price per year      |  **€0**   |  **€0**  |     **€0** (save 0%!)     |

Other apps would like a subscription for drawing a rectangle on your screen. I looked into it, and it turns out rectangles are a free ressource.

No trial, no account, no "Upgrade to Pro to unlock the color red". Every feature is free and stays free.

## Getting Started

### Installation

Kirp needs macOS 26 or later.

With [Homebrew](https://brew.sh):

```bash
brew install --cask enercif/tap/kirp
```

Kirp is not notarized by Apple yet, so the cask removes the quarantine flag that would make macOS block the first launch.

Or by hand:

1. Download the latest `.dmg` from [Releases](https://github.com/enercif/Kirp/releases/latest), open it and drag Kirp into **Applications**.

2. Open Kirp. macOS blocks the first launch. Go to _System Settings → Privacy & Security_, scroll down and click **Open Anyway**.

On the first launch, a window helps you grant the **Screen Recording** permission, the only one Kirp needs. If you declined it before, turn it on under _System Settings → Privacy & Security → Screen & System Audio Recording_ and restart Kirp. Until Kirp is notarized, macOS may ask for it again after an update.

### Usage

1. Click the Kirp icon in the menu bar and choose **Select Region**, or press `⌃⌥S`.
2. Drag out the region you want to share. `Esc` cancels.
3. A window mirroring that region appears. Move it wherever you like (another monitor, behind other windows - it keeps streaming).
4. In your call app, share **that window** instead of your screen.

Move the mouse into the region to reveal the buttons for closing, blurring, pinning, drawing and magnifying. Drag them by their grip; they snap to the corners unless you hold `⇧`. While the stream is blurred, the region has a solid orange border.

| Shortcut | Action                                 |
| -------- | -------------------------------------- |
| `⌃⌥S`    | Select a region                        |
| `⌃⌥⇧S`   | Adjust the region, or use the last one |
| `⌃⌥D`    | Draw                                   |
| `⌃⌥M`    | Magnify                                |
| `⌃⌥B`    | Blur                                   |
| `⌃⌥P`    | Pin the stream window                  |
| `⌃⌥X`    | Stop the stream                        |

While magnifying, hold `⌃⌥` and scroll to change the level, or move the mouse to move the visible part (if it doesn't follow the mouse by itself). Selecting or adjusting a region reuses the same stream window.

### Settings

| Pane               | What you can change                                          |
| ------------------ | ------------------------------------------------------------ |
| **General**        | Mouse cursor, pinning of new streams, border and its color   |
| **Show in Stream** | Notifications and apps that appear in the stream, searchable |
| **Shortcuts**      | All global shortcuts                                         |

### Languages

Kirp follows the language of your Mac. To pick another one just for Kirp, go to _System Settings → General → Language & Region → Applications_.

Arabic, Chinese (Simplified and Traditional), Dutch, English, French, German, Hindi, Indonesian, Italian, Japanese, Korean, Polish, Portuguese (Brazil), Russian, Spanish, Swedish, Turkish, Ukrainian, Vietnamese

Found a wrong or odd translation? Please [open an issue](https://github.com/enercif/Kirp/issues).

## Building from Source

You need Xcode 27.

1. Clone the repository

    ```bash
    git clone https://github.com/enercif/Kirp.git
    cd Kirp
    ```

2. Open `kirp.xcodeproj` in Xcode, choose your own team under _Signing & Capabilities_, let it resolve the Swift packages, and hit **Run** (`⌘R`).

## Roadmap

- [ ] **Notarized builds**

## Acknowledgements

- [KeyboardShortcuts](https://github.com/sindresorhus/KeyboardShortcuts) by Sindre Sorhus for the global hotkeys

## Support

If you find Kirp useful, consider buying me a coffee ☕

[![ko-fi](https://ko-fi.com/img/githubbutton_sm.svg)](https://ko-fi.com/enercif)

## License

This project is licensed under [MIT](LICENSE).
