// [INPUT]: 依赖 AppKit (NSWorkspace)、ApplicationServices (AXUIElement)、CoreGraphics (CGWindowList) 与 ScreenCaptureKit (SCScreenshotManager)
// [OUTPUT]: 提供 WindowDescriptor 窗口描述模型、WindowCatalog 窗口枚举/匹配/定向激活与 WindowThumbnailService 实时缩略图捕获
// [POS]: Core 模块的窗口目录层，供 Dock 悬停预览与 Alt+Tab 切换器共享；实现为原创代码，仅使用 Apple 公开 API
// [PROTOCOL]: Update this header on change, then check GEMINI.md

import AppKit
import ApplicationServices
import CoreGraphics
import Foundation
@preconcurrency import ScreenCaptureKit
import os

// ============================================================================
// 窗口描述模型
// ============================================================================

/// AXUIElement 的并发桥接包装：AX 客户端 API 是进程间 IPC 句柄，可从任意线程调用。
struct AXWindowBox: @unchecked Sendable {
    let element: AXUIElement
}

/// 一个可被预览、选择与定向激活的窗口。
struct WindowDescriptor: Identifiable, Sendable {
    /// 稳定标识：优先 CGWindowID，否则 pid + AX 下标。
    let id: String
    let cgWindowID: CGWindowID?
    let processIdentifier: pid_t
    let appName: String
    let bundleIdentifier: String?
    let title: String
    /// Quartz 全局坐标系中的窗口矩形（左上原点）。
    let frame: CGRect
    let isMinimized: Bool
    let isOnScreen: Bool
    /// 在 CGWindowList 中的 z-order 序号（越小越靠前），用于近似 MRU 排序。
    let zOrder: Int
    let axWindow: AXWindowBox?

    var displayTitle: String {
        title.isEmpty ? appName : title
    }
}

// ============================================================================
// 窗口枚举：AX（标题/最小化状态/可操作句柄）与 CGWindowList（z-order/截图 ID）融合
// ============================================================================

@MainActor
final class WindowCatalog {
    private static let logger = Logger(subsystem: "com.winstonlab.velto", category: "WindowCatalog")

    /// 枚举指定应用的全部窗口（含最小化与其它桌面空间的窗口）。
    func windows(for app: NSRunningApplication) -> [WindowDescriptor] {
        let cgEntries = Self.cgWindowEntries()
        return Self.descriptors(
            for: app,
            cgEntries: cgEntries.entries,
            onScreenIDs: cgEntries.onScreenIDs,
            visibleIDs: Self.visibleWindowIDs()
        )
    }

