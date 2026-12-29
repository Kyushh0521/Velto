<p align="right"><strong>简体中文</strong> | <a href="README.en.md">English</a></p>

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
</p>

Velto 是一款 macOS 菜单栏工具，把 Windows 任务栏和 Alt+Tab 的窗口管理体验带到 Dock 上：悬停任意应用图标即可实时预览它的全部窗口，点击缩略图直达指定窗口；按住 ⌥Tab 可以在所有窗口之间快速切换。原有的「点击 Dock 图标最小化 / 还原窗口」行为也完整保留。

## 功能

### Dock 悬停实时预览
- 悬停运行中应用的 Dock 图标，弹出该应用全部窗口的实时缩略图（约 2 fps 刷新），包括已最小化和位于其他桌面的窗口
- 点击缩略图切换到指定窗口（自动还原最小化、跨桌面跳转）
- 缩略图上悬停可直接：关闭窗口、最小化、全屏切换、退出应用
- 支持 Dock 在底部 / 左侧 / 右侧，面板自动贴合图标位置

### ⌥Tab 窗口切换器
- ⌥Tab 打开全部窗口列表，继续按 Tab 循环，⇧ 反向，松开 ⌥ 确认，Esc 取消
- 直接打字按应用名 / 窗口标题搜索过滤
- ⌥` 只切换当前应用的窗口

### 点击 Dock 图标最小化 / 还原
- 点击当前活跃应用的 Dock 图标：最小化其全部窗口（或隐藏应用）；再点一次一键全部还原
- 中键 Dock 图标打开新窗口；可设置全局快捷键一键最小化全部
- 排除应用名单、开机自启、菜单栏图标样式、GitHub 更新检查

## 权限

| 权限 | 用途 | 必需 |
| --- | --- | --- |
| 辅助功能 | 识别 Dock 图标点击与悬停、枚举和操作窗口、监听 ⌥Tab | 是 |
| 屏幕录制 | 生成窗口实时缩略图 | 否（未授权时预览降级为应用图标 + 标题，点击切换照常工作） |

Velto 不收集、不上传任何数据；窗口画面只在本机内存中用于显示缩略图。

## 安装

在 [Actions](https://github.com/Kyushh0521/Velto/actions) 最新一次构建中下载 `Velto-macos` 产物，解压得到 `Velto.app`，拖入「应用程序」即可。

> 构建产物未做 Apple 公证，首次打开若被 Gatekeeper 拦截：右键点击 App →「打开」，或在终端执行
> `xattr -dr com.apple.quarantine /Applications/Velto.app`

首次运行后，在「系统设置 → 隐私与安全性 → 辅助功能」中勾选 Velto；实时缩略图还需在「屏幕录制」中勾选 Velto（可在 Velto 设置页内一键跳转）。

## 从源码构建

需要 macOS 14+ 与 Xcode 16（Swift 6）：

```bash
git clone https://github.com/Kyushh0521/Velto.git
cd Velto
open ClickAgain.xcodeproj   # 选择 ClickAgain scheme 运行
```

或命令行构建与测试：

```bash
xcodebuild -project ClickAgain.xcodeproj -scheme ClickAgain -configuration Release build
xcodebuild -project ClickAgain.xcodeproj -scheme ClickAgain -destination 'platform=macOS' test
```

每次推送到 `main`，GitHub Actions 都会在 macOS runner 上自动编译、运行单元测试并打包 `Velto.app` 产物。

## 致谢与许可

Velto 基于开源项目 [ClickAgain](https://github.com/qingtengCHINA/ClickAgain)（© QingTengStudio）衍生开发，Dock 预览与 ⌥Tab 切换功能为原创实现（仅使用 Apple 公开 API：Accessibility、ScreenCaptureKit、CGEventTap）。

本项目采用 [MIT 许可证](LICENSE)。
