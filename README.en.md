# Velto

Dock live window previews · Alt+Tab window switching · click a Dock icon to minimize / restore.

Velto is a macOS menu bar utility that brings taskbar-style window management to the Dock:
hover a running app's Dock icon to preview all of its windows live (including minimized and
other-Space windows) and click a thumbnail to jump straight to that window; hold Option+Tab
to cycle through every window, type to search, release to switch. The original
click-to-minimize/restore behavior is fully preserved.

- Requires macOS 14+, Accessibility permission (Screen Recording optional, for live thumbnails)
- Download `Velto.app` from the latest [Actions build](https://github.com/Kyushh0521/Velto/actions)
- Build from source with Xcode 16: open `ClickAgain.xcodeproj`, run the `ClickAgain` scheme

Velto is a derivative of [ClickAgain](https://github.com/qingtengCHINA/ClickAgain)
(© QingTengStudio); the preview and switcher features are original implementations using
public Apple APIs only. MIT licensed — see [LICENSE](LICENSE).