    /// 枚举全部常规应用的窗口，按 z-order（最近使用近似）排序，最小化窗口排在最后。
    /// AX 查询按应用并发派发，避免逐个应用串行 IPC 拖慢切换器弹出。
    func allWindows(excludingBundleIdentifiers: Set<String> = []) async -> [WindowDescriptor] {
        let ownBundleID = Bundle.main.bundleIdentifier?.lowercased()
        let excluded = Set(excludingBundleIdentifiers.map { $0.lowercased() })
        // 全部窗口：仅常规应用（Dock 中可见），含最小化、其它桌面与已隐藏窗口；
        // 后台/accessory 进程（loginwindow、MenuBarAgent 等）不进切换器。
        let apps = NSWorkspace.shared.runningApplications.filter { app in
            guard app.activationPolicy == .regular,
                  let bundleID = app.bundleIdentifier?.lowercased() else {
                return false
            }
            return bundleID != ownBundleID && !excluded.contains(bundleID)
        }

        let cgEntries = Self.cgWindowEntries()
        let entries = cgEntries.entries
        let onScreenIDs = cgEntries.onScreenIDs
        let visibleIDs = Self.visibleWindowIDs()

        // 仅向并发任务传递 Sendable 基础值，AX 查询在任务内完成。
        struct AppSeed: Sendable {
            let pid: pid_t
            let name: String
            let bundleID: String?
            let isHidden: Bool
        }
        let seeds = apps.map {
            AppSeed(
                pid: $0.processIdentifier,
                name: $0.localizedName ?? "",
                bundleID: $0.bundleIdentifier,
                isHidden: $0.isHidden
            )
        }
        let cgByPID = Dictionary(grouping: entries, by: \.pid)

        let perApp = await withTaskGroup(of: [WindowDescriptor].self) { group in
            for seed in seeds {
                let appCGEntries = cgByPID[seed.pid] ?? []
                group.addTask {
                    Self.descriptors(
                        pid: seed.pid,
                        appName: seed.name,
                        bundleID: seed.bundleID,
                        appHidden: seed.isHidden,
                        cgEntries: appCGEntries,
                        onScreenIDs: onScreenIDs,
                        visibleIDs: visibleIDs
                    )
                }
            }
            var collected: [[WindowDescriptor]] = []
            for await windows in group {
                collected.append(windows)
            }
            return collected
        }

        // 同一应用多进程时，辅助进程常枚举出标题=应用名的空白窗口；
        // 同 bundle 已有真实标题窗口时，这类条目直接丢弃。
        let all = perApp.flatMap { $0 }
        let bundlesWithRealTitle = Set(all.filter {
            !$0.title.isEmpty && $0.title != $0.appName
        }.compactMap { $0.bundleIdentifier?.lowercased() })
        let filtered = all.filter { window in
            guard let bundle = window.bundleIdentifier?.lowercased(),
                  bundlesWithRealTitle.contains(bundle) else { return true }
            return !window.title.isEmpty && window.title != window.appName
        }
        // 同一应用可能有多个进程（如主进程 + 辅助进程）枚举出同名窗口，
        // 按 bundleID + 标题去重，保留能截图/在屏幕上的那个。
        var byKey: [String: WindowDescriptor] = [:]
        var ordered: [WindowDescriptor] = []
        for window in filtered {
            let key = "\(window.bundleIdentifier?.lowercased() ?? window.appName)|\(window.title)"
            if let existing = byKey[key] {
                let existingScore = (existing.cgWindowID != nil ? 2 : 0) + (existing.isOnScreen ? 1 : 0)
                let score = (window.cgWindowID != nil ? 2 : 0) + (window.isOnScreen ? 1 : 0)
                if score > existingScore {
                    byKey[key] = window
                    if let index = ordered.firstIndex(where: { $0.id == existing.id }) {
                        ordered[index] = window
                    }
                }
            } else {
                byKey[key] = window
                ordered.append(window)
            }
        }
        return Self.sortedForSwitcher(ordered)
    }

    /// 切换器排序：屏幕上可见窗口按 z-order 在前，最小化/其它空间窗口在后。
    nonisolated static func sortedForSwitcher(_ windows: [WindowDescriptor]) -> [WindowDescriptor] {
        windows.sorted { lhs, rhs in
            if lhs.isOnScreen != rhs.isOnScreen {
                return lhs.isOnScreen && !rhs.isOnScreen
            }
            if lhs.isMinimized != rhs.isMinimized {
                return !lhs.isMinimized && rhs.isMinimized
            }
            return lhs.zOrder < rhs.zOrder
        }
    }

    // ------------------------------------------------------------------------
    // 定向窗口操作：激活到特定窗口（核心诉求），以及预览面板上的窗口控制
    // ------------------------------------------------------------------------

    /// 将指定窗口带到最前：取消隐藏、还原最小化、设为主窗口并 Raise，最后激活应用。
    func raise(_ window: WindowDescriptor) {
        guard let app = NSRunningApplication(processIdentifier: window.processIdentifier) else {
            return
        }
        if app.isHidden {
            app.unhide()
        }
        // 无 AX 句柄（CG 补齐条目）时现场匹配一次，否则只能激活应用、窗口不还原。
        let axWindow = window.axWindow?.element ?? Self.matchAXWindow(for: window)
        if let axWindow {
            if window.isMinimized
                || (WindowAccessBridge.copyBoolAttribute(kAXMinimizedAttribute, from: axWindow) ?? false) {
                WindowAccessBridge.setBoolAttribute(kAXMinimizedAttribute, on: axWindow, to: false)
            }
            WindowAccessBridge.setBoolAttribute(kAXMainAttribute, on: axWindow, to: true)
            WindowAccessBridge.setBoolAttribute(kAXFocusedAttribute, on: axWindow, to: true)
            AXUIElementPerformAction(axWindow, kAXRaiseAction as CFString)
        }
        app.activate(options: [.activateAllWindows])
        Self.logger.info("已定向激活窗口: \(window.appName, privacy: .public) / \(window.displayTitle, privacy: .public)")
    }

