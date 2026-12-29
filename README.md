<p align="right"><a href="README.zh-CN.md">简体中文</a> | <strong>English</strong></p>

<p align="center"><img src="Velto/Resources/Assets.xcassets/AppIcon.appiconset/icon_256x256@1x.png" width="128" alt="Velto icon"></p>

<h1 align="center">Velto</h1>

<p align="center">
  Live Dock window previews · Alt+Tab window switching · click a Dock icon to minimize / restore
</p>

<p align="center">
  <a href="https://github.com/Kyushh0521/Velto/actions/workflows/build-macos.yml">
    <img src="https://github.com/Kyushh0521/Velto/actions/workflows/build-macos.yml/badge.svg" alt="Build (macOS)">
  </a>
  <img src="https://img.shields.io/badge/macOS-14%2B-blue" alt="macOS 14+">
  <img src="https://img.shields.io/badge/Swift-6-orange" alt="Swift 6">
  <img src="https://img.shields.io/badge/license-MIT-green" alt="MIT">
  <a href="https://github.com/Kyushh0521/Velto/releases/latest"><img src="https://img.shields.io/github/v/release/Kyushh0521/Velto" alt="Latest release"></a>
  <a href="https://github.com/Kyushh0521/Velto/releases"><img src="https://img.shields.io/github/downloads/Kyushh0521/Velto/total" alt="Downloads"></a>
</p>

Velto is a macOS menu bar utility that brings taskbar-style window management to the Dock: hover any app's Dock icon to preview all of its windows live and click a thumbnail to jump straight to that window; hold Option+Tab to cycle through every window. The original click-to-minimize/restore behavior is fully preserved.

## Features

### Live Dock window previews
- Hover a running app's Dock icon to see live thumbnails (~2 fps) of all its windows, including minimized and other-Space windows
- Click a thumbnail to switch to that exact window (un-minimizes and jumps across Spaces automatically)
- Hover a thumbnail to close, minimize, toggle full screen, or quit the app
- Works with the Dock on the bottom, left, or right; the panel anchors to the icon
- Clicking a Dock icon or a preview control suppresses the preview until the mouse leaves and returns (0.5s expiry); the switcher syncs its window list every 0.5s while open

### Option+Tab window switcher
- Option+Tab opens the full window list; keep tapping Tab to cycle, Shift reverses, release Option to confirm, Esc cancels
- Windows sorted alphabetically (Chinese names first, then English)
- Option+` switches between windows of the current app only

### Click a Dock icon to minimize / restore
- Click the frontmost app's Dock icon to minimize all its windows (or hide the app); click again to restore them all
- Middle-click a Dock icon to open a new window; optional global hotkey to minimize everything
- Excluded-apps list, launch at login, GitHub update checks

## Shortcuts

| Action | How |
| --- | --- |
| Preview an app's windows | Hover its Dock icon |
| Jump to a specific window | Click its thumbnail in the preview |
| Cycle all windows | Hold Option, tap Tab (Shift reverses, release Option to confirm, Esc cancels) |
| Current app's windows only | Option+` |
| Minimize / restore an app | Click its Dock icon |
| New window | Middle-click its Dock icon |

## Settings

Click the menu bar icon to open settings: toggle Dock previews and the Option+Tab switcher, click-to-minimize behavior (minimize vs. hide), middle-click action, minimize-all hotkey, excluded apps, preview/switcher customization (hover delay, thumbnail size and count limit, refresh rate, switcher modifier key, panel animation), in-app language (English/中文), launch at login, and update checks.

## Permissions

| Permission | Purpose | Required |
| --- | --- | --- |
| Accessibility | Detect Dock icon clicks and hovers, enumerate and operate windows, listen for Option+Tab | Yes |
| Screen Recording | Render live window thumbnails | No (without it, previews degrade to app icon + title; click-to-switch still works) |

Velto collects and uploads no data; window images exist only in memory to draw thumbnails.

## Install

Download the latest `.dmg` (or `.zip`) from [Releases](https://github.com/Kyushh0521/Velto/releases), open it, and drag `Velto.app` into Applications.

> The build is not notarized by Apple. If Gatekeeper blocks the first launch, right-click the app and choose Open, or run
> `xattr -dr com.apple.quarantine /Applications/Velto.app`

After first launch, enable Velto under System Settings → Privacy & Security → Accessibility; live thumbnails also need Screen Recording (Velto's settings page links straight there).

## FAQ

**The preview panel doesn't appear.**
Check that Accessibility permission is granted, and that Dock previews are enabled in Velto's settings. Previews only show for running apps with windows.

**Thumbnails show only an icon and title.**
Screen Recording permission is missing. Grant it under System Settings → Privacy & Security → Screen Recording, then relaunch Velto.

**Option+Tab does nothing.**
Make sure the switcher is enabled in settings and Accessibility permission is granted. Note this is Option+Tab, not Command+Tab — macOS keeps its own app switcher.

**How do I update?**
Velto checks GitHub Releases for new versions (see its settings page), or download the latest `.dmg` from [Releases](https://github.com/Kyushh0521/Velto/releases) and replace the app.

**How do I uninstall?**
Quit Velto from its menu bar icon, drag `Velto.app` to the Trash, and remove it from the Accessibility / Screen Recording lists in System Settings if you like.

## Build from source

Requires macOS 14+ and Xcode 16 (Swift 6):

```bash
git clone https://github.com/Kyushh0521/Velto.git
cd Velto
open Velto.xcodeproj   # run the Velto scheme
```

Or from the command line:

```bash
xcodebuild -project Velto.xcodeproj -scheme Velto -configuration Release build
xcodebuild -project Velto.xcodeproj -scheme Velto -destination 'platform=macOS' test
```

Every push to `main` is built and unit-tested on a macOS GitHub Actions runner, which also packages `Velto.app` as an artifact.

## Changelog

See [CHANGELOG.md](CHANGELOG.md).

## Credits and license

Velto is a derivative of the open-source [ClickAgain](https://github.com/qingtengCHINA/ClickAgain) (© QingTengStudio). The Dock preview and Option+Tab switcher are original implementations using public Apple APIs only (Accessibility, ScreenCaptureKit, CGEventTap).

Licensed under the [MIT License](LICENSE).
