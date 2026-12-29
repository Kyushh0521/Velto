// [INPUT]: 依赖 Foundation 与 CoreGraphics 基础类型
// [OUTPUT]: 提供 Dock 点击识别与窗口控制所需的全部值类型与状态枚举
// [POS]: Core 模块的领域模型定义，供 ClickDecisionPolicy、DockInspector、WindowController 与 DockClickEngine 共享
// [PROTOCOL]: Update this header on change, then check GEMINI.md

import CoreGraphics
import Foundation

// ============================================================================
// 用户可选行为模式
// ============================================================================

/// 点击已活跃应用的 Dock 图标时执行的窗口行为。
enum MinimizeBehavior: String, CaseIterable, Identifiable, Codable, Sendable {
    /// 逐个最小化该应用当前空间的可见标准窗口（保留原生缩放动画）。
    case minimizeWindows
    /// 直接隐藏整个应用到后台（等效 ⌘H，不产生额外 Dock 缩略图）。
    case hideApplication

    var id: String { rawValue }

    var title: String {
        switch self {
        case .minimizeWindows:
            "最小化窗口"
        case .hideApplication:
            "隐藏应用"
        }
    }

    var subtitle: String {
        switch self {
        case .minimizeWindows:
            "以系统原生动画收起当前窗口"
        case .hideApplication:
            "直接隐藏到后台，无额外 Dock 缩略图"
        }
    }
}

// ============================================================================
// Dock 图标与应用快照模型
// ============================================================================

/// 通过 Accessibility API 读取到的 Dock 图标元数据。
struct DockItemInfo: Sendable, Equatable {
    let title: String?
    let bundleURL: URL?
    let resolvedBundleIdentifier: String?
    let isRunning: Bool
    let subrole: String?
    /// 图标在 Quartz 全局坐标系中的矩形（悬停预览定位用），未知时为 nil。
    var frame: CGRect? = nil

    /// 仅匹配 Dock 中的应用程序图标（排除废纸篓、文件夹、最小化窗口缩略图等）。
    var isApplicationDockItem: Bool {
        subrole == "AXApplicationDockItem"
    }
}

/// 鼠标按下时刻前台活跃应用的不可变快照。
struct RunningAppSnapshot: Sendable, Equatable {
    let processIdentifier: pid_t
    let bundleIdentifier: String?
    let bundleURL: URL?
    let localizedName: String?
    let isHidden: Bool
}

/// 修饰键集合，用于在纯逻辑层屏蔽系统组合键（如 ⌘/⌥/⌃/⇧ + 点击）。
struct ModifierMask: OptionSet, Sendable, Equatable {
    let rawValue: UInt8

    static let command = ModifierMask(rawValue: 1 << 0)
    static let option = ModifierMask(rawValue: 1 << 1)
    static let control = ModifierMask(rawValue: 1 << 2)
    static let shift = ModifierMask(rawValue: 1 << 3)

    static let anyBlockingModifier: ModifierMask = [.command, .option, .control, .shift]

    init(rawValue: UInt8) {
        self.rawValue = rawValue
    }

    init(cgEventFlags flags: CGEventFlags) {
        var mask: ModifierMask = []
        if flags.contains(.maskCommand) { mask.insert(.command) }
        if flags.contains(.maskAlternate) { mask.insert(.option) }
        if flags.contains(.maskControl) { mask.insert(.control) }
        if flags.contains(.maskShift) { mask.insert(.shift) }
        self = mask
    }
}

// ============================================================================
// 点击判定配置与过程记录
// ============================================================================

/// 点击识别策略参数。
struct ClickPolicyConfig: Sendable, Equatable {
    var isEnabled: Bool
    var behavior: MinimizeBehavior
    var excludedBundleIdentifiers: Set<String>
    var maxDragDistance: CGFloat
    var maxClickDuration: TimeInterval
    var cooldownInterval: TimeInterval
    var fallbackToHideWhenUnminimizable: Bool
    var middleClickNewWindowEnabled: Bool
    /// 悬停 Dock 图标时显示实时窗口预览（需要引擎转发 mouseMoved 事件）。
    var dockPreviewEnabled: Bool

    static let `default` = ClickPolicyConfig(
        isEnabled: true,
        behavior: .minimizeWindows,
        excludedBundleIdentifiers: [],
        maxDragDistance: 8,
        maxClickDuration: 0.45,
        cooldownInterval: 0.30,
        fallbackToHideWhenUnminimizable: true,
        middleClickNewWindowEnabled: false,
        dockPreviewEnabled: true
    )
}

/// 一次合法 Dock 按下事件的追踪记录，用于与抬起事件配对。
struct MouseDownRecord: Sendable, Equatable {
    let location: CGPoint
    let timestamp: TimeInterval
    let frontmostApp: RunningAppSnapshot
    let dockItem: DockItemInfo
}

