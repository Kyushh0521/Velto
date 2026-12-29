// [INPUT]: 依赖 SwiftUI、AppKit、App/AppState 与 Core/Localization
// [OUTPUT]: 提供首次启动引导 OnboardingView（权限说明与快捷键介绍）
// [POS]: UI 模块的引导视图，由 AppState 在首次启动时以独立窗口呈现
// [PROTOCOL]: Update this header on change, then check GEMINI.md

import AppKit
import SwiftUI

struct OnboardingView: View {
    @Bindable var appState: AppState
    var onFinish: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 12) {
                Image(nsImage: NSApplication.shared.applicationIconImage)
                    .resizable()
                    .frame(width: 56, height: 56)
                VStack(alignment: .leading, spacing: 2) {
                    Text(L10n.t("Welcome to Velto", "欢迎使用 Velto"))
                        .font(.title2.weight(.bold))
                    Text(L10n.t(
                        "Click a Dock icon to minimize/restore, hover for live previews, ⌥Tab to switch windows.",
                        "点击 Dock 图标最小化/还原，悬停实时预览，⌥Tab 切换窗口。"
                    ))
                    .font(.callout)
                    .foregroundStyle(.secondary)
                }
            }

            stepRow(
                number: 1,
                title: L10n.t("Allow Accessibility (required)", "允许辅助功能（必需）"),
                detail: L10n.t(
                    "Velto needs it to detect Dock clicks and move windows.",
                    "检测 Dock 点击与操作窗口都需要它。"
                ),
                granted: appState.hasAccessibilityPermission,
                actionTitle: L10n.t("Open Settings", "打开系统设置"),
                action: { appState.requestAccessibilityPermission() }
            )

            stepRow(
                number: 2,
                title: L10n.t("Allow Screen Recording (live previews)", "允许屏幕录制（实时预览）"),
                detail: L10n.t(
                    "Without it, previews show app icons and titles only.",
                    "未授权时预览只显示应用图标与标题。"
                ),
                granted: appState.hasScreenCapturePermission,
                actionTitle: L10n.t("Request", "请求授权"),
                action: { appState.requestScreenCapturePermission() }
            )

            VStack(alignment: .leading, spacing: 4) {
                Text(L10n.t("Quick tips", "小提示"))
                    .font(.headline)
                Text(L10n.t(
                    "• Hover a running app's Dock icon to preview its windows; ← → + Return picks one.\n• Hold ⌥ and tap Tab to cycle all windows; type to search.\n• Everything is customizable in Settings (menu bar icon).",
                    "• 悬停运行中应用的 Dock 图标预览窗口，← → + 回车选择。\n• 按住 ⌥ 点按 Tab 循环全部窗口，输入文字可搜索。\n• 全部选项可在设置中自定义（菜单栏图标）。"
                ))
                .font(.callout)
                .foregroundStyle(.secondary)
            }

            HStack {
                Button(L10n.t("Refresh status", "刷新状态")) {
                    appState.refreshPermissionStatus()
                }
                Spacer()
                Button(L10n.t("Get Started", "开始使用")) {
                    onFinish()
                }
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(24)
        .frame(width: 480)
        .onAppear { appState.refreshPermissionStatus() }
    }

    @ViewBuilder
    private func stepRow(
        number: Int,
        title: String,
        detail: String,
        granted: Bool,
        actionTitle: String,
        action: @escaping () -> Void
    ) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: granted ? "checkmark.circle.fill" : "\(number).circle")
                .foregroundStyle(granted ? .green : .secondary)
                .font(.title3)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline)
                Text(detail)
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            if !granted {
                Button(actionTitle, action: action)
            }
        }
    }
}
