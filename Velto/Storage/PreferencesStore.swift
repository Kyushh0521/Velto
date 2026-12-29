// [INPUT]: 依赖 Foundation (UserDefaults)、Core/DockClickModels (MinimizeBehavior, ClickPolicyConfig)、Core/GlobalHotkeyCenter (GlobalHotkeyPreset) 与 Core/StatusTrioIconRenderer (MenuBarIconStyle)
// [OUTPUT]: 提供用户偏好持久化模型 ExcludedAppEntry 与存储封装 PreferencesStore（开关、动作模式、回退隐藏、排除名单、中键新开窗口、菜单栏图标风格与全部最小化快捷键）
// [POS]: Storage 模块的唯一持久化入口，由 AppState 读取并同步给 DockClickEngine、GlobalHotkeyCenter 与菜单栏图标渲染器
// [PROTOCOL]: Update this header on change, then check GEMINI.md

import Foundation

// ============================================================================
// 排除应用条目模型
// ============================================================================

struct ExcludedAppEntry: Codable, Hashable, Identifiable, Sendable {
    let bundleIdentifier: String
    let displayName: String

    var id: String { bundleIdentifier.lowercased() }
}

// ============================================================================
// 偏好设置持久化存储
// ============================================================================

@MainActor
final class PreferencesStore {
    private enum Key {
        static let isEnabled = "velto.isEnabled"
        static let behavior = "velto.behavior"
        static let fallbackToHide = "velto.fallbackToHideWhenUnminimizable"
        static let excludedApps = "velto.excludedApps"
        static let hasLaunchedBefore = "velto.hasLaunchedBefore"
        static let minimizeAllHotkeyEnabled = "velto.minimizeAllHotkeyEnabled"
        static let minimizeAllHotkeyPreset = "velto.minimizeAllHotkeyPreset"
        static let middleClickNewWindowEnabled = "velto.middleClickNewWindowEnabled"
        static let menuBarIconStyle = "velto.menuBarIconStyle"
        static let statusTrioIconOptions = "velto.statusTrioIconOptions"
        static let dockPreviewEnabled = "velto.dockPreviewEnabled"
        static let altTabSwitcherEnabled = "velto.altTabSwitcherEnabled"
        static let previewHoverDelayMs = "velto.previewHoverDelayMs"
        static let thumbnailSize = "velto.thumbnailSize"
        static let maxThumbnails = "velto.maxThumbnails"
        static let previewRefreshRate = "velto.previewRefreshRate"
        static let switcherModifier = "velto.switcherModifier"
        static let panelAnimationEnabled = "velto.panelAnimationEnabled"
        static let switcherGroupByApp = "velto.switcherGroupByApp"
    }

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    var isEnabled: Bool {
        get {
            if defaults.object(forKey: Key.isEnabled) == nil {
                return true
            }
            return defaults.bool(forKey: Key.isEnabled)
        }
        set {
            defaults.set(newValue, forKey: Key.isEnabled)
        }
    }

    var behavior: MinimizeBehavior {
        get {
            guard let raw = defaults.string(forKey: Key.behavior),
                  let parsed = MinimizeBehavior(rawValue: raw) else {
                return .minimizeWindows
            }
            return parsed
        }
        set {
            defaults.set(newValue.rawValue, forKey: Key.behavior)
        }
    }

    var fallbackToHideWhenUnminimizable: Bool {
        get {
            if defaults.object(forKey: Key.fallbackToHide) == nil {
                return true
            }
            return defaults.bool(forKey: Key.fallbackToHide)
        }
        set {
            defaults.set(newValue, forKey: Key.fallbackToHide)
        }
    }

    var excludedApps: [ExcludedAppEntry] {
        get {
            guard let data = defaults.data(forKey: Key.excludedApps),
                  let decoded = try? JSONDecoder().decode([ExcludedAppEntry].self, from: data) else {
                return []
            }
            return decoded
        }
        set {
            if let encoded = try? JSONEncoder().encode(newValue) {
                defaults.set(encoded, forKey: Key.excludedApps)
            }
        }
    }

    var hasLaunchedBefore: Bool {
        get { defaults.bool(forKey: Key.hasLaunchedBefore) }
        set { defaults.set(newValue, forKey: Key.hasLaunchedBefore) }
    }

    /// “全部最小化”全局快捷键开关（默认关闭，开启后无需任何额外系统权限）。
    var minimizeAllHotkeyEnabled: Bool {
        get { defaults.bool(forKey: Key.minimizeAllHotkeyEnabled) }
        set { defaults.set(newValue, forKey: Key.minimizeAllHotkeyEnabled) }
    }

    /// “全部最小化”快捷键组合预设（默认 ⌃⌥Esc）。
    var minimizeAllHotkeyPreset: GlobalHotkeyPreset {
        get {
            guard let raw = defaults.string(forKey: Key.minimizeAllHotkeyPreset),
                  let preset = GlobalHotkeyPreset(rawValue: raw) else {
                return .controlOptionEscape
            }
            return preset
        }
        set {
            defaults.set(newValue.rawValue, forKey: Key.minimizeAllHotkeyPreset)
        }
    }

