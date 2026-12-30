// [INPUT]: 依赖 AppKit (NSPanel)、SwiftUI (NSHostingView)、CoreGraphics (CGEventTap)、Carbon.HIToolbox (虚拟键码) 与 WindowCatalog/WindowPreviewViews
// [OUTPUT]: 提供 DockPreviewController（悬停 Dock 图标显示实时窗口预览并定向选择）与 AltTabSwitcherController（⌥Tab 全窗口切换）
// [POS]: Core 模块的预览/切换编排器，由 AppState 持有；Dock 悬停事件由 DockClickEngine 转发，⌥Tab 由独立事件监听捕获
// [PROTOCOL]: Update this header on change, then check GEMINI.md

import AppKit
import Carbon.HIToolbox
import CoreGraphics
import Foundation
import SwiftUI
import os

// ============================================================================
// 共享面板与坐标转换
// ============================================================================

/// 无边框浮动面板：预览时不抢焦点，切换器时可成为 key 窗口接收点击。
final class WindowPreviewPanel: NSPanel {
    var allowsKey: Bool = false
    override var canBecomeKey: Bool { allowsKey }
    override var canBecomeMain: Bool { false }

    init() {
        super.init(
            contentRect: .zero,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        level = .popUpMenu
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        animationBehavior = .utilityWindow
    }
}

enum ScreenCoordinateConverter {
    /// Quartz 全局坐标（左上原点）转 Cocoa 全局坐标（左下原点），以主显示器高度为基准。
    static func cocoaRect(fromQuartz rect: CGRect) -> CGRect {
        let primaryHeight = NSScreen.screens.first?.frame.height ?? rect.maxY
        return CGRect(
            x: rect.origin.x,
            y: primaryHeight - rect.origin.y - rect.height,
            width: rect.width,
            height: rect.height
        )
    }

    static func cocoaPoint(fromQuartz point: CGPoint) -> CGPoint {
        let primaryHeight = NSScreen.screens.first?.frame.height ?? point.y
        return CGPoint(x: point.x, y: primaryHeight - point.y)
    }

    static func quartzRect(fromCocoa rect: CGRect) -> CGRect {
        cocoaRect(fromQuartz: rect)
    }

    static func screen(containingCocoaPoint point: CGPoint) -> NSScreen {
        NSScreen.screens.first { $0.frame.contains(point) } ?? NSScreen.main ?? NSScreen.screens[0]
    }
}

// ============================================================================
// 事件监听助手：统一 CGEventTap 的创建、启用与拆除
// ============================================================================

@MainActor
final class EventTapHandle {
    private var tap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?

    @discardableResult
    func install(
        mask: CGEventMask,
        callback: CGEventTapCallBack,
        userInfo: UnsafeMutableRawPointer
    ) -> Bool {
        guard tap == nil else { return true }
        guard let newTap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: mask,
            callback: callback,
            userInfo: userInfo
        ) else { return false }
        let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, newTap, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: newTap, enable: true)
        tap = newTap
        runLoopSource = source
        return true
    }

    func reenableIfDisabled() {
        if let tap {
            CGEvent.tapEnable(tap: tap, enable: true)
        }
    }

    func remove() {
        if let tap {
            CGEvent.tapEnable(tap: tap, enable: false)
            CFMachPortInvalidate(tap)
        }
        if let runLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), runLoopSource, .commonModes)
        }
        tap = nil
        runLoopSource = nil
    }
}

// ============================================================================
// 面板动画：淡入 + 轻微缩放（frame 内缩展开），可由设置关闭
// ============================================================================