    /// 按标题/矩形为 CG 条目现场匹配 AX 窗口。
    private static func matchAXWindow(for window: WindowDescriptor) -> AXUIElement? {
        let candidates = axWindowElements(ofApplication: window.processIdentifier)
        var best: AXUIElement?
        var bestScore = Double.greatestFiniteMagnitude
        for candidate in candidates {
            let title = WindowAccessBridge.copyStringAttribute(kAXTitleAttribute, from: candidate) ?? ""
            let frame = axFrame(of: candidate) ?? .zero
            var score = frameDistance(frame, window.frame)
            if !window.title.isEmpty, window.title == title {
                score -= 100_000
            }
            if score < bestScore {
                bestScore = score
                best = candidate
            }
        }
        return best
    }

    func close(_ window: WindowDescriptor) {
        guard let axWindow = window.axWindow?.element,
              let closeButton = Self.copyElementAttribute(kAXCloseButtonAttribute, from: axWindow) else {
            return
        }
        AXUIElementPerformAction(closeButton, kAXPressAction as CFString)
    }

    func minimize(_ window: WindowDescriptor) {
        guard let axWindow = window.axWindow?.element else { return }
        WindowAccessBridge.setBoolAttribute(kAXMinimizedAttribute, on: axWindow, to: true)
    }

    func toggleFullScreen(_ window: WindowDescriptor) {
        guard let axWindow = window.axWindow?.element else { return }
        let current = WindowAccessBridge.copyBoolAttribute("AXFullScreen", from: axWindow) ?? false
        WindowAccessBridge.setBoolAttribute("AXFullScreen", on: axWindow, to: !current)
    }

    func quitApplication(of window: WindowDescriptor) {
        NSRunningApplication(processIdentifier: window.processIdentifier)?.terminate()
    }

    // ------------------------------------------------------------------------
    // CGWindowList 快照（单次扫描，替代逐应用重复扫描）
    // ------------------------------------------------------------------------

    struct CGWindowEntry: Sendable {
        let windowID: CGWindowID
        let pid: pid_t
        let title: String
        let frame: CGRect
        let zOrder: Int
    }

