# Changelog

## v1.4.14 — 2026-12-30
- Menu bar icon highlight fixed for good: replaced SwiftUI MenuBarExtra (no public dismissal API, highlight desynced after closing from code) with an owned NSStatusItem + custom panel, so the oval frosted highlight lights only while the panel is open and clears immediately on option click, mouse-leave (300ms), outside click, or Esc
- 菜单栏图标高亮彻底修复：弃用 SwiftUI MenuBarExtra（无公开关闭 API，代码关窗后高亮脱节残留），改为自有 NSStatusItem + 自定义面板，椭圆毛玻璃高亮仅在面板打开时亮起，点击选项/移开 300ms/点击外部/Esc 后立刻熄灭

## v1.4.13 — 2026-12-30
- Dock preview frames now match each window's own size: every window gets a frame scaled to its real aspect ratio, the panel's total width/height adapt to the sum of frame widths and the tallest frame, and each window image is centered in its frame (never cropped)
- Dock 预览边框按每个窗口自身大小规划：各窗口按真实宽高比缩放成框，面板总宽为各框宽之和、总高由最高框决定，画面在各自框内居中显示（永不裁切）

## v1.4.12 — 2026-12-30
- Fixed menu bar popover not dismissing (regression from v1.4.9): clicking an option closes it immediately again, moving the mouse away closes it after 300ms; the popover window is now located reliably on each presentation and the status icon highlight is cleared manually
- 修复菜单栏面板不消失（v1.4.9 引入的回归）：点击选项立刻消失，鼠标移开 300ms 后消失；面板窗口每次呈现时可靠定位，状态栏图标高亮手动清除

## v1.4.11 — 2026-12-30
- Popover dismissal hardened: if toggling via the status item button does not close it, force-close the window and clear the icon highlight, so Settings and the popover never coexist
- 面板关闭兜底：状态栏按钮收起失效时强制关窗并清除图标高亮，设置窗口与面板不再同时存在

## v1.4.10 — 2026-12-30
- Thumbnails use a fixed frame with the window image scaled to fit entirely inside (never cropped), replacing the dynamic-height approach
- 缩略图改为固定外框，窗口画面自适应缩放完整显示，不再裁切

## v1.4.9 — 2026-12-30
- Fixed menu bar icon keeping its highlighted background after opening Settings (popover now dismisses through the status item button so SwiftUI clears the highlight)
- 修复打开偏好设置后菜单栏图标残留高亮背景（改为经状态栏按钮正常收起面板）

## v1.4.8 — 2026-12-30
- Thumbnails now preserve each window's aspect ratio (DockDoor-style) instead of filling a fixed 216x128 box, so taller windows are no longer cropped
- 缩略图按窗口真实宽高比等比显示（参考 DockDoor），较高的窗口不再被裁切

## v1.4.7 — 2026-12-29
- Menu bar popover closes immediately after choosing an option; moving the mouse away without choosing dismisses it after 300ms (was 700ms)
- 菜单栏面板点击选项后立即消失；未点击移开鼠标 300 毫秒后消失（原 700 毫秒）

## v1.4.6 — 2026-12-29
- Right/middle-click suppression no longer expires while the context menu is open; preview returns only after the mouse leaves the icon
- 右键菜单期间预览抑制不自动过期，移开图标后才恢复

## v1.4.5 — 2026-12-29
- Preview thumbnails follow DockDoor's approach: ScreenCaptureKit first, CGWindowListCreateImage fallback so minimized/off-screen windows also show their last frame instead of an icon
- 预览缩略图参考 DockDoor：SC 优先、CGWindowListCreateImage 兜底，最小化/离屏窗口也有画面

## v1.4.4 — 2026-12-29
- Window enumeration filters aligned with mature open-source switchers (layer 0, alpha > 0.05, minimum 60x40 size, CGS space check)
- 窗口枚举过滤与成熟开源切换器对齐

## v1.4.3 — 2026-12-29
- Phantom helper windows (e.g. Nagram media viewer that was never opened) filtered via CGS space lookup, the same approach DockDoor/AltTab use: windows belonging to no Space are hidden helpers
- 用 CGS Space 查询过滤幻影辅助窗（参考 DockDoor/AltTab），无 Space 的窗口不再出现

