<div align="center">

<img src="docs/icon.png" width="112" alt="Teum icon">

# Teum

**Widgets for the gap in your Mac.**

Your MacBook's notch is empty space. Click it, and it isn't.<br>
*Teum* (틈, "toom") is Korean for a small gap.

[한국어](README.ko.md) · [Install](#install) · [Report a bug](https://github.com/jaden70749/Teum/issues)

![macOS 12+](https://img.shields.io/badge/macOS-12%2B-1c1c24) ![Apple silicon and Intel](https://img.shields.io/badge/Apple%20silicon%20%2B%20Intel-universal-1c1c24) ![Swift, AppKit](https://img.shields.io/badge/Swift-AppKit-ff6b7d) [![MIT license](https://img.shields.io/badge/license-MIT-1c1c24)](LICENSE) [![Build](https://github.com/jaden70749/Teum/actions/workflows/build.yml/badge.svg)](https://github.com/jaden70749/Teum/actions/workflows/build.yml)

<img src="docs/hero.png" width="860" alt="Teum open in the notch with music and a calendar">

</div>

## Install

Paste this into Terminal:

```bash
curl -fsSL https://raw.githubusercontent.com/jaden70749/Teum/main/install.sh | bash
```

That's it. It downloads the latest release, checks it, puts Teum in Applications and opens it. Run the same line again to update. It never asks for your password, and you can [read the script](install.sh) first.

<details>
<summary>Prefer to download it yourself?</summary>

1. Get **Teum.zip** from the [latest release](https://github.com/jaden70749/Teum/releases/latest), unzip it and move Teum to Applications.
2. Open it once. macOS will say it can't check the app, because Teum isn't notarized by Apple yet.
3. Go to **System Settings › Privacy & Security**, scroll down and click **Open Anyway**.

</details>

## Hello

The first time you open Teum, the notch stretches down and says hello. Pick your widgets and colors right there, and watch them change above as you choose.

<div align="center"><img src="docs/welcome.gif" width="760" alt="The notch stretching down, writing hello and letting you pick widgets"></div>

Want to see it again? **Settings › About › Welcome tour**.

## In the notch

<div align="center"><img src="docs/notch.gif" width="760" alt="The notch opening"></div>

<table>
<tr>
<td width="50%"><img src="docs/widgets.png" alt="Home with a timer, calendar, next event and Keep Awake"></td>
<td width="50%"><img src="docs/timer.png" alt="Timer"></td>
</tr>
<tr>
<td><img src="docs/shelf.png" alt="Shelf with files"></td>
<td><img src="docs/clipboard.png" alt="Clipboard"></td>
</tr>
</table>

| | |
|---|---|
| **Home** | Pick up to four widgets: music, calendar, timer, next event, mirror, clipboard, Keep Awake |
| **Timer** | Countdown and Pomodoro, with the time left shown beside the closed notch |
| **Shelf** | Drop files on the notch, drag them out later, or drop them on AirDrop to send them. New screenshots land here |
| **Mirror** | A quick look at yourself before a call |
| **Clipboard** | Your last few copies, one click to use again |
| **Notes** | A scratchpad. Off at first, turn it on in Settings › Layout |
| **Headphones** | Their name and battery beside the notch when they connect |
| **Brightness & volume** | Shown in the notch, and optionally instead of the Mac's own display |

No notch? Teum draws a small one at the top of the screen.

## Wait, it does that?

- **Swipe the closed notch sideways** to change songs, or **⌥-click** it to play and pause.
- **Copy text out of pictures.** Put a screenshot on the shelf and press the button on it. It's read on your Mac, never uploaded.
- **Copy a sum** like `12,500 * 3 + 800` and the clipboard shows the answer.
- **Copy a color** like `#FF6B7D` and see it, then copy it as `rgb()`.
- **Switch input language or press Caps Lock** and the notch tells you which one you're in.
- **Join Zoom, Meet and Teams calls** from the Next Event widget.
- **Scroll on the timer** to set it, and see when it will end.

They're all listed in **Settings › Hidden Gems**.

## Make it yours

Click the gear in the open notch, or right-click the notch, for Settings. Drag widgets and tabs into the order you like, then pick the accent color, how bouncy it moves, the calendar, the widget background and the notch's edge.

<table>
<tr>
<td width="50%"><img src="docs/layout.png" alt="Layout settings"></td>
<td width="50%"><img src="docs/appearance.png" alt="Appearance settings"></td>
</tr>
</table>

## Permissions

Everything is optional. Teum works without them, just with less.

| Permission | What it's for |
|---|---|
| **Accessibility** | Replacing the Mac's brightness and volume display, and pasting straight from the clipboard page |
| **Calendars** | Showing your next event |
| **Camera** | The mirror. Nothing is saved or sent |
| **Automation** | Starting and controlling songs in Spotify or Apple Music |

Permissions stay on when Teum updates. Coming from 1.2.6 or earlier, turn Accessibility on once more.

## Privacy

No account, no analytics. Teum goes online for two things, and you can switch both off in Settings:

- **Album art:** sends the song title and artist to Apple's music search when a player doesn't provide a cover.
- **Updates:** asks GitHub for the latest version. Nothing installs until you click Update.

Clipboard history stays in memory and disappears when you quit.

## Good to know

- This is an early release. If something looks off, please [open an issue](https://github.com/jaden70749/Teum/issues) with a screenshot and your macOS version.
- macOS has no public way to read what's playing or to keep a window fixed by the notch, so Teum uses private system features for those. A macOS update could break them.

## Uninstall

Quit Teum from its settings, then run:

```bash
rm -rf /Applications/Teum.app ~/Applications/Teum.app
defaults delete io.github.jaden70749.teum
```

## Build it yourself

With Xcode or its command line tools installed:

```bash
git clone https://github.com/jaden70749/Teum.git
cd Teum
scripts/build.sh
open build/Teum.app
```

<details>
<summary>Where things are</summary>

| Folder | What's inside |
|---|---|
| `Sources/Core` | Settings, music, timer, updates, shared views |
| `Sources/Notch` | The notch and its pages |
| `Sources/Welcome` | The tour on first launch |
| `Sources/Settings` | The settings window |
| `scripts` | Building the app and taking the pictures above |

Plain AppKit, no dependencies.

</details>

## License

Teum is open source under the [MIT License](LICENSE). Use it, change it, share it.
