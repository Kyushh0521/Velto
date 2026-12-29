// [INPUT]: 依赖 SwiftUI、AppKit、App/AppState、Core/ReleaseUpdater 与 StudioAttributionView
// [OUTPUT]: 提供精简克制的苹果风格菜单栏弹出面板 MenuBarPopoverView（总开关、双模式选择卡片、按需权限/更新横幅、支持作者 GitHub Star 入口与偏好设置/退出）
// [POS]: UI 模块的主交互入口，由 VeltoApp 的 MenuBarExtra 呈现
// [PROTOCOL]: Update this header on change, then check GEMINI.md

import AppKit
import SwiftUI

// ============================================================================
// 状态栏精简控制面板（高频操作前置，低频配置归入偏好设置）
// ============================================================================

struct MenuBarPopoverView: View {
    @Bindable var appState: AppState
    @Environment(\.openWindow) private var openWindow
    @State private var dismissTask: Task<Void, Never>?
    /// 面板自己的窗口引用：自动关闭只关它，避免误关刚打开的设置窗口。
    @State private var popoverWindow: NSWindow?

    var body: some View {
        VStack(spacing: 10) {
            heroHeaderCard

            if !appState.hasAccessibilityPermission {
                permissionNoticeCard
            }

            if shouldShowUpdateBanner {
                updateBannerCard
            }

            behaviorSelectorSection

            actionFooterCard
        }
        .padding(12)
        .frame(width: 288)
        .background(.regularMaterial)
        // 每次呈现都重新拿到面板真实所在的窗口，避免引用到已关闭的旧窗口。
        .background(PopoverWindowAccessor { window in
            if popoverWindow !== window {
                popoverWindow = window
                window.backgroundColor = .windowBackgroundColor
                window.isOpaque = true
            }
        })
        .onHover { hovering in
            if hovering {
                // 鼠标聚焦于菜单窗口：取消关闭，保持显示。
                dismissTask?.cancel()
                dismissTask = nil
            } else {
                // 鼠标移出：短暂宽限后直接消失（不淡出）。
                dismissTask?.cancel()
                dismissTask = Task {
                    try? await Task.sleep(for: .milliseconds(300))
                    guard !Task.isCancelled else { return }
                    closePopover()
                }
            }
        }
        .onAppear {
            appState.refreshPermissionStatus()
        }
        .onDisappear {
            dismissTask?.cancel()
            dismissTask = nil
        }
    }

    // ========================================================================
    // 1. 顶部品牌主卡：图标 + 名称 + 状态胶囊 + 总开关
    // ========================================================================

    private var heroHeaderCard: some View {
        HStack(spacing: 10) {
            Image(nsImage: NSApplication.shared.applicationIconImage)
                .resizable()
                .interpolation(.high)
                .frame(width: 34, height: 34)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                .shadow(color: .black.opacity(0.10), radius: 3, y: 1.5)

            VStack(alignment: .leading, spacing: 2.5) {
                HStack(spacing: 6) {
                    Text("Velto")
                        .font(.system(size: 14, weight: .semibold))
                    statusDotPill
                }

                StudioAttributionView(font: .system(size: 10.5))
            }

            Spacer(minLength: 4)

            Toggle("", isOn: $appState.isEnabled)
                .toggleStyle(.switch)
                .labelsHidden()
                .controlSize(.small)
                .accessibilityLabel("启用 Velto")
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 9.5)
        .background(cardBackground)
        .overlay(cardBorder)
    }

    private var statusDotPill: some View {
        let color: Color = switch appState.engineStatus {
        case .running: .green
        case .waitingForPermission: .orange
        case .stopped: .secondary
        case .failed: .red
        }

        return HStack(spacing: 3.5) {
            Circle()
                .fill(color)
                .frame(width: 5.5, height: 5.5)
            Text(appState.engineStatus.label)
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(color)
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 2)
        .background(color.opacity(0.12), in: Capsule())
    }