## v1.4.2 — 2026-12-29
- Switcher: blank helper windows from secondary processes of the same app (title = app name) are dropped when a real titled window exists
- 切换器：同应用辅助进程的空白窗口（标题=应用名）在已有真实窗口时丢弃

## v1.4.1 — 2026-12-29
- Fixed hover previews sometimes not appearing: hover events now use trailing-edge throttling so the final mouse position is always processed
- Preview suppression expiry tuned to 1s; shorter in-app feature descriptions
- 修复悬停预览偶尔不出现（尾随节流）；抑制过期改为 1 秒；应用内说明简要化

## v1.4.0 — 2026-12-29
Consolidated release rolling up the rapid v1.3.1–v1.3.14 iterations.

- Permissions survive updates: fixed designated-requirement signing (bundle ID only) for Accessibility and Screen Recording, with reset & re-grant helpers in Settings
- Duplicate/blank previews fixed at the root: CG helper/PiP windows no longer appended, title-less entries dropped, cross-process duplicates deduped, background/accessory processes excluded from the switcher
- Switcher: grouping and type-to-search removed; alphabetical order (Chinese first, then English); panel hides instantly on commit; window list syncs while open so closed windows vanish
- Dock preview: click/right/middle-click and control buttons suppress the preview until the mouse leaves and returns (with 0.5s expiry so hover never gets stuck); enumeration retries; window list syncs while open
- Preview control buttons in macOS 26 Liquid Glass style (frosted material, translucent traffic-light colors)
- Menu bar popover: opaque background (no transparent strips), auto-dismisses after the mouse leaves without closing the Settings window
- About page author Winston; open-source credit to QingTengStudio (ClickAgain)
- 整合 v1.3.1–v1.3.14 快速迭代：授权跨版本保留、重复空白预览根治、切换器首字母排序且确认秒关、点击/操作后抑制预览、macOS 26 毛玻璃操作按钮、菜单面板自动消失、致谢 QingTengStudio

## v1.3.0 — 2026-12-29
- Windows-style Alt+Tab: hold the modifier to open the switcher, Tab/arrows move the selection, release to switch; now includes every window — minimized, on other desktops, hidden apps, and accessory apps
- Removed the customizable Status Trio menu bar icon; the two-window glyph is now the only menu bar icon
- Windows 式 ⌥Tab：按住打开、Tab/方向键移动选择、松开切换，包含全部窗口（最小化/其它桌面/隐藏应用/accessory 应用）；删除 Status Trio 菜单栏图标功能

## v1.2.0 — 2026-12-29
- Panel fade & scale animation (toggleable), preview keyboard navigation (arrow keys + Return, Esc to close), excluded-apps list now also applies to Dock previews
- first-launch onboarding guide; in-app language selection (English default, Simplified Chinese available)
- Thumbnail cache: repeat hovers show the last frame instantly; diagnostics log export in Settings
- 面板淡入缩放动画（可开关）、预览键盘导航、排除名单同步预览、切换器按应用分组、首次启动引导、应用内语言选择（默认英文）、缩略图缓存秒显、诊断日志导出

## v1.1.0 — 2026-12-29
- Customization settings for previews and the switcher: hover delay (0–1000 ms), thumbnail size (S/M/L), max thumbnails shown, preview refresh rate (static/1/2 fps), and switcher modifier key (⌥/⌃/⌘ + Tab)
- 新增自定义设置：悬停延迟、缩略图大小、最多显示数量、预览刷新率、切换器修饰键

## v1.0.0 — 2026-12-29
- First release: click a Dock icon to minimize/restore windows, Dock-hover live window previews, Option+Tab window switching with type-to-search
- App icon: overlapping windows with a V over a Dock tray, soft lavender gradient, macOS icon grid
- Menu bar icon: two-window glyph matching the app icon (filled with a V cutout while running, outline when stopped)
- 首个正式版本：点击 Dock 图标最小化/还原、悬停实时窗口预览、⌥Tab 全窗口切换（支持打字搜索）；双窗 V 应用图标与同造型菜单栏图标