    /// 一次扫描同时得到全部普通窗口条目与当前屏幕可见窗口 ID 集合。
    nonisolated static func cgWindowEntries() -> (entries: [CGWindowEntry], onScreenIDs: Set<CGWindowID>) {
        var onScreenIDs: Set<CGWindowID> = []
        if let onScreen = CGWindowListCopyWindowInfo(
            [.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID
        ) as? [[String: Any]] {
            for info in onScreen {
                if let windowID = info[kCGWindowNumber as String] as? CGWindowID {
                    onScreenIDs.insert(windowID)
                }
            }
        }

        guard let all = CGWindowListCopyWindowInfo(
            [.optionAll, .excludeDesktopElements], kCGNullWindowID
        ) as? [[String: Any]] else {
            return ([], onScreenIDs)
        }

        var entries: [CGWindowEntry] = []
        entries.reserveCapacity(all.count)
        for (index, info) in all.enumerated() {
            guard let windowID = info[kCGWindowNumber as String] as? CGWindowID,
                  let pid = info[kCGWindowOwnerPID as String] as? pid_t,
                  (info[kCGWindowLayer as String] as? Int ?? -1) == 0,
                  // 成熟开源切换器的通用过滤：alpha 与最小尺寸挡掉 1x1/32x32 辅助窗
                  (info[kCGWindowAlpha as String] as? Double ?? 1) > 0.05,
                  let boundsDict = info[kCGWindowBounds as String] as? [String: Any],
                  let frame = CGRect(dictionaryRepresentation: boundsDict as CFDictionary),
                  frame.width >= 60, frame.height >= 40 else {
                continue
            }
            entries.append(CGWindowEntry(
                windowID: windowID,
                pid: pid,
                title: info[kCGWindowName as String] as? String ?? "",
                frame: frame,
                zOrder: index
            ))
        }
        return (entries, onScreenIDs)
    }


    // ------------------------------------------------------------------------
    // 可见窗口集合：参考 AltTab 用 CGSCopyWindowsWithOptionsAndTags 枚举
    // 所有桌面上真正可见的窗口（普通/全屏/其它桌面都在内；最小化、隐藏
    // 应用、已创建但未打开的辅助窗如夸克的分享链接/照片查看器不在内）。
    // ------------------------------------------------------------------------

    private typealias CGSMainConnectionIDFunc = @convention(c) () -> Int32
    private typealias CGSCopyManagedDisplaySpacesFunc = @convention(c) (Int32) -> CFArray?
    private typealias CGSCopyWindowsWithOptionsAndTagsFunc = @convention(c) (
        Int32, UInt32, CFArray, UInt32,
        UnsafeMutablePointer<UInt64>, UnsafeMutablePointer<UInt64>
    ) -> CFArray?

    /// 所有桌面上可见窗口的 ID 集合；私有 API 不可用时返回 nil（不过滤）。
    nonisolated static func visibleWindowIDs() -> Set<CGWindowID>? {
        guard let handle = dlopen(
                "/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight", RTLD_NOW
              ),
              let mainSym = dlsym(handle, "CGSMainConnectionID"),
              let spacesSym = dlsym(handle, "CGSCopyManagedDisplaySpaces"),
              let windowsSym = dlsym(handle, "CGSCopyWindowsWithOptionsAndTags") else {
            return nil
        }
        let cid = unsafeBitCast(mainSym, to: CGSMainConnectionIDFunc.self)()
        let copySpaces = unsafeBitCast(spacesSym, to: CGSCopyManagedDisplaySpacesFunc.self)
        let copyWindows = unsafeBitCast(
            windowsSym, to: CGSCopyWindowsWithOptionsAndTagsFunc.self
        )
        guard let displays = copySpaces(cid) as? [[String: Any]] else { return nil }
        var spaceIDs: [NSNumber] = []
        for display in displays {
            for space in display["Spaces"] as? [[String: Any]] ?? [] {
                if let id = (space["id64"] as? NSNumber) ?? (space["ManagedSpaceID"] as? NSNumber) {
                    spaceIDs.append(id)
                }
            }
        }
        guard !spaceIDs.isEmpty else { return nil }
        var setTags: UInt64 = 0
        var clearTags: UInt64 = 0
        // options 2 = screenSaverLevel1000（AltTab 同款）；不带 invisible 选项，
        // 返回的即真正可见的窗口。
        guard let windows = copyWindows(
            cid, 0, spaceIDs as CFArray, 2, &setTags, &clearTags
        ) as? [NSNumber] else {
            return nil
        }
        return Set(windows.map { CGWindowID($0.uint32Value) })
    }

    /// 当前空间存在可见普通窗口的进程集合（单次扫描，供批量最小化复用）。
    nonisolated static func pidsWithVisibleWindowOnCurrentSpace() -> Set<pid_t> {
        guard let windowList = CGWindowListCopyWindowInfo(
            [.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID
        ) as? [[String: Any]] else {
            return []
        }
        var pids: Set<pid_t> = []
        for info in windowList {
            guard let pid = info[kCGWindowOwnerPID as String] as? pid_t,
                  (info[kCGWindowLayer as String] as? Int ?? -1) == 0,
                  (info[kCGWindowAlpha as String] as? Double ?? 1) > 0.01,
                  let boundsDict = info[kCGWindowBounds as String] as? [String: Any],
                  let bounds = CGRect(dictionaryRepresentation: boundsDict as CFDictionary),
                  bounds.width > 1, bounds.height > 1 else {
                continue
            }
            pids.insert(pid)
        }
        return pids
    }

    // ------------------------------------------------------------------------
    // AX 窗口读取与 AX/CG 匹配
    // ------------------------------------------------------------------------

    private nonisolated static func descriptors(
        for app: NSRunningApplication,
        cgEntries: [CGWindowEntry],
        onScreenIDs: Set<CGWindowID>,
        visibleIDs: Set<CGWindowID>?
    ) -> [WindowDescriptor] {
        descriptors(
            pid: app.processIdentifier,
            appName: app.localizedName ?? "",
            bundleID: app.bundleIdentifier,
            appHidden: app.isHidden,
            cgEntries: cgEntries.filter { $0.pid == app.processIdentifier },
            onScreenIDs: onScreenIDs,
            visibleIDs: visibleIDs
        )
    }

    private nonisolated static func descriptors(
        pid: pid_t,
        appName: String,
        bundleID: String?,
        appHidden: Bool,
        cgEntries: [CGWindowEntry],
        onScreenIDs: Set<CGWindowID>,
        visibleIDs: Set<CGWindowID>?
    ) -> [WindowDescriptor] {
        let axWindows = axWindowElements(ofApplication: pid)
        guard !axWindows.isEmpty else {
            // AX 不可用时退化为 CG 条目（无标题权限时标题为空，但仍可预览与激活应用）；
            // 同样过滤未打开的隐藏辅助窗（与可见窗口同框的标签页保留）。
            let entries: [CGWindowEntry]
            if let visibleIDs, !appHidden {
                let visibleFrames = cgEntries
                    .filter { visibleIDs.contains($0.windowID) }
                    .map(\.frame)
                entries = cgEntries.filter { entry in
                    visibleIDs.contains(entry.windowID)
                        || visibleFrames.contains { frameDistance($0, entry.frame) < 2 }
                }
            } else {
                entries = cgEntries
            }
            return entries.map { entry in
                WindowDescriptor(
                    id: "cg-\(entry.windowID)",
                    cgWindowID: entry.windowID,
                    processIdentifier: pid,
                    appName: appName,
                    bundleIdentifier: bundleID,
                    title: entry.title,
                    frame: entry.frame,
                    isMinimized: false,
                    isOnScreen: onScreenIDs.contains(entry.windowID),
                    zOrder: entry.zOrder,
                    axWindow: nil
                )
            }
        }

        var unmatchedCG = cgEntries
        var result: [WindowDescriptor] = []
        result.reserveCapacity(axWindows.count)

        for (index, axWindow) in axWindows.enumerated() {
            let subrole = WindowAccessBridge.copyStringAttribute(kAXSubroleAttribute, from: axWindow)
            guard subrole == kAXStandardWindowSubrole || subrole == kAXDialogSubrole else {
                continue
            }
            let title = WindowAccessBridge.copyStringAttribute(kAXTitleAttribute, from: axWindow) ?? ""
            let isMinimized = WindowAccessBridge.copyBoolAttribute(kAXMinimizedAttribute, from: axWindow) ?? false
            let frame = axFrame(of: axWindow) ?? .zero

            // 以标题相等为强信号、矩形距离为弱信号，为 AX 窗口匹配 CGWindowID（截图必需）。
            let matchIndex = bestCGMatchIndex(title: title, frame: frame, in: unmatchedCG)
            let matched = matchIndex.map { unmatchedCG.remove(at: $0) }

            result.append(WindowDescriptor(
                id: matched.map { "cg-\($0.windowID)" } ?? "ax-\(pid)-\(index)",
                cgWindowID: matched?.windowID,
                processIdentifier: pid,
                appName: appName,
                bundleIdentifier: bundleID,
                title: title.isEmpty ? (matched?.title ?? "") : title,
                frame: frame == .zero ? (matched?.frame ?? .zero) : frame,
                isMinimized: isMinimized,
                isOnScreen: matched.map { onScreenIDs.contains($0.windowID) } ?? false,
                zOrder: matched?.zOrder ?? (10_000 + index),
                axWindow: AXWindowBox(element: axWindow)
            ))
        }
        // 去掉无 CG 匹配且无标题的 AX 条目：多为后台辅助窗，
        // 展示出来就是一张空白缩略图（与真实窗口重复）。
        if result.contains(where: { !$0.title.isEmpty }) {
            result.removeAll { $0.title.isEmpty }
        }
        // 同标题且矩形大面积重叠的视为同一窗口，只保留有 CG 匹配（能截图）的那个。
        var deduped: [WindowDescriptor] = []
        for candidate in result {
            if let existingIndex = deduped.firstIndex(where: { existing in
                guard !candidate.title.isEmpty, candidate.title == existing.title else {
                    return false
                }
                let intersection = candidate.frame.intersection(existing.frame)
                guard !intersection.isNull, existing.frame.width > 0, existing.frame.height > 0 else {
                    return candidate.frame == existing.frame
                }
                let overlap = intersection.width * intersection.height
                return overlap / (existing.frame.width * existing.frame.height) > 0.3
            }) {
                if deduped[existingIndex].cgWindowID == nil, candidate.cgWindowID != nil {
                    deduped[existingIndex] = candidate
                }
            } else {
                deduped.append(candidate)
            }
        }
        result = deduped

        // CG 补齐仅当该应用没有任何 AX 标准窗口时：有 AX 窗口时，
        // CG 列表里的多余条目多为画中画/辅助窗，追加进来就是空白重复图。
        for entry in unmatchedCG where result.isEmpty {
            let duplicatesExisting = result.contains { existing in
                if !entry.title.isEmpty, entry.title == existing.title {
                    return true
                }
                let intersection = entry.frame.intersection(existing.frame)
                guard !intersection.isNull, existing.frame.width > 0, existing.frame.height > 0 else {
                    return false
                }
                let overlap = intersection.width * intersection.height
                let existingArea = existing.frame.width * existing.frame.height
                return overlap / existingArea > 0.6
            }
            guard !duplicatesExisting else { continue }
            result.append(WindowDescriptor(
                id: "cg-\(entry.windowID)",
                cgWindowID: entry.windowID,
                processIdentifier: pid,
                appName: appName,
                bundleIdentifier: bundleID,
                title: entry.title,
                frame: entry.frame,
                isMinimized: false,
                isOnScreen: onScreenIDs.contains(entry.windowID),
                zOrder: entry.zOrder,
                axWindow: nil
            ))
        }
        // 过滤已创建但未打开的隐藏辅助窗（夸克分享链接/照片查看器、媒体
        // 查看器等）：不在可见集合内。最小化窗口与隐藏应用的窗口保留；
        // 与可见窗口同框的是非活动原生标签页，同样保留。
        if let visibleIDs {
            let visibleFrames = result
                .filter { $0.cgWindowID.map(visibleIDs.contains) ?? false }
                .map(\.frame)
            result.removeAll { window in
                guard let id = window.cgWindowID, !window.isMinimized, !appHidden else {
                    return false
                }
                if visibleIDs.contains(id) { return false }
                return !visibleFrames.contains { frameDistance($0, window.frame) < 2 }
            }
        }
        return sortedForSwitcher(result)
    }

    /// 纯逻辑匹配：返回候选 CG 条目中与 AX 窗口最匹配的下标（供单元测试）。
    nonisolated static func bestCGMatchIndex(
        title: String,
        frame: CGRect,
        in candidates: [CGWindowEntry]
    ) -> Int? {
        guard !candidates.isEmpty else { return nil }
        var bestIndex: Int?
        var bestScore = Double.greatestFiniteMagnitude
        for (index, candidate) in candidates.enumerated() {
            var score = frameDistance(frame, candidate.frame)
            if !title.isEmpty, title == candidate.title {
                score -= 100_000
            }
            if score < bestScore {
                bestScore = score
                bestIndex = index
            }
        }
        // 距离过大且标题不符时视为无匹配，避免把截图错配到别的窗口。
        if bestIndex != nil, bestScore > 400 {
            return nil
        }
        return bestIndex
    }

    private nonisolated static func frameDistance(_ lhs: CGRect, _ rhs: CGRect) -> Double {
        guard lhs != .zero, rhs != .zero else { return 10_000 }
        let dx = Double(abs(lhs.origin.x - rhs.origin.x))
        let dy = Double(abs(lhs.origin.y - rhs.origin.y))
        let dw = Double(abs(lhs.width - rhs.width))
        let dh = Double(abs(lhs.height - rhs.height))
        return dx + dy + dw + dh
    }

    private nonisolated static func axWindowElements(ofApplication pid: pid_t) -> [AXUIElement] {
        let appElement = AXUIElementCreateApplication(pid)
        // 给无响应的应用设短超时，避免单个卡死应用拖住整个预览/切换器。
        AXUIElementSetMessagingTimeout(appElement, 0.35)
        var windowsRef: CFTypeRef?
        let status = AXUIElementCopyAttributeValue(appElement, kAXWindowsAttribute as CFString, &windowsRef)
        guard status == .success, let windows = windowsRef as? [AXUIElement] else {
            return []
        }
        return windows
    }

    private nonisolated static func axFrame(of element: AXUIElement) -> CGRect? {
        var positionRef: CFTypeRef?
        var sizeRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXPositionAttribute as CFString, &positionRef) == .success,
              AXUIElementCopyAttributeValue(element, kAXSizeAttribute as CFString, &sizeRef) == .success,
              let positionRef, let sizeRef,
              CFGetTypeID(positionRef) == AXValueGetTypeID(),
              CFGetTypeID(sizeRef) == AXValueGetTypeID() else {
            return nil
        }
        var position = CGPoint.zero
        var size = CGSize.zero
        guard AXValueGetValue(positionRef as! AXValue, .cgPoint, &position),
              AXValueGetValue(sizeRef as! AXValue, .cgSize, &size) else {
            return nil
        }
        return CGRect(origin: position, size: size)
    }

    // ------------------------------------------------------------------------
    // AX 属性原语（字符串/布尔读写共用 WindowAccessBridge）
    // ------------------------------------------------------------------------

    private nonisolated static func copyElementAttribute(_ attribute: String, from element: AXUIElement) -> AXUIElement? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success,
              let value, CFGetTypeID(value) == AXUIElementGetTypeID() else {
            return nil
        }
        return (value as! AXUIElement)
    }

}