@MainActor
enum PanelAnimator {
    static func show(
        _ panel: WindowPreviewPanel,
        animated: Bool,
        makeKey: Bool = false,
        scale: Bool = true
    ) {
        let finalFrame = panel.frame
        guard animated else {
            panel.alphaValue = 1
            if makeKey { panel.makeKeyAndOrderFront(nil) } else { panel.orderFrontRegardless() }
            return
        }
        // scale=false 时只淡入不缩放：切换器网格在缩放期间会因宽度不足少排一列。
        let insetX = scale ? finalFrame.width * 0.02 : 0
        let insetY = scale ? finalFrame.height * 0.02 : 0
        panel.setFrame(finalFrame.insetBy(dx: insetX, dy: insetY), display: false)
        panel.alphaValue = 0
        if makeKey { panel.makeKeyAndOrderFront(nil) } else { panel.orderFrontRegardless() }
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.16
            context.timingFunction = CAMediaTimingFunction(name: .easeOut)
            panel.animator().alphaValue = 1
            panel.animator().setFrame(finalFrame, display: true)
        }
    }

    /// slideToward 非 nil 时向 Dock 方向滑动并淡出（鼠标移开消失）；
    /// completion 返回 false 表示动画已被取消（如鼠标又回来），不再下线面板。
    static func hide(
        _ panel: WindowPreviewPanel?,
        animated: Bool,
        slideToward edge: DockEdge? = nil,
        completion: @escaping @MainActor () -> Bool = { true }
    ) {
        guard let panel, panel.isVisible else { return }
        guard animated else {
            panel.orderOut(nil)
            panel.alphaValue = 1
            return
        }
        var targetFrame = panel.frame
        if let edge {
            let distance: CGFloat = 28
            switch edge {
            case .bottom: targetFrame.origin.y -= distance
            case .left: targetFrame.origin.x -= distance
            case .right: targetFrame.origin.x += distance
            }
        }
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = edge == nil ? 0.12 : 0.18
            context.timingFunction = CAMediaTimingFunction(name: .easeIn)
            panel.animator().alphaValue = 0
            if edge != nil {
                panel.animator().setFrame(targetFrame, display: true)
            }
        }, completionHandler: {
            MainActor.assumeIsolated {
                guard completion() else { return }
                panel.orderOut(nil)
                panel.alphaValue = 1
            }
        })
    }
}

// ============================================================================
// Dock 悬停实时预览
// ============================================================================

@MainActor
final class DockPreviewController {
    private static let logger = Logger(subsystem: "com.winstonlab.velto", category: "DockPreview")
    /// 用户自定义参数（悬停延迟、缩略图上限、刷新率），由 AppState 同步。
    var customization = PreviewCustomization()

    private let catalog: WindowCatalog
    private let thumbnailService: WindowThumbnailService
    private let model = WindowPreviewModel()
    private var panel: WindowPreviewPanel?

    private var hoverTask: Task<Void, Never>?
    private var liveRefreshTask: Task<Void, Never>?
    private var currentAppPID: pid_t?
    private var currentDockItemFrame: CGRect?
    private var currentDockEdge: DockEdge = .bottom
    private var pendingDockItemKey: String?
    /// 点击后抑制预览的图标：鼠标一直停在图标上就一直不显示，
    /// 移走再放回来才解除（避免挡住 Dock 右键菜单、点击后立刻重弹）。
    private var suppressedDockItemKey: String?
    private var suppressedItemFrame: CGRect?
    private var hoverTaskStartedAt: Date?
    /// 滑动消失动画进行中；鼠标回来时取消，动画完成回调据此不再下线面板。
    private var isHiding = false

    var isEnabled = false {
        didSet {
            if !isEnabled { hide() }
        }
    }

    /// 排除名单（与点击最小化、切换器共用同一份）。
    private var excludedBundleIdentifiers: Set<String> = []
    private let keyEventTap = EventTapHandle()

    init(catalog: WindowCatalog, thumbnailService: WindowThumbnailService) {
        self.catalog = catalog
        self.thumbnailService = thumbnailService
    }

    func updateExcludedBundleIdentifiers(_ identifiers: Set<String>) {
        excludedBundleIdentifiers = Set(identifiers.map { $0.lowercased() })
    }

    // ------------------------------------------------------------------------
    // DockClickEngine 转发的悬停事件（已节流）
    // ------------------------------------------------------------------------

    /// 鼠标在 Dock 区域移动时调用；item 为 nil 表示不在任何应用图标上。
    func dockHover(item: DockItemInfo?, location: CGPoint) {
        guard isEnabled else { return }

        guard let item, item.isApplicationDockItem, item.isRunning else {
            pendingDockItemKey = nil
            suppressedDockItemKey = nil
            suppressedItemFrame = nil
            hoverTask?.cancel()
            hoverTask = nil
            hideIfMouseOutside(location: location)
            return
        }

        let key = dockItemKey(item)
        if key == suppressedDockItemKey {
            // 点击后抑制：鼠标不离开图标就一直不显示，移走再回来才解除。
            // 以鼠标实际位置判定离开，不依赖离开事件是否送达，避免抑制卡死。
            if let frame = suppressedItemFrame,
               !frame.insetBy(dx: -8, dy: -8).contains(location) {
                suppressedDockItemKey = nil
                suppressedItemFrame = nil
            } else {
                return
            }
        }
        suppressedDockItemKey = nil
        if key == pendingDockItemKey || currentAppPID == resolvedPID(for: item) {
            // 仍停留在同一图标：若正在滑动消失则取消动画恢复显示。
            cancelHideAnimation()
            if let frame = item.frame {
                currentDockItemFrame = frame
            }
            // 面板没显示出来时重新武装：无待触发任务，或任务已超时残留
            // （被取消但引用未清），避免移开再放回也不出现。
            if panel?.isVisible != true {
                let stale = hoverTaskStartedAt
                    .map { Date().timeIntervalSince($0) > Double(customization.hoverDelayMs) / 1000 + 0.8 }
                    ?? true
                if hoverTask == nil || stale {
                    armHoverTask(for: item, key: key)
                }
            } else if let panel, panel.alphaValue < 0.9, !isHiding {
                // 面板假可见（动画残留导致透明）：恢复显示。
                panel.alphaValue = 1
                if !model.windows.isEmpty {
                    positionPanel(panel, itemFrame: currentDockItemFrame, windows: model.windows)
                }
            }
            return
        }

        pendingDockItemKey = key
        armHoverTask(for: item, key: key)
    }

