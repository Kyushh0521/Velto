<p align="right"><a href="README.zh-CN.md">简体中文</a> | <strong>English</strong></p>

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
</p>

Velto is a macOS menu bar utility that brings taskbar-style window management to the Dock: hover any app's Dock icon to preview all of its windows live and click a thumbnail to jump straight to that window; hold Option+Tab to cycle through every window. The original click-to-minimize/restore behavior is fully preserved.

## Features

### Live Dock window previews
- Hover a running app's Dock icon to see live thumbnails (~2 fps) of all its windows, including minimized and other-Space windows
- Click a thumbnail to switch to that exact window (un-minimizes and jumps across Spaces automatically)
- Hover a thumbnail to close, minimize, toggle full screen, or quit the app
- Works with the Dock on the bottom, left, or right; the panel anchors to the icon

### Option+Tab window switcher
- Option+Tab opens the full window list; keep tapping Tab to cycle, Shift reverses, release Option to confirm, Esc cancels
- Type to filter by app name or window title
- Option+` switches between windows of the current app only

### Click a Dock icon to minimize / restore
- Click the frontmost app's Dock icon to minimize all its windows (or hide the app); click again to restore them all
- Middle-click a Dock icon to open a new window; optional global hotkey to minimize everything
- Excluded-apps list, launch at login, menu bar icon styles, GitHub update checks

## Permissions

| Permission | Purpose | Required |
| --- | --- | --- |
| Accessibility | Detect Dock icon clicks and hovers, enumerate and operate windows, listen for Option+Tab | Yes |
| Screen Recording | Render live window thumbnails | No (without it, previews degrade to app icon + title; click-to-switch still works) |

Velto collects and uploads no data; window images exist only in memory to draw thumbnails.

## Install

Download the `Velto-macos` artifact from the latest [Actions build](https://github.com/Kyushh0521/Velto/actions), unzip `Velto.app`, and drag it into Applications.

> The build is not notarized by Apple. If Gatekeeper blocks the first launch, right-click the app and choose Open, or run
> `xattr -dr com.apple.quarantine /Applications/Velto.app`

After first launch, enable Velto under System Settings → Privacy & Security → Accessibility; live thumbnails also need Screen Recording (Velto's settings page links straight there).

## Build from source

Requires macOS 14+ and Xcode 16 (Swift 6):

```bash
git clone https://github.com/Kyushh0521/Velto.git
cd Velto
open ClickAgain.xcodeproj   # run the ClickAgain scheme
```

Or from the command line:

```bash
xcodebuild -project ClickAgain.xcodeproj -scheme ClickAgain -configuration Release build
xcodebuild -project ClickAgain.xcodeproj -scheme ClickAgain -destination 'platform=macOS' test
```

Every push to `main` is built and unit-tested on a macOS GitHub Actions runner, which also packages `Velto.app` as an artifact.

## Credits and license

Velto is a derivative of the open-source [ClickAgain](https://github.com/qingtengCHINA/ClickAgain) (© QingTengStudio). The Dock preview and Option+Tab switcher are original implementations using public Apple APIs only (Accessibility, ScreenCaptureKit, CGEventTap).

Licensed under the [MIT License](LICENSE).