// ============================================================================
// 实时缩略图捕获（ScreenCaptureKit 单帧截图，降采样 + 节流 + 缓存）
// ============================================================================

/// SCWindow 的并发桥接包装（ScreenCaptureKit 对象本身线程安全，但未标注 Sendable）。
private struct SCWindowBox: @unchecked Sendable {
    let window: SCWindow
}

/// CGImage 的并发桥接包装。
private struct CGImageBox: @unchecked Sendable {
    let image: CGImage?
}

@MainActor
final class WindowThumbnailService {
    private static let logger = Logger(subsystem: "com.winstonlab.velto", category: "WindowThumbnail")

    /// 缩略图最大边长（像素）。预览面板显示宽度约 220pt，2x 下 440px 足够清晰，
    /// 相比全分辨率截图可大幅降低 GPU/内存开销。
    nonisolated static let maxThumbnailPixelWidth = 440

    private var cachedSCWindows: [CGWindowID: SCWindow] = [:]
    private var cacheTimestamp: Date = .distantPast
    /// 缩略图帧缓存（带时间戳）：重复悬停同一应用时先秒显缓存帧，再异步刷新。
    private var imageCache: [CGWindowID: (image: CGImage, capturedAt: Date)] = [:]
    private static let imageCacheTTL: TimeInterval = 15
    private static let imageCacheLimit = 80