    private func armHoverTask(for item: DockItemInfo, key: String) {
        startKeyboardNavigation()
        hoverTask?.cancel()
        hoverTaskStartedAt = Date()
        let hoverDelayMs = customization.hoverDelayMs
        hoverTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(hoverDelayMs))
            guard !Task.isCancelled, let self, self.pendingDockItemKey == key else { return }
            self.hoverTask = nil
            self.showPreview(for: item)
        }
    }

    /// 面板可见期间的鼠标移动（任意位置），用于判断是否离开图标与面板。
    func mouseMoved(location: CGPoint) {
        guard panel?.isVisible == true else { return }
        hideIfMouseOutside(location: location)
    }

    /// 立即消失（点击、Esc 等）；slide=true 时向 Dock 滑动淡出（鼠标移开）。
    func hide(slide: Bool = false) {
        hoverTask?.cancel()
        hoverTask = nil
        liveRefreshTask?.cancel()
        liveRefreshTask = nil
        pendingDockItemKey = nil
        currentAppPID = nil
        stopKeyboardNavigation()
        if slide, customization.panelAnimationEnabled {
            isHiding = true
            PanelAnimator.hide(
                panel,
                animated: true,
                slideToward: currentDockEdge
            ) { [weak self] in
                guard let self, self.isHiding else { return false }
                self.isHiding = false
                return true
            }
        } else {
            isHiding = false
            PanelAnimator.hide(panel, animated: false)
        }
    }

    /// 鼠标在滑动消失期间回到图标/面板：取消动画，恢复不透明并回到原位。
    private func cancelHideAnimation() {
        guard isHiding else { return }
        isHiding = false
        guard let panel else { return }
        panel.contentView?.layer?.removeAllAnimations()
        panel.alphaValue = 1
        if !model.windows.isEmpty {
            positionPanel(panel, itemFrame: currentDockItemFrame, windows: model.windows)
        }
        startKeyboardNavigation()
        startLiveRefresh()
    }

    // ------------------------------------------------------------------------
    // 预览展示与实时刷新
    // ------------------------------------------------------------------------

    private func showPreview(for item: DockItemInfo, retryCount: Int = 0) {
        isHiding = false
        guard let app = resolveRunningApp(for: item) else {
            hide()
            return
        }
        if let bundleID = app.bundleIdentifier?.lowercased(),
           excludedBundleIdentifiers.contains(bundleID) {
            hide()
            return
        }
        let windows = customization.limited(catalog.windows(for: app))
        guard !windows.isEmpty else {
            // AX 偶发超时会枚举为空：鼠标仍停在图标上时自动重试，避免预览不出现。
            if retryCount < 3, let key = pendingDockItemKey {
                hoverTask = Task { [weak self] in
                    try? await Task.sleep(for: .milliseconds(350))
                    guard !Task.isCancelled, let self, self.pendingDockItemKey == key else { return }
                    self.hoverTask = nil
                    self.showPreview(for: item, retryCount: retryCount + 1)
                }
            } else {
                hide()
            }
            return
        }

        currentAppPID = app.processIdentifier
        currentDockItemFrame = item.frame
        model.appName = app.localizedName ?? item.title ?? ""
        model.windows = windows
        model.selectedIndex = -1
        model.thumbnails = thumbnailService.cachedThumbnails(for: windows)
        model.hasScreenCapturePermission = thumbnailService.hasScreenCapturePermission

        let panel = panel ?? makePanel()
        self.panel = panel
        positionPanel(panel, itemFrame: item.frame, windows: windows)
        PanelAnimator.show(panel, animated: customization.panelAnimationEnabled)
        startKeyboardNavigation()

        startLiveRefresh()
        Self.logger.info("显示 Dock 预览: \(self.model.appName, privacy: .public) \(windows.count) 个窗口")
    }

    private func makePanel() -> WindowPreviewPanel {
        let panel = WindowPreviewPanel()
        let view = DockWindowPreviewView(
            model: model,
            onSelect: { [weak self] window in
                guard let self else { return }
                self.suppressAndHide()
                self.catalog.raise(window)
            },
            onClose: { [weak self] window in self?.performControl { $0.close(window) } },
            onMinimize: { [weak self] window in self?.performControl { $0.minimize(window) } },
            onFullScreen: { [weak self] window in
                guard let self else { return }
                self.suppressAndHide()
                self.catalog.toggleFullScreen(window)
            },
            onQuit: { [weak self] window in
                guard let self else { return }
                self.suppressAndHide()
                self.catalog.quitApplication(of: window)
            }
        )
        panel.contentView = NSHostingView(rootView: view)
        return panel
    }

    /// 操作后立即隐藏并抑制预览，鼠标移开图标再放回才重新显示。
    private func suppressAndHide() {
        suppressedDockItemKey = pendingDockItemKey
        suppressedItemFrame = currentDockItemFrame
        hide()
    }

    private func performControl(_ action: (WindowCatalog) -> Void) {
        action(catalog)
        suppressAndHide()
    }

    private func startLiveRefresh() {
        liveRefreshTask?.cancel()
        liveRefreshTask = Task { [weak self] in
            while !Task.isCancelled {
                guard let self, self.panel?.isVisible == true else { return }
                // 同步窗口列表：已关闭的窗口不再残留预览。
                if let pid = self.currentAppPID,
                   let app = NSRunningApplication(processIdentifier: pid) {
                    let fresh = self.customization.limited(self.catalog.windows(for: app))
                    if fresh.isEmpty {
                        self.hide()
                        return
                    }
                    if fresh.map(\.id) != self.model.windows.map(\.id) {
                        self.model.windows = fresh
                        if let panel = self.panel {
                            self.positionPanel(panel, itemFrame: self.currentDockItemFrame, windows: fresh)
                        }
                    }
                }
                let thumbnails = await self.thumbnailService.captureThumbnails(for: self.model.windows)
                guard !Task.isCancelled, self.panel?.isVisible == true else { return }
                self.model.thumbnails = thumbnails
                self.model.hasScreenCapturePermission = self.thumbnailService.hasScreenCapturePermission
                guard let interval = self.customization.refreshRate.interval else { return }
                try? await Task.sleep(for: interval)
            }
        }
    }

    /// 鼠标离开图标与面板即立刻滑动消失（无宽限延迟）；
    /// 图标/面板判定带容差，两者之间的间隙不触发消失。
    private func hideIfMouseOutside(location: CGPoint) {
        guard panel?.isVisible == true else { return }
        let cocoaLocation = ScreenCoordinateConverter.cocoaPoint(fromQuartz: location)
        let insidePanel = panel?.frame.insetBy(dx: -6, dy: -6).contains(cocoaLocation) ?? false
        let insideItem = currentDockItemFrame
            .map { ScreenCoordinateConverter.cocoaRect(fromQuartz: $0).insetBy(dx: -4, dy: -4).contains(cocoaLocation) }
            ?? false
        if insidePanel || insideItem {
            cancelHideAnimation()
            return
        }
        hide(slide: true)
    }

    // ------------------------------------------------------------------------
    // 键盘导航：面板可见期间 ←→ 选择、回车确认、Esc 关闭
    // ------------------------------------------------------------------------

    private func startKeyboardNavigation() {
        keyEventTap.install(
            mask: (CGEventMask(1) << CGEventType.keyDown.rawValue)
                | (CGEventMask(1) << CGEventType.leftMouseDown.rawValue)
                | (CGEventMask(1) << CGEventType.rightMouseDown.rawValue)
                | (CGEventMask(1) << CGEventType.otherMouseDown.rawValue),
            callback: Self.keyEventTapCallback,
            userInfo: Unmanaged.passUnretained(self).toOpaque()
        )
    }

    private func stopKeyboardNavigation() {
        keyEventTap.remove()
    }

    private static let keyEventTapCallback: CGEventTapCallBack = { _, type, event, userInfo in
        guard let userInfo else { return Unmanaged.passUnretained(event) }
        let controller = Unmanaged<DockPreviewController>.fromOpaque(userInfo).takeUnretainedValue()
        let keyCode = event.getIntegerValueField(.keyboardEventKeycode)
        let location = event.location
        let shouldConsume = MainActor.assumeIsolated {
            controller.handlePreviewKey(type: type, keyCode: keyCode, location: location)
        }
        return shouldConsume ? nil : Unmanaged.passUnretained(event)
    }

    private func handlePreviewKey(type: CGEventType, keyCode: Int64, location: CGPoint) -> Bool {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            keyEventTap.reenableIfDisabled()
            return false
        }
        // 左键/右键/中键：立即隐藏预览；点在 Dock 图标上时抑制到鼠标
        // 离开图标再回来——一直停在图标上就一直不显示，右键菜单也不被挡。
        if type == .leftMouseDown || type == .rightMouseDown || type == .otherMouseDown {
            // 点击预览面板本身（选窗口）不抑制，交给卡片点击处理。
            if let panel, panel.isVisible,
               ScreenCoordinateConverter.quartzRect(fromCocoa: panel.frame).contains(location) {
                return false
            }
            if let currentDockItemFrame, currentDockItemFrame.contains(location) {
                suppressedDockItemKey = pendingDockItemKey
                suppressedItemFrame = currentDockItemFrame
            }
            hide()
            return false
        }
        guard type == .keyDown, panel?.isVisible == true, !model.windows.isEmpty else {
            return false
        }
        switch keyCode {
        case Int64(kVK_LeftArrow):
            model.selectedIndex = model.selectedIndex <= 0
                ? model.windows.count - 1
                : model.selectedIndex - 1
            return true
        case Int64(kVK_RightArrow), Int64(kVK_Tab):
            model.selectedIndex = model.selectedIndex >= model.windows.count - 1
                ? 0
                : model.selectedIndex + 1
            return true
        case Int64(kVK_Return), Int64(kVK_ANSI_KeypadEnter):
            guard model.windows.indices.contains(model.selectedIndex) else { return false }
            let window = model.windows[model.selectedIndex]
            hide()
            catalog.raise(window)
            return true
        case Int64(kVK_Escape):
            hide()
            return true
        default:
            return false
        }
    }

    // ------------------------------------------------------------------------
    // 面板定位：贴着 Dock 图标、朝屏幕内侧展开，并钳制在可见区域内
    // ------------------------------------------------------------------------

    private func positionPanel(_ panel: WindowPreviewPanel, itemFrame: CGRect?, windows: [WindowDescriptor]) {
        let itemCocoaFrame = itemFrame.map(ScreenCoordinateConverter.cocoaRect(fromQuartz:))
        let anchorPoint = itemCocoaFrame.map { CGPoint(x: $0.midX, y: $0.midY) }
            ?? NSEvent.mouseLocation
        let screen = ScreenCoordinateConverter.screen(containingCocoaPoint: anchorPoint)
        let visible = screen.visibleFrame
        let size = WindowPreviewLayout.previewPanelSize(
            windowFrames: windows.map(\.frame),
            maxWidth: visible.width - 16
        )

        var origin = CGPoint(x: anchorPoint.x - size.width / 2, y: visible.minY + 8)
        if let itemFrame, let itemCocoaFrame {
            let screenQuartz = ScreenCoordinateConverter.quartzRect(fromCocoa: screen.frame)
            currentDockEdge = WindowPreviewLayout.dockEdge(
                itemFrame: itemFrame, screenFrame: screenQuartz
            )
            switch currentDockEdge {
            case .bottom:
                origin.y = itemCocoaFrame.maxY + 10
            case .left:
                origin.x = itemCocoaFrame.maxX + 10
                origin.y = anchorPoint.y - size.height / 2
            case .right:
                origin.x = itemCocoaFrame.minX - size.width - 10
                origin.y = anchorPoint.y - size.height / 2
            }
        }
        origin.x = min(max(origin.x, visible.minX + 8), visible.maxX - size.width - 8)
        origin.y = min(max(origin.y, visible.minY + 8), visible.maxY - size.height - 8)
        panel.setFrame(CGRect(origin: origin, size: size), display: true)
    }

    // ------------------------------------------------------------------------
    // Dock 图标 → 运行中应用解析
    // ------------------------------------------------------------------------

    private func dockItemKey(_ item: DockItemInfo) -> String {
        item.resolvedBundleIdentifier?.lowercased()
            ?? item.bundleURL?.standardizedFileURL.path
            ?? item.title?.lowercased()
            ?? "unknown"
    }

    private func resolvedPID(for item: DockItemInfo) -> pid_t? {
        resolveRunningApp(for: item)?.processIdentifier
    }

    private func resolveRunningApp(for item: DockItemInfo) -> NSRunningApplication? {
        let running = NSWorkspace.shared.runningApplications.filter { $0.activationPolicy == .regular }
        if let bundleID = item.resolvedBundleIdentifier,
           let match = running.first(where: {
               $0.bundleIdentifier?.caseInsensitiveCompare(bundleID) == .orderedSame
           }) {
            return match
        }
        if let bundleURL = item.bundleURL,
           let match = running.first(where: {
               $0.bundleURL?.standardizedFileURL == bundleURL.standardizedFileURL
           }) {
            return match
        }
        if let title = item.title {
            return running.first {
                $0.localizedName?.caseInsensitiveCompare(title) == .orderedSame
            }
        }
        return nil
    }
}