    // ========================================================================
    // 2. 辅助功能权限提醒卡片（仅缺失时呈现）
    // ========================================================================

    private var permissionNoticeCard: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 6) {
                Image(systemName: "hand.raised.fill")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(.orange)
                Text(L10n.t("Accessibility permission needed", "需要辅助功能权限"))
                    .font(.system(size: 12, weight: .semibold))
                Spacer()
                Button {
                    appState.refreshPermissionStatus()
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 10.5, weight: .medium))
                }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
                .help("刷新权限状态")
            }

            Text(L10n.t(
                "If the switch is already on after an update, the old grant no longer matches this build — reset and grant again.",
                "若更新后开关已开启仍警告，说明旧授权与新版本不匹配，重置后重新授权即可。"
            ))
                .font(.system(size: 11))
                .foregroundStyle(.secondary)

            Button {
                appState.requestAccessibilityPermission()
                closePopover()
            } label: {
                Text(L10n.t("Open System Settings", "前往系统设置授权"))
                    .font(.system(size: 11.5, weight: .medium))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 4.5)
            }
            .buttonStyle(.borderedProminent)
            .tint(.orange)
            .controlSize(.small)

            Button {
                appState.resetAccessibilityPermission()
                closePopover()
            } label: {
                Text(L10n.t("Reset permission & re-grant", "重置权限并重新授权"))
                    .font(.system(size: 11.5, weight: .medium))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 4.5)
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
        }
        .padding(10)
        .background(.orange.opacity(0.08), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .strokeBorder(.orange.opacity(0.24), lineWidth: 0.75)
        )
    }

    // ========================================================================
    // 3. 新版本横幅（仅存在可更新版本或正在下载/安装时呈现）
    // ========================================================================

    private var shouldShowUpdateBanner: Bool {
        switch appState.updateStatus {
        case .updateAvailable, .downloading, .installing:
            true
        default:
            false
        }
    }

    @ViewBuilder
    private var updateBannerCard: some View {
        switch appState.updateStatus {
        case .updateAvailable(let info):
            HStack(spacing: 9) {
                Image(systemName: "sparkles")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Color.accentColor)
                    .frame(width: 24, height: 24)
                    .background(Color.accentColor.opacity(0.12), in: Circle())

                VStack(alignment: .leading, spacing: 1.5) {
                    Text("发现新版本 \(info.tagName)")
                        .font(.system(size: 12, weight: .semibold))
                    Text(info.formattedSize.map { "安装包 \($0)" } ?? "GitHub Releases")
                        .font(.system(size: 10.5))
                        .foregroundStyle(.secondary)
                }

                Spacer(minLength: 4)

                Button("更新") {
                    appState.installAvailableUpdate()
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
            }
            .padding(10)
            .background(Color.accentColor.opacity(0.08), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .strokeBorder(Color.accentColor.opacity(0.22), lineWidth: 0.75)
            )

        case .downloading(let progress, let targetVersion):
            VStack(alignment: .leading, spacing: 5) {
                HStack {
                    Text("正在下载 \(targetVersion)")
                        .font(.system(size: 11.5, weight: .medium))
                    Spacer()
                    Text("\(Int((progress * 100).rounded()))%")
                        .font(.system(size: 10.5, weight: .medium).monospacedDigit())
                        .foregroundStyle(.secondary)
                }
                ProgressView(value: progress)
                    .progressViewStyle(.linear)
                    .tint(Color.accentColor)
            }
            .padding(10)
            .background(Color.accentColor.opacity(0.07), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .strokeBorder(Color.accentColor.opacity(0.20), lineWidth: 0.75)
            )

        case .installing(let targetVersion):
            HStack(spacing: 8) {
                ProgressView()
                    .controlSize(.small)
                Text("正在安装 \(targetVersion) 并准备重启…")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(.secondary)
                Spacer()
            }
            .padding(10)
            .background(cardBackground)
            .overlay(cardBorder)

        default:
            EmptyView()
        }
    }

    // ========================================================================
    // 4. 核心动作双模式选择器（最小化窗口 / 隐藏应用）
    // ========================================================================

    private var behaviorSelectorSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(L10n.t("When clicking a Dock icon again", "再次点击 Dock 图标时"))
                .font(.system(size: 10.5, weight: .medium))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 2)

            HStack(spacing: 8) {
                ModeOptionTile(
                    title: "最小化窗口",
                    caption: "原生缩放动画",
                    systemImage: "arrow.down.right.and.arrow.up.left",
                    isSelected: appState.behavior == .minimizeWindows
                ) {
                    appState.behavior = .minimizeWindows
                    closePopover()
                }

                ModeOptionTile(
                    title: "隐藏应用",
                    caption: "无额外缩略图",
                    systemImage: "eye.slash",
                    isSelected: appState.behavior == .hideApplication
                ) {
                    appState.behavior = .hideApplication
                    closePopover()
                }
            }
        }
    }

    // ========================================================================
    // 5. 底部精简操作区（支持作者 · 偏好设置 · 退出应用）
    // ========================================================================

    private var actionFooterCard: some View {
        VStack(spacing: 2) {
            PopoverMenuRow(
                title: "支持作者",
                systemImage: "star.fill",
                trailingHint: "点个 Star ↗",
                style: .support
            ) {
                appState.openGitHubRepository()
                closePopover()
            }
            .help("前往 GitHub 仓库为 Velto 点亮 Star")

            Divider()
                .opacity(0.35)
                .padding(.horizontal, 8)
                .padding(.vertical, 2)

            PopoverMenuRow(
                title: "偏好设置…",
                systemImage: "slider.horizontal.3",
                trailingHint: "⌘,"
            ) {
                openSettingsWindow()
            }
            .keyboardShortcut(",", modifiers: .command)

            PopoverMenuRow(
                title: "退出应用",
                systemImage: "power",
                trailingHint: "⌘Q",
                style: .destructive
            ) {
                NSApplication.shared.terminate(nil)
            }
            .keyboardShortcut("q", modifiers: .command)
        }
        .padding(4)
        .background(cardBackground)
        .overlay(cardBorder)
    }

    // ========================================================================
    // 视觉表面样式与辅助
    // ========================================================================

    private var cardBackground: some View {
        RoundedRectangle(cornerRadius: 11, style: .continuous)
            .fill(Color.primary.opacity(0.042))
    }

    private var cardBorder: some View {
        RoundedRectangle(cornerRadius: 11, style: .continuous)
            .strokeBorder(Color.primary.opacity(0.075), lineWidth: 0.75)
    }

    private func openSettingsWindow() {
        openWindow(id: VeltoApp.settingsWindowID)
        NSApplication.shared.activate(ignoringOtherApps: true)
        closePopover()
    }

    /// 点击选项后立即关闭面板（总开关/刷新/更新进度除外，保留状态反馈）；
    /// 鼠标移开不聚焦时由 onHover 在 300ms 后调用同一关闭路径。
    /// 直接关面板窗口（v1.4.7 已验证有效）；不要模拟点击状态栏按钮——
    /// performClick 会让 SwiftUI 重新呈现面板，导致面板不消失（v1.4.9 回归）。
    /// 关窗后手动清除状态栏图标高亮，避免残留毛玻璃背景。
    private func closePopover() {
        dismissTask?.cancel()
        dismissTask = nil
        let window = (popoverWindow?.isVisible == true) ? popoverWindow : Self.findPopoverWindow()
        window?.close()
        let button = Self.statusItemButton()
        button?.isHighlighted = false
        DispatchQueue.main.async {
            button?.isHighlighted = false
        }
    }

    /// 兜底定位当前可见的面板窗口：宽度与面板一致、非状态栏窗口、非设置窗口。
    private static func findPopoverWindow() -> NSWindow? {
        NSApp.windows.first { window in
            window.isVisible
                && !String(describing: type(of: window)).contains("StatusBar")
                && abs(window.frame.width - 288) < 2
        }
    }

    private static func statusItemButton() -> NSStatusBarButton? {
        for window in NSApp.windows
        where String(describing: type(of: window)).contains("StatusBar") {
            if let button = findStatusButton(in: window.contentView) {
                return button
            }
        }
        return nil
    }

    private static func findStatusButton(in view: NSView?) -> NSStatusBarButton? {
        guard let view else { return nil }
        if let button = view as? NSStatusBarButton { return button }
        for subview in view.subviews {
            if let button = findStatusButton(in: subview) { return button }
        }
        return nil
    }
}

