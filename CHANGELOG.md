# Changelog

## v1.5.7 — 2026-12-30
- Mouse-away preview dismissal is now a plain 180ms fade-out; removed the slide-toward-the-Dock animation and its code
- 鼠标移开预览消失改为直接 180ms 淡出，移除向 Dock 滑动动画及其代码

## v1.5.6 — 2026-12-30
- Fixed hover previews occasionally never appearing even after moving away and back: added DockDoor-style dual-signal hover detection (AXObserver on the Dock's selected item, in addition to mouse tracking), a 5s health check that re-enables a system-disabled event tap and rebuilds the Dock observer after Dock restarts, click-suppression that clears by actual pointer position instead of relying on a leave event, and self-healing for stale hover tasks / invisible-but-shown panels
- 修复偶尔悬停无预览、移开再放回也不出现：新增 DockDoor 式双信号悬停检测（AXObserver 订阅 Dock 选中图标，与鼠标追踪并行）、5 秒健康检查（事件监听被系统禁用自动重开、Dock 重启后重建观察者）、点击抑制按鼠标实际位置解除而非依赖离开事件、残留悬停任务与假可见面板自愈

## v1.5.5 — 2026-12-30
- Preview dismissal reworked: clicking a Dock app icon hides the preview immediately and suppresses it until the pointer leaves the icon and returns (staying on the icon never re-shows it, no more 1s expiry); moving the pointer away from icon and panel now hides immediately with a slide-toward-the-Dock fade animation (direction follows Dock position), no more 280ms grace delay
- 预览消失逻辑修改：点击 Dock 应用图标立刻消失，鼠标一直停在图标上就一直不显示，移走再放回来才显示（取消 1 秒过期）；鼠标移开图标与面板立刻消失，带向 Dock 方向滑动淡出动画（方向随 Dock 位置），取消 280ms 宽限

## v1.5.4 — 2026-12-30
- Phantom windows from apps like Quark （分享链接/照片查看器 never opened) no longer appear in previews/switcher: window filtering now uses the AltTab approach — CGSCopyWindowsWithOptionsAndTags enumerates truly visible windows across all Spaces, and created-but-hidden helper windows are dropped (minimized, hidden-app, and inactive native tab windows are kept)
- 夸克网盘等应用未打开的幻影窗口（分享链接/照片查看器）不再出现在预览/切换器：改用 AltTab 的成熟过滤——以 CGSCopyWindowsWithOptionsAndTags 枚举所有桌面真正可见的窗口，已创建但隐藏的辅助窗被过滤（最小化、隐藏应用、非活动原生标签页保留）

## v1.5.3 — 2026-12-30
- Switcher no longer flashes 3 columns before settling to 4: the panel now fades in without the scale animation (which briefly narrowed it below 4-column width) and layout completes at final size before first display
- 切换器打开瞬间不再先 3 列后 4 列：面板改为只淡入不缩放（缩放期间宽度不足会少排一列），且显示前先按最终尺寸完成布局

## v1.5.2 — 2026-12-30
- Switcher commit is now instant: releasing the modifier hides the switcher list in the same frame (no animation), then the selected window is raised on the next runloop cycle so AX work can never delay the panel disappearing; mouse-click selection follows the same order
- 切换器确认改为即时：松开修饰键当帧隐藏切换列表（无动画），下一帧再激活选中窗口，AX 操作不再拖慢面板消失；鼠标点选同序

## v1.5.1 — 2026-12-30
- Switcher panel sizing fixed: width now accounts for card padding and grows with window count up to 4 columns, height grows by rows (previously 4 windows showed only 3, the 4th hidden on a second row); selecting an off-screen window auto-scrolls it into view; panel shows at most 3 rows, further rows are reached by switching (auto-scrolls to that row); scroll wheel now moves a full row at a time
- 切换器面板尺寸修复：宽度计入卡片内边距并随窗口数增长（最多 4 列），高度随行数增长（此前 4 个窗口只显示 3 个，第 4 个藏在第二行）；面板最多显示三行，更多行靠切换自动滚动定位；选中未显示的窗口自动滚动到可见位置；滚轮改为按行滚动

## v1.5.0 — 2026-12-30
Consolidated release rolling up the rapid v1.4.1–v1.4.14 iterations.

- Dock preview frames match each window's own size: every window gets a frame scaled to its real aspect ratio, the panel's total width/height adapt dynamically, and each window image is centered in its frame, never cropped
- Thumbnails follow DockDoor's approach: ScreenCaptureKit first, CGWindowListCreateImage fallback, so minimized/off-Space windows show their last frame instead of an icon
- Phantom/helper windows filtered like mature open-source switchers (DockDoor/AltTab): CGS Space lookup drops windows belonging to no Space, cross-process blank helpers and title-less entries are removed, enumeration filters aligned (layer 0, alpha, minimum size)
- Hover reliability: trailing-edge throttling so previews no longer randomly fail to appear; enumeration retries
- Preview suppression refined: click/control actions suppress until the mouse leaves and returns (1s expiry); right/middle-click suppression does not expire while the Dock context menu is open, so the preview never covers it
- Menu bar panel rebuilt on an owned NSStatusItem + custom panel (replacing SwiftUI MenuBarExtra): clicking an option closes it immediately, moving the mouse away closes it after 300ms, outside click/Esc also close, and the icon's frosted highlight now lights only while the panel is open
- Dock 预览边框按每个窗口自身大小规划（真实宽高比、面板总宽高动态分配、画面居中不裁切）；缩略图参考 DockDoor 双通道捕获，最小化/离屏窗口也有画面
- 幻影/辅助窗口按成熟开源切换器方案过滤（CGS Space 查询等），重复空白预览不再出现；悬停尾随节流，预览不再偶尔不出现
- 抑制规则完善：点击/操作后抑制 1 秒过期，右键菜单期间不自动过期、不遮挡菜单
- 菜单栏面板改为自有状态栏图标 + 自定义面板：点选项立刻消失、移开 300ms 消失、点外部/Esc 关闭，图标毛玻璃高亮仅在面板打开时亮起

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