// ============================================================================
// Alt+Tab 全窗口切换器
// ============================================================================

@MainActor
final class AltTabSwitcherController {
    private static let logger = Logger(subsystem: "com.winstonlab.velto", category: "AltTabSwitcher")

    private let catalog: WindowCatalog
    private let thumbnailService: WindowThumbnailService
    private let model = WindowSwitcherModel()
    private var panel: WindowPreviewPanel?

    private let eventTap = EventTapHandle()
    private var isActive = false
    private var isLoading = false
    private var pendingCommit = false
    /// 面板弹出瞬间鼠标位置；鼠标未真正移动前，悬停不改变键盘选中。
    private var mouseLocationAtShow: CGPoint?
    /// 加载完成前点按 Tab 的次数，加载后补上。
    private var pendingCycles = 0
    private var loadTask: Task<Void, Never>?
    private var excludedBundleIdentifiers: Set<String> = []

    var isEnabled = false {
        didSet { syncEventTap() }
    }

    /// 用户自定义参数（修饰键、缩略图上限），由 AppState 同步。
    var customization = PreviewCustomization()

    init(catalog: WindowCatalog, thumbnailService: WindowThumbnailService) {
        self.catalog = catalog
        self.thumbnailService = thumbnailService
    }

    func updateExcludedBundleIdentifiers(_ identifiers: Set<String>) {
        excludedBundleIdentifiers = identifiers
    }