// ============================================================================
// 面板窗口定位：把 SwiftUI 内容实际所在的 NSWindow 回报出来
// ============================================================================

private struct PopoverWindowAccessor: NSViewRepresentable {
    let onWindow: (NSWindow) -> Void

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        DispatchQueue.main.async { [weak view] in
            if let window = view?.window { onWindow(window) }
        }
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        DispatchQueue.main.async { [weak nsView] in
            if let window = nsView?.window { onWindow(window) }
        }
    }
}

// ============================================================================
// 双模式视觉选择卡片
// ============================================================================

private struct ModeOptionTile: View {
    let title: String
    let caption: String
    let systemImage: String
    let isSelected: Bool
    let action: () -> Void

    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 5.5) {
                HStack {
                    Image(systemName: systemImage)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(isSelected ? Color.accentColor : .secondary)
                    Spacer()
                    if isSelected {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 12.5))
                            .foregroundStyle(Color.accentColor)
                    }
                }

                VStack(alignment: .leading, spacing: 1.5) {
                    Text(title)
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(.primary)
                    Text(caption)
                        .font(.system(size: 10.5))
                        .foregroundStyle(.secondary)
                }
            }
            .padding(9.5)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 10.5, style: .continuous)
                    .fill(
                        isSelected
                            ? Color.accentColor.opacity(0.10)
                            : Color.primary.opacity(isHovering ? 0.065 : 0.038)
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10.5, style: .continuous)
                    .strokeBorder(
                        isSelected ? Color.accentColor.opacity(0.38) : Color.primary.opacity(0.075),
                        lineWidth: isSelected ? 1.1 : 0.75
                    )
            )
            .contentShape(RoundedRectangle(cornerRadius: 10.5, style: .continuous))
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            isHovering = hovering
        }
    }
}

