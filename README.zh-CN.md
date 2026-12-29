<p align="right"><strong>简体中文</strong> | <a href="README.md">English</a></p>

<p align="center"><img src="Velto/Resources/Assets.xcassets/AppIcon.appiconset/icon_256x256@1x.png" width="128" alt="Velto 图标"></p>

<h1 align="center">Velto</h1>

<p align="center">
  Dock 实时窗口预览 · ⌥Tab 全窗口切换 · 点击 Dock 图标最小化 / 还原
</p>

<p align="center">
  <a href="https://github.com/Kyushh0521/Velto/actions/workflows/build-macos.yml">
    <img src="https://github.com/Kyushh0521/Velto/actions/workflows/build-macos.yml/badge.svg" alt="Build (macOS)">
  </a>
  <img src="https://img.shields.io/badge/macOS-14%2B-blue" alt="macOS 14+">
  <img src="https://img.shields.io/badge/Swift-6-orange" alt="Swift 6">
  <img src="https://img.shields.io/badge/license-MIT-green" alt="MIT">
  <a href="https://github.com/Kyushh0521/Velto/releases/latest"><img src="https://img.shields.io/github/v/release/Kyushh0521/Velto" alt="最新版本"></a>
  <a href="https://github.com/Kyushh0521/Velto/releases"><img src="https://img.shields.io/github/downloads/Kyushh0521/Velto/total" alt="下载量"></a>
</p>

Velto 是一款 macOS 菜单栏工具，把 Windows 任务栏和 Alt+Tab 的窗口管理体验带到 Dock 上：悬停任意应用图标即可实时预览它的全部窗口，点击缩略图直达指定窗口；按住 ⌥Tab 可以在所有窗口之间快速切换。原有的「点击 Dock 图标最小化 / 还原窗口」行为也完整保留。

## 功能

### Dock 悬停实时预览
- 悬停运行中应用的 Dock 图标，弹出该应用全部窗口的实时缩略图（约 2 fps 刷新），包括已最小化和位于其他桌面的窗口（最小化/离屏窗口显示最后一帧画面）
- 每个窗口按自身宽高比规划边框，面板总宽高动态分配，画面在各自框内居中显示，永不裁切
- 点击缩略图切换到指定窗口（自动还原最小化、跨桌面跳转）；也可用方向键 + 回车，Esc 关闭
- 缩略图上悬停出现毛玻璃操作按钮：关闭窗口、最小化、全屏切换、退出应用
- 支持 Dock 在底部 / 左侧 / 右侧，面板自动贴合图标位置
- 点击 Dock 图标或预览操作按钮后抑制预览，移开再放回才显示（1 秒自动过期）；右键/中键抑制在 Dock 右键菜单打开期间不自动过期，预览不会遮挡菜单
- 幻影/辅助窗口（画中画外壳、媒体查看器、后台进程）会被过滤，不再出现重复或空白卡片

### ⌥Tab 窗口切换器
- ⌥Tab 打开全部窗口列表（含最小化、其他桌面、隐藏应用的窗口），继续按 Tab 或方向键循环，⇧ 反向，松开 ⌥ 确认，Esc 取消
- 窗口按名称排序（中文在前、英文在后）；打开期间每 0.5 秒同步列表，已关闭窗口自动消失，确认后面板立刻隐藏
- ⌥` 只切换当前应用的窗口

### 点击 Dock 图标最小化 / 还原
- 点击当前活跃应用的 Dock 图标：最小化其全部窗口（或隐藏应用）；再点一次一键全部还原
- 中键 Dock 图标打开新窗口；可设置全局快捷键一键最小化全部
- 排除应用名单（同时作用于点击收起与预览）、开机自启、GitHub 更新检查、诊断日志导出

## 快捷操作

| 操作 | 方式 |
| --- | --- |
| 预览某应用的窗口 | 悬停它的 Dock 图标 |
| 跳转到特定窗口 | 点击预览中的缩略图 |
| 全窗口循环切换 | 按住 ⌥ 点按 Tab 或方向键（⇧ 反向，松开 ⌥ 确认，Esc 取消） |
| 预览键盘导航 | 方向键 / Tab 选择，回车切换，Esc 关闭 |
| 只切当前应用的窗口 | ⌥` |
| 最小化 / 还原应用 | 点击它的 Dock 图标 |
| 新建窗口 | 中键点击它的 Dock 图标 |