    // ------------------------------------------------------------------------
    // 事件监听：仅监听 keyDown 与 flagsChanged，回调内先做廉价过滤
    // ------------------------------------------------------------------------

    private func syncEventTap() {
        if isEnabled, AccessibilityPermission.isTrusted {
            installEventTapIfNeeded()
        } else {
            removeEventTap()
            cancel()
        }
    }

    /// 辅助功能权限变化后由 AppState 调用，重新评估监听状态。
    func refreshAvailability() {
        syncEventTap()
    }

    private func installEventTapIfNeeded() {
        let mask = (CGEventMask(1) << CGEventType.keyDown.rawValue)
            | (CGEventMask(1) << CGEventType.flagsChanged.rawValue)
        if !eventTap.install(
            mask: mask,
            callback: Self.eventTapCallback,
            userInfo: Unmanaged.passUnretained(self).toOpaque()
        ) {
            Self.logger.error("Alt+Tab 事件监听创建失败")
        }
    }

    private func removeEventTap() {
        eventTap.remove()
    }

    /// 返回 true 表示吞掉该事件（切换器激活期间的 Tab/Esc不应落到前台应用）。
    private static let eventTapCallback: CGEventTapCallBack = { _, type, event, userInfo in
        guard let userInfo else {
            return Unmanaged.passUnretained(event)
        }
        let controller = Unmanaged<AltTabSwitcherController>.fromOpaque(userInfo).takeUnretainedValue()
        let keyCode = event.getIntegerValueField(.keyboardEventKeycode)
        let flags = event.flags
        let shouldConsume = MainActor.assumeIsolated {
            controller.handleKeyEvent(type: type, keyCode: keyCode, flags: flags)
        }
        return shouldConsume ? nil : Unmanaged.passUnretained(event)
    }