/// 一次 Dock 点击“还原候选”的追踪记录：点击存在 Velto 最小化窗口的应用图标时，
/// 用于在抬起后一次性还原全部由 Velto 最小化的窗口。
struct RestoreCandidateRecord: Sendable, Equatable {
    let location: CGPoint
    let timestamp: TimeInterval
    let targetApp: RunningAppSnapshot
    let dockItem: DockItemInfo
}

/// 一次鼠标中键按下 Dock 应用图标的追踪记录，用于与中键抬起配对并触发新开窗口。
struct MiddleClickDownRecord: Sendable, Equatable {
    let location: CGPoint
    let timestamp: TimeInterval
    let dockItem: DockItemInfo
}

/// 鼠标抬起时的最终判定结果。
enum ClickDecision: Sendable, Equatable {
    case perform(target: RunningAppSnapshot, behavior: MinimizeBehavior)
    case ignore(IgnoreReason)
}

/// 忽略本次点击的精确诊断原因（用于日志追踪与单元测试断言）。
enum IgnoreReason: String, Error, Sendable, Equatable {
    case disabled
    case modifierHeld
    case notSingleClick
    case notDockApplicationItem
    case appNotRunning
    case notFrontmostApp
    case excludedApp
    case appAlreadyHidden
    case noVisibleWindow
    case dragExceeded
    case longPressExceeded
    case differentDockItemOnRelease
    case cooldownActive
    case noTrackedWindows
    case middleClickDisabled
}

// ============================================================================
// 引擎与窗口操作状态
// ============================================================================

/// 事件监听引擎的运行状态。
enum EngineStatus: Sendable, Equatable {
    case stopped
    case waitingForPermission
    case running
    case failed(String)

    var label: String {
        switch self {
        case .stopped:
            "已暂停"
        case .waitingForPermission:
            "等待辅助功能权限"
        case .running:
            "运行中"
        case .failed:
            "监听异常"
        }
    }
}

// ============================================================================
// 窗口预览与切换自定义
// ============================================================================

/// 缩略图卡片大小。
enum ThumbnailSize: String, CaseIterable, Identifiable, Sendable {
    case small, medium, large
    var id: String { rawValue }
    var label: String {
        switch self {
        case .small: L10n.t("Small", "小")
        case .medium: L10n.t("Medium", "中")
        case .large: L10n.t("Large", "大")
        }
    }
    var cardWidth: CGFloat {
        switch self {
        case .small: 168
        case .medium: 216
        case .large: 272
        }
    }
}

/// Dock 预览实时画面刷新率。
enum PreviewRefreshRate: String, CaseIterable, Identifiable, Sendable {
    case off, oneFPS, twoFPS
    var id: String { rawValue }
    var label: String {
        switch self {
        case .off: L10n.t("Static (no refresh)", "不刷新（静态）")
        case .oneFPS: "1 fps"
        case .twoFPS: "2 fps"
        }
    }
    /// nil 表示只捕获一帧。
    var interval: Duration? {
        switch self {
        case .off: nil
        case .oneFPS: .seconds(1)
        case .twoFPS: .milliseconds(500)
        }
    }
}

/// 窗口切换器修饰键。
enum SwitcherModifier: String, CaseIterable, Identifiable, Sendable {
    case option, control, command
    var id: String { rawValue }
    var label: String {
        switch self {
        case .option: "⌥ Option"
        case .control: "⌃ Control"
        case .command: "⌘ Command"
        }
    }
    var symbol: String {
        switch self {
        case .option: "⌥"
        case .control: "⌃"
        case .command: "⌘"
        }
    }
}

/// 预览与切换的自定义参数快照，由 AppState 同步给两个控制器。
struct PreviewCustomization: Sendable, Equatable {
    var hoverDelayMs: Int = 350
    var thumbnailSize: ThumbnailSize = .medium
    /// 0 表示不限制。
    var maxThumbnails: Int = 0
    var refreshRate: PreviewRefreshRate = .twoFPS
    var switcherModifier: SwitcherModifier = .option
    /// 预览/切换面板淡入+轻微缩放动画。
    var panelAnimationEnabled: Bool = true
    /// 切换器是否按应用分组显示。
    var switcherGroupByApp: Bool = true

    func limited<T>(_ items: [T]) -> [T] {
        maxThumbnails > 0 ? Array(items.prefix(maxThumbnails)) : items
    }
}

/// 执行窗口最小化/隐藏/新开窗口后的结果反馈。
enum WindowActionResult: Sendable, Equatable {
    case minimized(windowCount: Int)
    case hidApplication
    case skippedNoVisibleWindow
    case skippedFullscreenOnly
    case restored(windowCount: Int)
    case openedNewWindow
    case failed(String)
}

/// 最近一次触发动作的简要记录，用于菜单栏状态展示。
struct LastActionRecord: Sendable, Equatable {
    let appName: String
    let bundleIdentifier: String?
    let result: WindowActionResult
    let timestamp: Date
}
