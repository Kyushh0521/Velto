// [INPUT]: 依赖 SwiftUI、AppKit (NSOpenPanel)、UniformTypeIdentifiers、App/AppState、MenuBarIconPickerSection、StatusBadgeView 与 StudioAttributionView
// [OUTPUT]: 提供完整的原生 macOS 偏好设置、权限引导与关于窗口 SettingsView（含中键新开窗口、状态栏图标画廊、全部最小化快捷键、实时更新、开源致谢与灵感提供）
// [POS]: UI 模块的深度配置视图，承载所有偏好开关、排除应用列表、辅助功能权限诊断、在线更新与开源致谢
// [PROTOCOL]: Update this header on change, then check GEMINI.md

import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct SettingsView: View {
    private enum SettingsTab: Hashable {
        case general
        case exclusions
        case permissions
        case about
    }

    @Bindable var appState: AppState
    @State private var selectedTab: SettingsTab = .general
    @State private var runningApps: [ExcludedAppEntry] = []

    var body: some View {
        TabView(selection: $selectedTab) {
            generalTab
                .tag(SettingsTab.general)
                .tabItem {
                    Label(L10n.t("General", "通用"), systemImage: "slider.horizontal.3")
                }

            exclusionsTab
                .tag(SettingsTab.exclusions)
                .tabItem {
                    Label(L10n.t("Excluded Apps", "排除应用"), systemImage: "nosign")
                }

            permissionsTab
                .tag(SettingsTab.permissions)
                .tabItem {
                    Label(L10n.t("Permissions", "权限与状态"), systemImage: "lock.shield")
                }

            aboutTab
                .tag(SettingsTab.about)
                .tabItem {
                    Label(L10n.t("About", "关于"), systemImage: "info.circle")
                }
        }
        .padding(18)
        .frame(width: 520, height: 500)
        .onAppear {
            appState.refreshPermissionStatus()
            runningApps = appState.runningRegularApps()
            if !appState.hasAccessibilityPermission {
                selectedTab = .permissions
            }
        }
    }

    // ========================================================================
    // 标签 1：通用与行为模式（含中键新开窗口、状态栏图标切换与全部最小化）
    // ========================================================================

    private var generalTab: some View {
        Form {
            Section {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(L10n.t("Click Dock icon again to minimize", "启用 Dock 再次点击收起"))
                            .font(.body)
                        Text(L10n.t("When an app is frontmost, clicking its Dock icon again minimizes or hides it", "当应用处于前台且有可见窗口时，再次点击其 Dock 图标即可收起"))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Toggle("", isOn: $appState.isEnabled)
                        .labelsHidden()
                        .toggleStyle(.switch)
                }

                Picker(L10n.t("Behavior", "触发方式"), selection: $appState.behavior) {
                    ForEach(MinimizeBehavior.allCases) { mode in
                        Text(mode.title)
                            .tag(mode)
                    }
                }
                .pickerStyle(.radioGroup)

                Text(appState.behavior.subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)

                if appState.behavior == .minimizeWindows {
                    Toggle(isOn: $appState.fallbackToHideWhenUnminimizable) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(L10n.t("Fall back to hiding when minimize is unsupported", "不支持最小化时自动回退为隐藏"))
                            Text(L10n.t("For apps without a standard minimize button", "兼容无标准最小化按钮的应用或自定义面板窗口"))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            } header: {
                Text(L10n.t("Window Behavior", "窗口行为"))
            }

            Section {
                Toggle(isOn: $appState.middleClickNewWindowEnabled) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(L10n.t("Middle-click Dock icon for new window", "鼠标中键点击 Dock 图标新开窗口"))
                        Text(L10n.t("Middle-click Finder, Safari, Chrome, Edge etc. to open a new window", "中键点击访达、Safari、Chrome、Edge 等应用图标时自动新建窗口；未运行的应用将直接启动"))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            } header: {
                Text(L10n.t("Middle Click", "中键快捷操作"))
            }

            Section {
                Toggle(isOn: $appState.dockPreviewEnabled) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(L10n.t("Live window previews on Dock hover", "悬停 Dock 图标显示实时窗口预览"))
                        Text(L10n.t("Hover a running app to preview all its windows (including minimized and other desktops). Click a thumbnail to jump to that window; hover for close/minimize/full-screen/quit. Arrow keys + Return also work.", "悬停运行中应用的图标，预览其全部窗口（含最小化与其它桌面），点击任意缩略图直接切换到该窗口；悬停缩略图可关闭、最小化、全屏或退出；也可用方向键+回车选择"))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                Toggle(isOn: $appState.altTabSwitcherEnabled) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(appState.previewCustomization.switcherModifier.symbol)Tab 全窗口切换")
                        Text("按住 \(appState.previewCustomization.switcherModifier.symbol) 点按 Tab 在全部窗口间循环（⇧ 反向），松开确认，Esc 取消，输入文字可搜索；\(appState.previewCustomization.switcherModifier.symbol)` 只切换当前应用的窗口")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                if appState.dockPreviewEnabled || appState.altTabSwitcherEnabled {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text(L10n.t("Hover delay", "悬停延迟"))
                            Slider(
                                value: Binding(
                                    get: { Double(appState.previewCustomization.hoverDelayMs) },
                                    set: { appState.previewCustomization.hoverDelayMs = Int($0) }
                                ),
                                in: 0...1000,
                                step: 50
                            )
                            Text("\(appState.previewCustomization.hoverDelayMs) ms")
                                .monospacedDigit()
                                .foregroundStyle(.secondary)
                                .frame(width: 64, alignment: .trailing)
                        }

                        Picker(L10n.t("Thumbnail size", "缩略图大小"), selection: $appState.previewCustomization.thumbnailSize) {
                            ForEach(ThumbnailSize.allCases) { size in
                                Text(size.label).tag(size)
                            }
                        }

                        Stepper(
                            value: $appState.previewCustomization.maxThumbnails,
                            in: 0...24
                        ) {
                            HStack {
                                Text(L10n.t("Max thumbnails", "最多显示缩略图"))
                                Spacer()
                                Text(appState.previewCustomization.maxThumbnails == 0
                                    ? L10n.t("Unlimited", "不限制")
                                    : L10n.t("\(appState.previewCustomization.maxThumbnails)", "\(appState.previewCustomization.maxThumbnails) 个"))
                                    .foregroundStyle(.secondary)
                            }
                        }

                        Picker(L10n.t("Preview refresh rate", "预览刷新率"), selection: $appState.previewCustomization.refreshRate) {
                            ForEach(PreviewRefreshRate.allCases) { rate in
                                Text(rate.label).tag(rate)
                            }
                        }

                        Picker(L10n.t("Switcher shortcut", "切换器快捷键"), selection: $appState.previewCustomization.switcherModifier) {
                            ForEach(SwitcherModifier.allCases) { modifier in
                                Text("\(modifier.label) + Tab").tag(modifier)
                            }
                        }

                        Toggle(isOn: $appState.previewCustomization.switcherGroupByApp) {
                            Text(L10n.t("Group switcher windows by app", "切换器按应用分组"))
                        }

                        Toggle(isOn: $appState.previewCustomization.panelAnimationEnabled) {
                            Text(L10n.t("Panel fade & scale animation", "面板淡入缩放动画"))
                        }

                        if appState.previewCustomization.switcherModifier == .command {
                            Text(L10n.t("Note: ⌘Tab conflicts with the system app switcher; Velto will intercept it.", "注意：⌘Tab 与系统应用切换冲突，Velto 会拦截它；系统切换器将不可用。"))
                                .font(.caption)
                                .foregroundStyle(.orange)
                        }
                    }
                }

                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(L10n.t("Screen Recording", "屏幕录制权限"))
                        Text(appState.hasScreenCapturePermission
                            ? L10n.t("Granted — live previews on", "已授权，预览显示实时画面")
                            : L10n.t("Without it, previews show icons and titles only", "未授权时预览只显示应用图标与标题，仍可点击切换窗口"))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    if appState.hasScreenCapturePermission {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundStyle(.green)
                    } else {
                        Button(L10n.t("Request", "请求授权")) {
                            appState.requestScreenCapturePermission()
                        }
                        Button(L10n.t("Open Settings", "打开系统设置")) {
                            appState.openScreenCaptureSettings()
                        }
                    }
                }
            } header: {
                Text(L10n.t("Window Previews & Switcher", "窗口预览与切换"))
            }

            MenuBarIconPickerSection(appState: appState)

            Section {
                Toggle(isOn: $appState.minimizeAllHotkeyEnabled) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(L10n.t("Enable Minimize All shortcut", "启用“全部最小化”快捷键"))
                        Text(L10n.t("Minimizes all visible windows, skipping full-screen and excluded apps", "按下快捷键将最小化所有应用的可见窗口，跳过全屏窗口与排除名单中的应用"))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                if appState.minimizeAllHotkeyEnabled {
                    Picker(L10n.t("Shortcut", "快捷键"), selection: $appState.minimizeAllHotkeyPreset) {
                        ForEach(GlobalHotkeyPreset.allCases) { preset in
                            Text(preset.displaySymbol).tag(preset)
                        }
                    }

                    Text("快捷键受 Velto 主开关与辅助功能权限共同控制，无需额外系统权限；最小化后的窗口可在下次点击其 Dock 图标时一键全部还原。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            } header: {
                Text(L10n.t("Minimize All", "全部最小化"))
            }

            Section {
                Picker(L10n.t("Language", "语言"), selection: $appState.language) {
                    ForEach(AppLanguage.allCases) { language in
                        Text(language.label).tag(language)
                    }
                }
            } header: {
                Text(L10n.t("Language", "语言"))
            }

            Section {
                Toggle(isOn: Binding(
                    get: { appState.launchAtLoginEnabled },
                    set: { appState.setLaunchAtLogin($0) }
                )) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(L10n.t("Launch at login", "登录 macOS 时自动启动"))
                        Text(appState.launchAtLoginHint)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                Button(L10n.t("Export Diagnostics Log…", "导出诊断日志…")) {
                    appState.exportDiagnostics()
                }
            } header: {
                Text(L10n.t("System", "系统集成"))
            }
        }
        .formStyle(.grouped)
    }

    // ========================================================================
    // 标签 2：排除应用名单
    // ========================================================================

    private var exclusionsTab: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("列表中的应用在点击其 Dock 图标时将保持 macOS 原生行为，不会被自动最小化或隐藏。")
                .font(.caption)
                .foregroundStyle(.secondary)

            if appState.excludedApps.isEmpty {
                ContentUnavailableView(
                    "暂无排除应用",
                    systemImage: "checkmark.circle",
                    description: Text("所有常规应用均可使用再次点击 Dock 图标收起功能")
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                List {
                    ForEach(appState.excludedApps) { entry in
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(entry.displayName)
                                    .font(.body)
                                Text(entry.bundleIdentifier)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Button(role: .destructive) {
                                appState.removeExcludedApp(bundleIdentifier: entry.bundleIdentifier)
                                runningApps = appState.runningRegularApps()
                            } label: {
                                Image(systemName: "trash")
                            }
                            .buttonStyle(.borderless)
                            .help("移除排除")
                        }
                        .padding(.vertical, 2)
                    }
                }
                .listStyle(.inset(alternatesRowBackgrounds: true))
                .clipShape(RoundedRectangle(cornerRadius: 8))
            }

            HStack {
                Menu("从正在运行的应用添加") {
                    if runningApps.isEmpty {
                        Text("没有可添加的运行中应用")
                    } else {
                        ForEach(runningApps) { app in
                            Button(app.displayName) {
                                appState.addExcludedApp(
                                    bundleIdentifier: app.bundleIdentifier,
                                    displayName: app.displayName
                                )
                                runningApps = appState.runningRegularApps()
                            }
                        }
                    }
                }
                .onHover { _ in
                    runningApps = appState.runningRegularApps()
                }

                Button("从应用程序选择…") {
                    pickApplicationBundle()
                }

                Spacer()
            }
        }
    }

    // ========================================================================
    // 标签 3：权限向导与运行诊断
    // ========================================================================

    private var permissionsTab: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("辅助功能权限")
                        .font(.headline)
                    Text(
                        appState.hasAccessibilityPermission
                            ? "已授权，Velto 正在正常监听 Dock 图标点击。"
                            : "尚未授权，请按以下步骤启用权限，无需重启应用。"
                    )
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }
                Spacer()
                StatusBadgeView(status: appState.engineStatus)
            }
            .padding(14)
            .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 10))

            VStack(alignment: .leading, spacing: 10) {
                stepRow(
                    number: "1",
                    title: "打开“系统设置 → 隐私与安全性 → 辅助功能”",
                    detail: "点击下方按钮可直接跳转至辅助功能授权列表。"
                )
                stepRow(
                    number: "2",
                    title: "勾选开启 Velto",
                    detail: "若列表中尚未出现 Velto，可点击左下角“+”手动添加应用。"
                )
                stepRow(
                    number: "3",
                    title: "自动生效",
                    detail: "授权完成后状态会自动变为“运行中”，点击任意前台应用的 Dock 图标即可体验。"
                )
            }

            if let lastAction = appState.lastAction {
                HStack(spacing: 8) {
                    Image(systemName: "clock")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text("最近操作：\(actionSummaryText(for: lastAction))")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                    Spacer()
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(.quaternary.opacity(0.35), in: RoundedRectangle(cornerRadius: 8))
            }

            Spacer()

            HStack {
                Button("请求并打开系统设置") {
                    appState.requestAccessibilityPermission()
                }
                .buttonStyle(.borderedProminent)

                Button("重新检测权限") {
                    appState.refreshPermissionStatus()
                }
                .buttonStyle(.bordered)

                Spacer()
            }
        }
    }

    // ========================================================================
    // 标签 4：软件介绍、实时更新与开源致谢
    // ========================================================================

    private var aboutTab: some View {
        ScrollView {
            VStack(spacing: 12) {
                Image(nsImage: NSApplication.shared.applicationIconImage)
                    .resizable()
                    .interpolation(.high)
                    .frame(width: 60, height: 60)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .shadow(color: .black.opacity(0.10), radius: 5, y: 2.5)
                    .padding(.top, 4)

                VStack(spacing: 3) {
                    Text("Velto")
                        .font(.title3.weight(.semibold))
                    Text("当前版本 v\(appVersionText)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Text("再次点击程序坞（Dock）中已激活应用的图标，即可自动最小化窗口或隐藏到后台，亦支持鼠标中键快速新开窗口。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 20)

                HStack(spacing: 12) {
                    StudioAttributionView(font: .caption)

                    Button {
                        appState.openGitHubRepository()
                    } label: {
                        Label("GitHub 点个 Star", systemImage: "star.fill")
                            .font(.caption.weight(.medium))
                    }
                    .buttonStyle(.bordered)
                    .tint(.orange)
                    .controlSize(.small)
                }

                aboutUpdateCard

                openSourceAttributionCard
            }
            .padding(.horizontal, 12)
            .padding(.bottom, 8)
            .frame(maxWidth: .infinity)
        }
    }

    private var openSourceAttributionCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "heart.text.square.fill")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.pink)
                Text("开源致谢")
                    .font(.caption.weight(.semibold))
                Spacer()
            }

            HStack(alignment: .center, spacing: 10) {
                VStack(alignment: .leading, spacing: 2.5) {
                    HStack(spacing: 6) {
                        Text("Status Trio")
                            .font(.caption.weight(.semibold))
                        Text("Apache-2.0")
                            .font(.system(size: 9.5, weight: .medium))
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1.5)
                            .background(.quaternary.opacity(0.8), in: Capsule())
                    }

                    Text("Copyright 2026 lingyired · iPhone Duo 融合状态栏图标与多样式几何设计改编自 lingyired/status-trio。")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 6)

                Button {
                    appState.openStatusTrioRepository()
                } label: {
                    Text("访问项目 ↗")
                        .font(.caption2.weight(.medium))
                }
                .buttonStyle(.bordered)
                .controlSize(.mini)
            }

            Divider()
                .opacity(0.4)

            HStack(alignment: .center, spacing: 10) {
                VStack(alignment: .leading, spacing: 2.5) {
                    HStack(spacing: 6) {
                        Text("Panstanic")
                            .font(.caption.weight(.semibold))
                        Text("灵感提供")
                            .font(.system(size: 9.5, weight: .medium))
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1.5)
                            .background(.quaternary.opacity(0.8), in: Capsule())
                    }

                    Text("产品体验细节与创意灵感来源。")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }

                Spacer(minLength: 6)

                Button {
                    appState.openInspirationWebsite()
                } label: {
                    Text("访问网站 ↗")
                        .font(.caption2.weight(.medium))
                }
                .buttonStyle(.bordered)
                .controlSize(.mini)
            }
        }
        .padding(12)
        .background(.quaternary.opacity(0.45), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    @ViewBuilder
    private var aboutUpdateCard: some View {
        VStack(spacing: 8) {
            switch appState.updateStatus {
            case .idle:
                HStack {
                    Text("实时连接 GitHub Releases 检查最新版本")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button("检查更新") {
                        appState.checkForUpdates()
                    }
                    .controlSize(.small)
                }

            case .checking:
                HStack(spacing: 8) {
                    ProgressView()
                        .controlSize(.small)
                    Text("正在查询 GitHub 最新 Release…")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                }

            case .upToDate(let latestVersion, _):
                HStack {
                    Label("已是最新版本（\(latestVersion)）", systemImage: "checkmark.circle.fill")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.green)
                    Spacer()
                    Button("重新检查") {
                        appState.checkForUpdates()
                    }
                    .controlSize(.small)
                }

            case .updateAvailable(let info):
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Label("发现新版本 \(info.tagName)", systemImage: "sparkles")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Color.accentColor)
                        Spacer()
                        Button("查看说明") {
                            appState.openReleasePage()
                        }
                        .buttonStyle(.link)
                        .font(.caption)
                        Button("一键更新") {
                            appState.installAvailableUpdate()
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)
                    }
                    if !info.releaseNotes.isEmpty {
                        Text(info.releaseNotes)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                    }
                }

            case .downloading(let progress, let targetVersion):
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("正在下载 \(targetVersion)…")
                            .font(.caption.weight(.medium))
                        Spacer()
                        Text("\(Int((progress * 100).rounded()))%")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                    ProgressView(value: progress)
                        .progressViewStyle(.linear)
                }

            case .installing(let targetVersion):
                HStack(spacing: 8) {
                    ProgressView()
                        .controlSize(.small)
                    Text("正在校验并安装 \(targetVersion)，完成后将自动重启…")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                }

            case .failed(let message):
                HStack(spacing: 8) {
                    Text(message)
                        .font(.caption)
                        .foregroundStyle(.red)
                        .lineLimit(2)
                    Spacer()
                    Button("重试") {
                        appState.checkForUpdates()
                    }
                    .controlSize(.small)
                }
            }
        }
        .padding(12)
        .background(.quaternary.opacity(0.45), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    private var appVersionText: String {
        let shortVersion = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0.0"
        let buildNumber = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "6"
        return "\(shortVersion) (\(buildNumber))"
    }

    private func actionSummaryText(for record: LastActionRecord) -> String {
        switch record.result {
        case .minimized(let count):
            "已最小化 \(record.appName)（\(count) 个窗口）"
        case .hidApplication:
            "已隐藏 \(record.appName)"
        case .skippedNoVisibleWindow:
            "\(record.appName) 当前无可见窗口"
        case .skippedFullscreenOnly:
            "已跳过全屏窗口 \(record.appName)"
        case .restored(let count):
            "已还原 \(record.appName)（\(count) 个窗口）"
        case .openedNewWindow:
            "已为 \(record.appName) 新建窗口"
        case .failed:
            "操作 \(record.appName) 失败"
        }
    }

    private func stepRow(number: String, title: String, detail: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Text(number)
                .font(.caption.weight(.bold))
                .foregroundStyle(.white)
                .frame(width: 20, height: 20)
                .background(Color.accentColor, in: Circle())

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.subheadline.weight(.medium))
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func pickApplicationBundle() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.applicationBundle]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.directoryURL = URL(fileURLWithPath: "/Applications")

        guard panel.runModal() == .OK, let url = panel.url else { return }
        guard let bundle = Bundle(url: url),
              let bundleID = bundle.bundleIdentifier else {
            return
        }
        let displayName = (bundle.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String)
            ?? (bundle.object(forInfoDictionaryKey: "CFBundleName") as? String)
            ?? url.deletingPathExtension().lastPathComponent

        appState.addExcludedApp(bundleIdentifier: bundleID, displayName: displayName)
        runningApps = appState.runningRegularApps()
    }
}