    private func handleKeyEvent(
        type: CGEventType,
        keyCode: Int64,
        flags: CGEventFlags
    ) -> Bool {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            eventTap.reenableIfDisabled()
            return false
        }

        let modifierFlag: CGEventFlags = switch customization.switcherModifier {
        case .option: .maskAlternate
        case .control: .maskControl
        case .command: .maskCommand
        }
        let modifierHeld = flags.contains(modifierFlag)
        let otherModifiersHeld = [.maskAlternate, .maskCommand, .maskControl]
            .filter { $0 != modifierFlag }
            .contains { flags.contains($0) }

        if type == .flagsChanged {
            // 松开修饰键即确认选择（与 Windows Alt+Tab 一致）。
            if isActive, !modifierHeld {
                commit()
                return true
            }
            return false
        }

        guard type == .keyDown else { return false }
        let isTab = keyCode == Int64(kVK_Tab)
        let isGrave = keyCode == Int64(kVK_ANSI_Grave)

        if !isActive {
            guard modifierHeld, !otherModifiersHeld, isTab || isGrave else {
                return false
            }
            begin(reverse: flags.contains(.maskShift), currentAppOnly: isGrave)
            return true
        }

        // 切换器激活期间拦截相关按键。
        switch keyCode {
        case Int64(kVK_Tab), Int64(kVK_ANSI_Grave):
            cycle(reverse: flags.contains(.maskShift))
            return true
        case Int64(kVK_RightArrow), Int64(kVK_DownArrow):
            cycle(reverse: false)
            return true
        case Int64(kVK_LeftArrow), Int64(kVK_UpArrow):
            cycle(reverse: true)
            return true
        case Int64(kVK_Escape):
            cancel()
            return true
        case Int64(kVK_Return), Int64(kVK_ANSI_KeypadEnter):
            commit()
            return true
        default:
            return false
        }
    }

    // ------------------------------------------------------------------------
    // 切换器状态机
    // ------------------------------------------------------------------------

    private func begin(reverse: Bool, currentAppOnly: Bool) {
        isActive = true
        isLoading = true
        pendingCommit = false
        pendingCycles = 0
        mouseLocationAtShow = nil
        model.windows = []
        model.selectedIndex = 0

        let frontmostPID = NSWorkspace.shared.frontmostApplication?.processIdentifier
        let excluded = excludedBundleIdentifiers
        loadTask?.cancel()
        loadTask = Task { [weak self] in
            guard let self else { return }
            var windows = await self.catalog.allWindows(excludingBundleIdentifiers: excluded)
            if currentAppOnly, let frontmostPID {
                windows = windows.filter { $0.processIdentifier == frontmostPID }
            }
            windows = customization.limited(Self.sortedAlphabetically(windows))
            guard !Task.isCancelled, self.isActive else { return }
            self.isLoading = false
            guard !windows.isEmpty else {
                self.cancel()
                return
            }
            self.model.windows = windows
            self.model.thumbnails = self.thumbnailService.cachedThumbnails(for: windows)
            self.model.selectedIndex = SwitcherSelection.initialIndex(
                count: windows.count, reverse: reverse
            )
            for _ in 0..<self.pendingCycles {
                self.cycle(reverse: false)
            }
            self.pendingCycles = 0
            self.mouseLocationAtShow = NSEvent.mouseLocation
            self.showPanel()

            if self.pendingCommit {
                self.commit()
                return
            }
            // 缩略图异步填充，不阻塞切换器出现。
            let thumbnails = await self.thumbnailService.captureThumbnails(for: windows)
            guard !Task.isCancelled, self.isActive else { return }
            self.model.thumbnails = thumbnails

            // 切换器打开期间同步窗口列表，已关闭窗口立即移除（保持当前选择）。
            while !Task.isCancelled, self.isActive {
                try? await Task.sleep(for: .milliseconds(500))
                guard !Task.isCancelled, self.isActive else { return }
                var fresh = await self.catalog.allWindows(excludingBundleIdentifiers: excluded)
                if currentAppOnly, let frontmostPID {
                    fresh = fresh.filter { $0.processIdentifier == frontmostPID }
                }
                fresh = self.customization.limited(Self.sortedAlphabetically(fresh))
                guard !Task.isCancelled, self.isActive else { return }
                if fresh.map(\.id) != self.model.windows.map(\.id) {
                    let selectedID = self.model.selectedWindow?.id
                    self.model.windows = fresh
                    if let selectedID, let index = fresh.firstIndex(where: { $0.id == selectedID }) {
                        self.model.selectedIndex = index
                    } else {
                        self.model.selectedIndex = min(self.model.selectedIndex, max(fresh.count - 1, 0))
                    }
                    self.showPanel()
                    let refreshed = await self.thumbnailService.captureThumbnails(for: fresh)
                    guard !Task.isCancelled, self.isActive else { return }
                    self.model.thumbnails = refreshed
                }
            }
        }
    }

    /// 按应用名首字母排序：中文在前（按拼音本地化排序），英文在后（A-Z），
    /// 同应用内按窗口标题排序。
    static func sortedAlphabetically(_ windows: [WindowDescriptor]) -> [WindowDescriptor] {
        func isChinese(_ name: String) -> Bool {
            guard let scalar = name.unicodeScalars.first else { return false }
            return (0x4E00...0x9FFF).contains(scalar.value)
                || (0x3400...0x4DBF).contains(scalar.value)
        }
        return windows.sorted { lhs, rhs in
            let lhsChinese = isChinese(lhs.appName)
            let rhsChinese = isChinese(rhs.appName)
            if lhsChinese != rhsChinese {
                return lhsChinese
            }
            let byApp = lhs.appName.localizedStandardCompare(rhs.appName)
            if byApp != .orderedSame {
                return byApp == .orderedAscending
            }
            return lhs.displayTitle.localizedStandardCompare(rhs.displayTitle) == .orderedAscending
        }
    }

    private func cycle(reverse: Bool) {
        guard !isLoading else {
            if !reverse { pendingCycles += 1 }
            return
        }
        model.selectedIndex = SwitcherSelection.moved(
            current: model.selectedIndex,
            count: model.windows.count,
            reverse: reverse
        )
    }

    private func commit() {
        guard isActive else { return }
        if isLoading {
            // 窗口列表还没枚举完就松开了 Option：加载完成后立即确认。
            pendingCommit = true
            return
        }
        let target = model.selectedWindow
        // 松手先让切换列表立刻消失，下一帧再激活目标窗口：
        // raise 的 AX 操作可能堵住主线程，必须排在面板下线之后。
        hidePanelInstantly()
        teardown()
        if let target {
            DispatchQueue.main.async { [catalog] in
                catalog.raise(target)
            }
        }
    }

    private func cancel() {
        guard isActive else { return }
        teardown()
    }

    private func teardown() {
        isActive = false
        isLoading = false
        pendingCommit = false
        loadTask?.cancel()
        loadTask = nil
        hidePanelInstantly()
    }

    /// 无动画立即隐藏面板：先透明再下线，并清掉进行中的面板/内容动画，
    /// 保证松手当帧切换列表就消失，不等任何动画或后续 AX 操作。
    private func hidePanelInstantly() {
        guard let panel, panel.isVisible else { return }
        panel.contentView?.layer?.removeAllAnimations()
        panel.alphaValue = 0
        panel.orderOut(nil)
        panel.alphaValue = 1
    }

    private func showPanel() {
        let panel = panel ?? makePanel()
        self.panel = panel
        let screen = ScreenCoordinateConverter.screen(containingCocoaPoint: NSEvent.mouseLocation)
        let visible = screen.visibleFrame
        let size = WindowPreviewLayout.switcherPanelSize(
            windowCount: max(model.windows.count, 1),
            maxSize: CGSize(width: visible.width - 32, height: visible.height - 32)
        )
        let origin = CGPoint(
            x: visible.midX - size.width / 2,
            y: visible.midY - size.height / 2
        )
        panel.setFrame(CGRect(origin: origin, size: size), display: true)
        panel.allowsKey = true
        // 显示前先按最终尺寸完成布局，避免首帧按旧宽度排版（3 列闪成 4 列）。
        panel.contentView?.layoutSubtreeIfNeeded()
        panel.displayIfNeeded()
        PanelAnimator.show(
            panel,
            animated: customization.panelAnimationEnabled,
            makeKey: true,
            scale: false
        )
    }

    private func makePanel() -> WindowPreviewPanel {
        let panel = WindowPreviewPanel()
        let view = WindowSwitcherView(
            model: model,
            onSelect: { [weak self] window in
                guard let self else { return }
                self.hidePanelInstantly()
                self.teardown()
                DispatchQueue.main.async { [catalog = self.catalog] in
                    catalog.raise(window)
                }
            },
            onHoverIndex: { [weak self] index in
                guard let self else { return }
                if let shownAt = self.mouseLocationAtShow {
                    let now = NSEvent.mouseLocation
                    if hypot(now.x - shownAt.x, now.y - shownAt.y) < 6 {
                        return
                    }
                    self.mouseLocationAtShow = nil
                }
                self.model.selectedIndex = index
            }
        )
        panel.contentView = NSHostingView(rootView: view)
        return panel
    }
}