    /// 立即返回未过期缓存帧（不触发捕获），用于面板首帧秒显。
    func cachedThumbnails(for windows: [WindowDescriptor]) -> [CGWindowID: CGImage] {
        let now = Date()
        var result: [CGWindowID: CGImage] = [:]
        for window in windows {
            guard let windowID = window.cgWindowID,
                  let entry = imageCache[windowID],
                  now.timeIntervalSince(entry.capturedAt) <= Self.imageCacheTTL else {
                continue
            }
            result[windowID] = entry.image
        }
        return result
    }

    /// 是否已获得屏幕录制权限（实时预览与窗口标题需要；无权限时降级为图标+标题占位）。
    var hasScreenCapturePermission: Bool {
        CGPreflightScreenCaptureAccess()
    }

    @discardableResult
    func requestScreenCapturePermission() -> Bool {
        CGRequestScreenCaptureAccess()
    }

    /// 捕获一组窗口的当前画面。最小化/无权限/捕获失败的窗口返回缓存或缺席，调用方显示占位图。
    func captureThumbnails(for windows: [WindowDescriptor]) async -> [CGWindowID: CGImage] {
        guard hasScreenCapturePermission else { return cachedThumbnails(for: windows) }
        let capturable = windows.filter { $0.cgWindowID != nil }
        guard !capturable.isEmpty else { return cachedThumbnails(for: windows) }

        await refreshSCWindowCacheIfNeeded()

        // 并发捕获但限制在途数量，避免窗口很多时瞬间打满 WindowServer。
        let maxConcurrent = 4
        var results: [CGWindowID: CGImage] = [:]
        var index = 0
        while index < capturable.count {
            let batch = Array(capturable[index..<min(index + maxConcurrent, capturable.count)])
            index += batch.count
            let batchResults = await withTaskGroup(of: (CGWindowID, CGImageBox).self) { group in
                for window in batch {
                    guard let windowID = window.cgWindowID else { continue }
                    let frame = window.frame
                    let box = cachedSCWindows[windowID].map { SCWindowBox(window: $0) }
                    let minimized = window.isMinimized
                    group.addTask {
                        var image: CGImage?
                        if let box, !minimized {
                            image = await Self.capture(scWindow: box.window, frame: frame)
                        }
                        if image == nil {
                            // DockDoor 同款兜底：CGWindowListCreateImage 对最小化/
                            // 离屏窗口也能拿到最后一帧。
                            image = Self.captureViaCGWindowList(windowID: windowID)
                        }
                        return (windowID, CGImageBox(image: image))
                    }
                }
                var collected: [(CGWindowID, CGImageBox)] = []
                for await item in group {
                    collected.append(item)
                }
                return collected
            }
            for (windowID, box) in batchResults {
                if let image = box.image {
                    results[windowID] = image
                    imageCache[windowID] = (image, Date())
                }
            }
            if Task.isCancelled { break }
        }
        // 合并缓存：本轮未捕获到的窗口沿用上一帧，画面不闪烁。
        for (windowID, image) in cachedThumbnails(for: windows) where results[windowID] == nil {
            results[windowID] = image
        }
        pruneImageCache()
        return results
    }

