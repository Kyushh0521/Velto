# Changelog

## v1.3.14 — 2026-12-29
- Switcher panel hides instantly on commit; window activation runs asynchronously afterwards
- 切换器确认后立即消失，窗口激活异步执行

## v1.3.13 — 2026-12-29
- Darker control-button glyphs and richer glass color
- Preview and switcher now sync their window lists while open, so closed windows disappear immediately
- 操作按钮图标加深；预览/切换器打开期间同步窗口列表，已关闭窗口立即消失

## v1.3.12 — 2026-12-29
- Preview control buttons (close/minimize/full-screen/quit) and thumbnail selection now suppress the preview until the mouse leaves and returns
- Control buttons restyled in macOS 26 Liquid Glass fashion (frosted material, translucent color, specular rim)
- Preview suppression expires after 1.2s so a missed mouse-leave event can no longer block hover previews
- 操作按钮点击后抑制预览；按钮改为 macOS 26 毛玻璃风格；抑制自动过期防悬停失效

## v1.3.11 — 2026-12-29
- Menu bar popover: opaque window background, no transparent top/bottom strips
- Dock preview retries when window enumeration transiently returns empty, so previews reliably appear
- Full audit: type-to-search code and stale feature descriptions removed everywhere (app, READMEs); dead-code scan clean
- 菜单面板透明边框修复；预览枚举失败自动重试；全面清理已删除功能的代码与描述

## v1.3.10 — 2026-12-29
- Switcher lists only regular (Dock-visible) apps: background/accessory processes like loginwindow and MenuBarAgent are excluded
- Cross-process duplicate windows (e.g. Shadowrocket appearing twice) are deduped by bundle ID + title
- 切换器只显示常规应用，后台进程不再出现；跨进程同名窗口去重

## v1.3.9 — 2026-12-29
- Menu bar popover auto-dismiss now closes only its own window, not the Settings window opened from it
- 菜单面板自动关闭只关自身，不再误关设置窗口

## v1.3.8 — 2026-12-29
- Actually gate CG-window appending (the v1.3.7 change missed its target): PiP/helper windows no longer appear as blank duplicates
- 真正关闭 CG 辅助窗追加（v1.3.7 修改未命中），画中画等不再以空白重复图出现

## v1.3.7 — 2026-12-29
- Duplicate blank previews fixed at the root: CG-only helper windows are no longer appended when an app has real AX windows, and title-less entries are dropped
- Menu bar popover disappears directly after the mouse leaves (no fade)
- Removed type-to-search from the switcher (unusable while holding the modifier)
- 重复空白预览根治；菜单面板移出直接消失；删除切换器输入搜索

## v1.3.6 — 2026-12-29
- Screen Recording troubleshooting in Settings: reset & re-grant plus one-click relaunch (the permission only takes effect for a fresh process)
- 设置中增加屏幕录制重置重新授权与一键重启（权限需新进程才生效）

## v1.3.5 — 2026-12-29
- Menu bar popover stays while the mouse is over it and fades out automatically after the mouse leaves
- Open-source credit now thanks QingTengStudio (ClickAgain) instead of Panstanic
- 菜单栏面板鼠标聚焦保持显示、移出自动淡出；开源致谢改为 QingTengStudio

## v1.3.4 — 2026-12-29
- Stronger duplicate-window removal in previews/switcher (same title + overlapping frame, title-less helper windows)
- Clicking a Dock icon (open/minimize) suppresses the preview until the mouse leaves and returns
- Removed the Minimized badge so switcher grid cards align evenly
- 重复窗口强去重；点击 Dock 后抑制预览（移开再放回才显示）；去掉已最小化徽标，网格严格对齐

## v1.3.3 — 2026-12-29
- Permissions survive updates: the app is signed with a fixed designated requirement (bundle ID only), so Accessibility/Screen Recording grants no longer reset on every update
- Fixed the transparent frame around the menu bar popover
- 授权跨版本保留（固定签名 designated requirement）；修复菜单栏弹出面板的透明外框

## v1.3.2 — 2026-12-29
- Right/middle-click on a Dock icon hides the preview and suppresses it until the mouse leaves the icon, so the Dock context menu is never covered
- Accessibility warning after updates: explains the stale-grant cause and adds a one-click reset & re-grant button
- 右键/中键点击 Dock 图标时隐藏并抑制预览（离开图标后恢复），不再挡住右键菜单；辅助功能警告增加原因说明与一键重置重新授权

## v1.3.1 — 2026-12-29
- About page author is now Winston; preview control buttons use macOS traffic-light colors
- Fixed duplicate blank thumbnail for single-window apps, hover sometimes not showing the preview, and switcher/preview selection not opening the window
- Switcher grouping removed; windows sorted alphabetically (Chinese names first, then English)
- 关于页作者改为 Winston；预览操作按钮用 macOS 红黄绿配色；修复单窗口应用出现空白重复缩略图、悬停无反应、选中无法打开窗口；删除切换器分组，改按首字母排序（中文在前）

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