    /// 鼠标中键点击 Dock 图标新开窗口开关（默认关闭）。
    var middleClickNewWindowEnabled: Bool {
        get { defaults.bool(forKey: Key.middleClickNewWindowEnabled) }
        set { defaults.set(newValue, forKey: Key.middleClickNewWindowEnabled) }
    }

    /// 菜单栏常驻图标风格（默认使用 Velto 经典图标，可切换为 iPhone Duo 融合信号图标）。
    var menuBarIconStyle: MenuBarIconStyle {
        get {
            guard let raw = defaults.string(forKey: Key.menuBarIconStyle),
                  let style = MenuBarIconStyle(rawValue: raw) else {
                return .classic
            }
            return style
        }
        set {
            defaults.set(newValue.rawValue, forKey: Key.menuBarIconStyle)
        }
    }

    /// Status Trio 多样式组合配置（外框形状、中央内容、底部音量与顶部标识）。
    var statusTrioIconOptions: StatusTrioIconOptions {
        get {
            guard let data = defaults.data(forKey: Key.statusTrioIconOptions),
                  let decoded = try? JSONDecoder().decode(StatusTrioIconOptions.self, from: data) else {
                return .classicDuo
            }
            return decoded
        }
        set {
            if let encoded = try? JSONEncoder().encode(newValue) {
                defaults.set(encoded, forKey: Key.statusTrioIconOptions)
            }
        }
    }

    /// Dock 悬停实时窗口预览开关（默认开启；无屏幕录制权限时降级为图标+标题）。
    var dockPreviewEnabled: Bool {
        get {
            if defaults.object(forKey: Key.dockPreviewEnabled) == nil { return true }
            return defaults.bool(forKey: Key.dockPreviewEnabled)
        }
        set { defaults.set(newValue, forKey: Key.dockPreviewEnabled) }
    }

    /// ⌥Tab 全窗口切换器开关（默认开启）。
    var altTabSwitcherEnabled: Bool {
        get {
            if defaults.object(forKey: Key.altTabSwitcherEnabled) == nil { return true }
            return defaults.bool(forKey: Key.altTabSwitcherEnabled)
        }
        set { defaults.set(newValue, forKey: Key.altTabSwitcherEnabled) }
    }

    /// 预览与切换自定义参数。
    var previewCustomization: PreviewCustomization {
        get {
            var value = PreviewCustomization()
            if defaults.object(forKey: Key.previewHoverDelayMs) != nil {
                value.hoverDelayMs = defaults.integer(forKey: Key.previewHoverDelayMs)
            }
            if let raw = defaults.string(forKey: Key.thumbnailSize),
               let size = ThumbnailSize(rawValue: raw) {
                value.thumbnailSize = size
            }
            value.maxThumbnails = defaults.integer(forKey: Key.maxThumbnails)
            if let raw = defaults.string(forKey: Key.previewRefreshRate),
               let rate = PreviewRefreshRate(rawValue: raw) {
                value.refreshRate = rate
            }
            if let raw = defaults.string(forKey: Key.switcherModifier),
               let modifier = SwitcherModifier(rawValue: raw) {
                value.switcherModifier = modifier
            }
            if defaults.object(forKey: Key.panelAnimationEnabled) != nil {
                value.panelAnimationEnabled = defaults.bool(forKey: Key.panelAnimationEnabled)
            }
            if defaults.object(forKey: Key.switcherGroupByApp) != nil {
                value.switcherGroupByApp = defaults.bool(forKey: Key.switcherGroupByApp)
            }
            return value
        }
        set {
            defaults.set(newValue.hoverDelayMs, forKey: Key.previewHoverDelayMs)
            defaults.set(newValue.thumbnailSize.rawValue, forKey: Key.thumbnailSize)
            defaults.set(newValue.maxThumbnails, forKey: Key.maxThumbnails)
            defaults.set(newValue.refreshRate.rawValue, forKey: Key.previewRefreshRate)
            defaults.set(newValue.switcherModifier.rawValue, forKey: Key.switcherModifier)
            defaults.set(newValue.panelAnimationEnabled, forKey: Key.panelAnimationEnabled)
            defaults.set(newValue.switcherGroupByApp, forKey: Key.switcherGroupByApp)
        }
    }

    /// 界面语言（默认英文）。
    var language: AppLanguage {
        get { AppLanguage.current }
        set { defaults.set(newValue.rawValue, forKey: AppLanguage.defaultsKey) }
    }

    /// 组装传递给核心判定引擎的策略配置快照。
    func makePolicyConfig() -> ClickPolicyConfig {
        var config = ClickPolicyConfig.default
        config.isEnabled = isEnabled
        config.behavior = behavior
        config.excludedBundleIdentifiers = Set(excludedApps.map(\.bundleIdentifier))
        config.fallbackToHideWhenUnminimizable = fallbackToHideWhenUnminimizable
        config.middleClickNewWindowEnabled = middleClickNewWindowEnabled
        config.dockPreviewEnabled = dockPreviewEnabled
        return config
    }
}