// ============================================================================
// 精简底部菜单操作行
// ============================================================================

private struct PopoverMenuRow: View {
    enum RowStyle {
        case standard
        case support
        case destructive
    }

    let title: String
    let systemImage: String
    var trailingHint: String? = nil
    var style: RowStyle = .standard
    let action: () -> Void

    @State private var isHovering = false

    private var iconColor: Color {
        switch style {
        case .standard:
            .secondary
        case .support:
            .orange
        case .destructive:
            isHovering ? .red : .secondary
        }
    }

    private var titleColor: Color {
        switch style {
        case .standard, .support:
            .primary
        case .destructive:
            isHovering ? .red : .primary
        }
    }

    private var hoverBackground: Color {
        guard isHovering else { return .clear }
        switch style {
        case .standard:
            return Color.primary.opacity(0.07)
        case .support:
            return Color.orange.opacity(0.11)
        case .destructive:
            return Color.red.opacity(0.10)
        }
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: systemImage)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(iconColor)
                    .frame(width: 18, alignment: .center)

                Text(title)
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(titleColor)

                Spacer()

                if let trailingHint {
                    Text(trailingHint)
                        .font(.system(size: 10.5, weight: style == .support ? .medium : .regular))
                        .foregroundStyle(style == .support ? Color.orange.opacity(0.9) : Color.secondary.opacity(0.75))
                }
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 6.5)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(hoverBackground)
            )
            .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            isHovering = hovering
        }
    }
}