    private func pruneImageCache() {
        // 按 TTL 与数量上限清理：保留最近捕获的帧，跨应用重复悬停也能秒显。
        let now = Date()
        imageCache = imageCache.filter { now.timeIntervalSince($0.value.capturedAt) <= Self.imageCacheTTL }
        if imageCache.count > Self.imageCacheLimit {
            let sorted = imageCache.sorted { $0.value.capturedAt > $1.value.capturedAt }
            imageCache = Dictionary(uniqueKeysWithValues: Array(sorted.prefix(Self.imageCacheLimit)))
        }
    }

    private func refreshSCWindowCacheIfNeeded() async {
        // SCShareableContent 枚举成本较高，2 秒内复用。
        guard Date().timeIntervalSince(cacheTimestamp) > 2 else { return }
        do {
            let content = try await SCShareableContent.excludingDesktopWindows(
                false, onScreenWindowsOnly: false
            )
            cachedSCWindows = Dictionary(
                uniqueKeysWithValues: content.windows.map { ($0.windowID, $0) }
            )
            cacheTimestamp = Date()
        } catch {
            Self.logger.warning("SCShareableContent 获取失败: \(error.localizedDescription, privacy: .public)")
        }
    }

    private nonisolated static func captureViaCGWindowList(windowID: CGWindowID) -> CGImage? {
        guard let image = CGWindowListCreateImage(
            .null, .optionIncludingWindow, windowID,
            [.boundsIgnoreFraming, .bestResolution]
        ) else { return nil }
        // 降采样到缩略图宽度，避免全分辨率帧占内存。
        let targetWidth = min(maxThumbnailPixelWidth, image.width)
        guard targetWidth < image.width else { return image }
        let scale = Double(targetWidth) / Double(image.width)
        let targetHeight = max(1, Int(Double(image.height) * scale))
        guard let context = CGContext(
            data: nil, width: targetWidth, height: targetHeight,
            bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return image }
        context.interpolationQuality = .medium
        context.draw(image, in: CGRect(x: 0, y: 0, width: targetWidth, height: targetHeight))
        return context.makeImage() ?? image
    }

    private nonisolated static func capture(scWindow: SCWindow, frame: CGRect) async -> CGImage? {
        let filter = SCContentFilter(desktopIndependentWindow: scWindow)
        let configuration = SCStreamConfiguration()
        let aspect = frame.height > 0 ? frame.width / frame.height : 16.0 / 10.0
        let width = min(maxThumbnailPixelWidth, max(160, Int(frame.width)))
        configuration.width = width
        configuration.height = max(90, Int(Double(width) / max(aspect, 0.2)))
        configuration.showsCursor = false
        configuration.captureResolution = .nominal
        do {
            return try await SCScreenshotManager.captureImage(
                contentFilter: filter, configuration: configuration
            )
        } catch {
            return nil
        }
    }
}
