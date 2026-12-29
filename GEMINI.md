# Velto - macOS 菜单栏窗口工具：点击 Dock 图标最小化/还原、悬停实时预览、⌥Tab 全窗口切换

Swift 6.0 + SwiftUI + AppKit + ApplicationServices (AXUIElement) + CoreGraphics (CGEventTap) + ScreenCaptureKit + ServiceManagement (SMAppService) + XcodeGen

<directory>
Velto/ - macOS 应用主源码与资源（子模块：App、Core、Storage、UI 与 Resources）
VeltoTests/ - 基于 Swift Testing 的单元测试套件
scripts/ - 离线构建、图标生成、Retina DMG 背景渲染与安装包打包脚本
.github/workflows/ - build-macos.yml（推送自动构建+测试+打包产物）、release.yml（v* 标签自动发布 Release）
</directory>

<config>
project.yml - XcodeGen 工程描述文件，定义 Velto 应用与 VeltoTests 测试目标
README.md - 英文版开源主页说明文档（默认展示，右上角可切换简体中文）
README.zh-CN.md - 简体中文版开源说明文档
LICENSE - MIT 开源协议（QingTengStudio）
NOTICE - 第三方开源版权与归属声明（包含 Status Trio Copyright 2026 lingyired）
THIRD_PARTY_LICENSES/StatusTrio-Apache-2.0.txt - Status Trio 所采用的 Apache License 2.0 完整协议原文
Velto/Resources/Info.plist - 应用元数据，启用 LSUIElement 菜单栏模式并声明辅助功能与屏幕录制说明
Velto/Resources/Velto.entitlements - 应用权限配置，关闭 App Sandbox 以支持全局 CGEventTap 与跨进程 AXUIElement
</config>

Velto 基于开源项目 ClickAgain（qingtengCHINA/ClickAgain，MIT）衍生，Dock 实时预览与 ⌥Tab 切换为原创实现。

[PROTOCOL]: Update this header on change, then check GEMINI.md