## 设置

点击菜单栏图标打开快捷面板（总开关、最小化/隐藏模式、权限与更新提示、偏好设置、退出）：点击选项立刻消失，移开鼠标 300 毫秒后消失，图标高亮随之熄灭。完整设置包括：Dock 预览与 ⌥Tab 切换开关、点击最小化行为（最小化/隐藏）、中键操作、全部最小化快捷键、排除应用列表、预览/切换自定义（悬停延迟、缩略图大小与数量上限、刷新率、切换器修饰键、面板动画）、应用内语言（默认 English，可选中文）、登录时自动启动、权限重置重授权、诊断日志导出、更新检查。授权跨版本保留（固定签名标识），仅从 v1.3.3 之前的版本升级时需要重新授权一次。

## 权限

| 权限 | 用途 | 必需 |
| --- | --- | --- |
| 辅助功能 | 识别 Dock 图标点击与悬停、枚举和操作窗口、监听 ⌥Tab | 是 |
| 屏幕录制 | 生成窗口实时缩略图 | 否（未授权时预览降级为应用图标 + 标题，点击切换照常工作） |

Velto 不收集、不上传任何数据；窗口画面只在本机内存中用于显示缩略图。

## 安装

从 [Releases](https://github.com/Kyushh0521/Velto/releases) 下载最新 `.dmg`（或 `.zip`），打开后把 `Velto.app` 拖入「应用程序」即可。

> 构建产物未做 Apple 公证，首次打开若被 Gatekeeper 拦截：右键点击 App →「打开」，或在终端执行
> `xattr -dr com.apple.quarantine /Applications/Velto.app`

首次运行后，在「系统设置 → 隐私与安全性 → 辅助功能」中勾选 Velto；实时缩略图还需在「屏幕录制」中勾选 Velto（可在 Velto 设置页内一键跳转）。

## 常见问题

**悬停没有预览面板？**
确认已授予辅助功能权限，且设置里 Dock 预览已启用；预览只对正在运行且有窗口的应用显示。

**缩略图只有图标和标题？**
缺少屏幕录制权限。在「系统设置 → 隐私与安全性 → 屏幕录制」中勾选 Velto 后重新启动应用。

**⌥Tab 没反应？**
确认设置里切换器已启用、辅助功能权限已授予。注意是 ⌥Tab 不是 ⌘Tab，系统自带的应用切换器不受影响。

**如何更新？**
Velto 会检查 GitHub Releases 的新版本（见设置页），也可以从 [Releases](https://github.com/Kyushh0521/Velto/releases) 下载最新 `.dmg` 替换。

**如何卸载？**
从菜单栏图标退出 Velto，把 `Velto.app` 拖入废纸篓；如需彻底清理，再到系统设置里从辅助功能/屏幕录制列表中移除。

## 从源码构建

需要 macOS 14+ 与 Xcode 16（Swift 6）：

```bash
git clone https://github.com/Kyushh0521/Velto.git
cd Velto
open Velto.xcodeproj   # 选择 Velto scheme 运行
```

或命令行构建与测试：

```bash
xcodebuild -project Velto.xcodeproj -scheme Velto -configuration Release build
xcodebuild -project Velto.xcodeproj -scheme Velto -destination 'platform=macOS' test
```

每次推送到 `main`，GitHub Actions 都会在 macOS runner 上自动编译、运行单元测试并打包 `Velto.app` 产物。

## 更新日志

见 [CHANGELOG.md](CHANGELOG.md)。

## 致谢与许可

Velto 基于开源项目 [ClickAgain](https://github.com/qingtengCHINA/ClickAgain)（© QingTengStudio）衍生开发，Dock 预览与 ⌥Tab 切换功能为原创实现（仅使用 Apple 公开 API：Accessibility、ScreenCaptureKit、CGEventTap）。

本项目采用 [MIT 许可证](LICENSE)。
