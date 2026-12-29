// [INPUT]: 依赖 SwiftUI、AppKit (NSImage) 与 Core/WindowCatalog (WindowDescriptor)
// [OUTPUT]: 提供窗口缩略图卡片、Dock 悬停预览条、Alt+Tab 切换器视图，以及可单测的布局/选择/过滤纯逻辑
// [POS]: UI 模块的窗口预览界面层，由 DockPreviewController 与 AltTabSwitcherController 以 NSPanel 承载
// [PROTOCOL]: Update this header on change, then check GEMINI.md

import AppKit
import SwiftUI

// ============================================================================
// 纯逻辑：布局尺寸、切换选择、搜索过滤、Dock 方位判定（零副作用，支持单元测试）
// ============================================================================

enum DockEdge: Sendable, Equatable {
    case bottom
    case left
    case right
}

enum WindowPreviewLayout {
    /// 当前卡片宽度，由设置中的缩略图大小同步（默认中号 216）。
    nonisolated(unsafe) static var cardWidth: CGFloat = 216
    static var cardThumbnailHeight: CGFloat { cardWidth * 128 / 216 }
    static let cardSpacing: CGFloat = 10
    static let panelPadding: CGFloat = 12
    static let headerHeight: CGFloat = 26

    /// 预览条面板尺寸：横向排列卡片，超出屏幕可用宽度时封顶（内部横向滚动）。
    static func previewPanelSize(windowCount: Int, maxWidth: CGFloat) -> CGSize {
        let count = max(windowCount, 1)
        let contentWidth = CGFloat(count) * cardWidth + CGFloat(count - 1) * cardSpacing
        let width = min(contentWidth + panelPadding * 2, maxWidth)
        let height = headerHeight + cardThumbnailHeight + 34 + panelPadding * 2
        return CGSize(width: width, height: height)
    }

    /// 切换器面板尺寸：按列数网格排列，行数随窗口数增长并封顶。
    static func switcherPanelSize(windowCount: Int, maxSize: CGSize) -> CGSize {
        let columns = switcherColumns(windowCount: windowCount, maxWidth: maxSize.width)
        let rows = max(1, Int(ceil(Double(max(windowCount, 1)) / Double(columns))))
        let width = CGFloat(columns) * cardWidth + CGFloat(columns - 1) * cardSpacing + panelPadding * 2
        let rowHeight = cardThumbnailHeight + 34
        let height = CGFloat(rows) * rowHeight + CGFloat(rows - 1) * cardSpacing
            + headerHeight + panelPadding * 2
        return CGSize(width: min(width, maxSize.width), height: min(height, maxSize.height))
    }

    static func switcherColumns(windowCount: Int, maxWidth: CGFloat) -> Int {
        let fit = Int((maxWidth - panelPadding * 2 + cardSpacing) / (cardWidth + cardSpacing))
        return max(1, min(max(windowCount, 1), max(fit, 1), 6))
    }

    /// 根据 Dock 图标在屏幕中的位置判定 Dock 所在边（Quartz 坐标，左上原点）。
    static func dockEdge(itemFrame: CGRect, screenFrame: CGRect) -> DockEdge {
        let distanceToBottom = screenFrame.maxY - itemFrame.maxY
        let distanceToLeft = itemFrame.minX - screenFrame.minX
        let distanceToRight = screenFrame.maxX - itemFrame.maxX
        if distanceToLeft < distanceToBottom, distanceToLeft <= distanceToRight {
            return .left
        }
        if distanceToRight < distanceToBottom {
            return .right
        }
        return .bottom
    }
}

enum SwitcherSelection {
    /// 循环移动选择下标；count 为 0 时返回 0。
    static func moved(current: Int, count: Int, reverse: Bool) -> Int {
        guard count > 0 else { return 0 }
        let delta = reverse ? -1 : 1
        return (current + delta + count) % count
    }

    /// 切换器打开时的初始选择：第二个窗口（上一个使用的窗口），只有一个时选它本身。
    static func initialIndex(count: Int, reverse: Bool) -> Int {
        guard count > 1 else { return 0 }
        return reverse ? count - 1 : 1
    }

    /// 按应用名/窗口标题过滤（大小写不敏感，空查询返回全部）。
    static func filtered(_ windows: [WindowDescriptor], query: String) -> [WindowDescriptor] {
        let trimmed = query.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return windows }
        return windows.filter {
            $0.appName.localizedCaseInsensitiveContains(trimmed)
                || $0.title.localizedCaseInsensitiveContains(trimmed)
        }
    }
}

// ============================================================================
// 可观察模型（面板内容状态）
// ============================================================================

@MainActor
@Observable
final class WindowPreviewModel {
    var appName: String = ""
    var windows: [WindowDescriptor] = []
    /// 键盘导航选中下标，-1 表示未选中。
    var selectedIndex: Int = -1
    var thumbnails: [CGWindowID: CGImage] = [:]
    var hasScreenCapturePermission: Bool = true
}

@MainActor
@Observable
final class WindowSwitcherModel {
    var windows: [WindowDescriptor] = []
    var thumbnails: [CGWindowID: CGImage] = [:]
    var selectedIndex: Int = 0
    var query: String = ""
    var groupByApp: Bool = true

    var visibleWindows: [WindowDescriptor] {
        SwitcherSelection.filtered(windows, query: query)
    }

    var selectedWindow: WindowDescriptor? {
        let visible = visibleWindows
        guard visible.indices.contains(selectedIndex) else { return visible.first }
        return visible[selectedIndex]
    }
}

// ============================================================================
// 窗口缩略图卡片
// ============================================================================

struct WindowThumbnailCard: View {
    let window: WindowDescriptor
    let thumbnail: CGImage?
    let isSelected: Bool
    let showsControls: Bool
    var onSelect: () -> Void
    var onHover: (() -> Void)?
    var onClose: (() -> Void)?
    var onMinimize: (() -> Void)?
    var onFullScreen: (() -> Void)?
    var onQuit: (() -> Void)?

    @State private var isHovering = false

    var body: some View {
        VStack(spacing: 6) {
            ZStack(alignment: .topLeading) {
                thumbnailView
                    .frame(width: WindowPreviewLayout.cardWidth, height: WindowPreviewLayout.cardThumbnailHeight)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                    .overlay(
                        RoundedRectangle(cornerRadius: 8)
                            .strokeBorder(
                                isSelected ? Color.accentColor : Color.white.opacity(0.14),
                                lineWidth: isSelected ? 2.5 : 1
                            )
                    )

                if showsControls, isHovering {
                    HStack(spacing: 5) {
                        controlButton(symbol: "xmark", help: L10n.t("Close window", "关闭窗口"), action: onClose)
                        controlButton(symbol: "minus", help: L10n.t("Minimize window", "最小化窗口"), action: onMinimize)
                        controlButton(symbol: "arrow.up.left.and.arrow.down.right", help: L10n.t("Toggle full screen", "全屏切换"), action: onFullScreen)
                        controlButton(symbol: "power", help: L10n.t("Quit app", "退出应用"), action: onQuit)
                    }
                    .padding(6)
                }

                if window.isMinimized {
                    Text(L10n.t("Minimized", "已最小化"))
                        .font(.caption2)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(.black.opacity(0.55), in: Capsule())
                        .foregroundStyle(.white)
                        .padding(6)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                }
            }

            HStack(spacing: 5) {
                if let icon = appIcon {
                    Image(nsImage: icon)
                        .resizable()
                        .frame(width: 16, height: 16)
                }
                Text(window.displayTitle)
                    .font(.caption)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Spacer(minLength: 0)
            }
            .frame(width: WindowPreviewLayout.cardWidth)
        }
        .padding(6)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(isSelected ? Color.accentColor.opacity(0.18) : Color.clear)
        )
        .contentShape(Rectangle())
        .onTapGesture { onSelect() }
        .onHover { hovering in
            isHovering = hovering
            if hovering { onHover?() }
        }
    }

    @ViewBuilder
    private var thumbnailView: some View {
        if let thumbnail {
            Image(decorative: thumbnail, scale: 2)
                .resizable()
                .aspectRatio(contentMode: .fill)
        } else {
            ZStack {
                Color(nsColor: .windowBackgroundColor).opacity(0.6)
                if let icon = appIcon {
                    Image(nsImage: icon)
                        .resizable()
                        .frame(width: 56, height: 56)
                        .opacity(0.9)
                }
            }
        }
    }

    private var appIcon: NSImage? {
        guard let app = NSRunningApplication(processIdentifier: window.processIdentifier),
              let icon = app.icon else {
            return nil
        }
        return icon
    }

    @ViewBuilder
    private func controlButton(symbol: String, help: String, action: (() -> Void)?) -> some View {
        if let action {
            Button {
                action()
            } label: {
                Image(systemName: symbol)
                    .font(.system(size: 9, weight: .bold))
                    .frame(width: 18, height: 18)
                    .background(.black.opacity(0.55), in: Circle())
                    .foregroundStyle(.white)
            }
            .buttonStyle(.plain)
            .help(help)
        }
    }
}

// ============================================================================
// Dock 悬停预览条
// ============================================================================

struct DockWindowPreviewView: View {
    @Bindable var model: WindowPreviewModel
    var onSelect: (WindowDescriptor) -> Void
    var onClose: (WindowDescriptor) -> Void
    var onMinimize: (WindowDescriptor) -> Void
    var onFullScreen: (WindowDescriptor) -> Void
    var onQuit: (WindowDescriptor) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Text(model.appName)
                    .font(.subheadline.weight(.semibold))
                Text(L10n.t("\(model.windows.count) windows", "\(model.windows.count) 个窗口"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                if !model.hasScreenCapturePermission {
                    Text(L10n.t("Enable Screen Recording for live previews", "开启屏幕录制可显示实时画面"))
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
            .frame(height: WindowPreviewLayout.headerHeight - 8)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: WindowPreviewLayout.cardSpacing) {
                    ForEach(Array(model.windows.enumerated()), id: \.element.id) { index, window in
                        WindowThumbnailCard(
                            window: window,
                            thumbnail: window.cgWindowID.flatMap { model.thumbnails[$0] },
                            isSelected: index == model.selectedIndex,
                            showsControls: true,
                            onSelect: { onSelect(window) },
                            onClose: { onClose(window) },
                            onMinimize: { onMinimize(window) },
                            onFullScreen: { onFullScreen(window) },
                            onQuit: { onQuit(window) }
                        )
                    }
                }
            }
        }
        .padding(WindowPreviewLayout.panelPadding)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16))
        .overlay(
            RoundedRectangle(cornerRadius: 16)
                .strokeBorder(Color.white.opacity(0.12), lineWidth: 1)
        )
    }
}

// ============================================================================
// Alt+Tab 窗口切换器
// ============================================================================

struct WindowSwitcherView: View {
    @Bindable var model: WindowSwitcherModel
    var onSelect: (WindowDescriptor) -> Void
    var onHoverIndex: (Int) -> Void

    private struct WindowGroup {
        let appName: String
        let icon: NSImage?
        let items: [(index: Int, window: WindowDescriptor)]
    }

    /// 可见窗口按应用分组（顺序与模型一致，选中下标保持全局）。
    private var groupedWindows: [WindowGroup] {
        guard model.groupByApp else {
            let items = model.visibleWindows.enumerated().map { (index: $0.offset, window: $0.element) }
            return items.isEmpty ? [] : [WindowGroup(appName: "", icon: nil, items: items)]
        }
        var order: [String] = []
        var buckets: [String: [(index: Int, window: WindowDescriptor)]] = [:]
        for (index, window) in model.visibleWindows.enumerated() {
            if buckets[window.appName] == nil {
                order.append(window.appName)
            }
            buckets[window.appName, default: []].append((index, window))
        }
        return order.map { appName in
            let items = buckets[appName] ?? []
            let icon = items.first.flatMap {
                NSRunningApplication(processIdentifier: $0.window.processIdentifier)?.icon
            }
            return WindowGroup(appName: appName, icon: icon, items: items)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "rectangle.stack")
                    .foregroundStyle(.secondary)
                if model.query.isEmpty {
                    Text(L10n.t("Switch windows · type to search · release to confirm", "切换窗口 · 输入文字搜索 · 松开确认"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    Text(L10n.t("Search: \(model.query)", "搜索：\(model.query)"))
                        .font(.caption.weight(.medium))
                }
                Spacer()
                Text(L10n.t("\(model.visibleWindows.count) windows", "\(model.visibleWindows.count) 个窗口"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .frame(height: WindowPreviewLayout.headerHeight - 8)

            if model.visibleWindows.isEmpty {
                Text(L10n.t("No matching windows", "没有匹配的窗口"))
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, minHeight: 80)
            } else {
                ScrollView(.vertical, showsIndicators: false) {
                    LazyVStack(alignment: .leading, spacing: 10) {
                        ForEach(groupedWindows, id: \.appName) { group in
                            VStack(alignment: .leading, spacing: 6) {
                                if !group.appName.isEmpty {
                                HStack(spacing: 5) {
                                    if let icon = group.icon {
                                        Image(nsImage: icon)
                                            .resizable()
                                            .frame(width: 15, height: 15)
                                    }
                                    Text(group.appName)
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(.secondary)
                                }
                                }
                                LazyVGrid(
                                    columns: [GridItem(
                                        .adaptive(minimum: WindowPreviewLayout.cardWidth + 12),
                                        spacing: WindowPreviewLayout.cardSpacing
                                    )],
                                    spacing: WindowPreviewLayout.cardSpacing
                                ) {
                                    ForEach(group.items, id: \.window.id) { item in
                                        WindowThumbnailCard(
                                            window: item.window,
                                            thumbnail: item.window.cgWindowID.flatMap { model.thumbnails[$0] },
                                            isSelected: item.index == model.selectedIndex,
                                            showsControls: false,
                                            onSelect: { onSelect(item.window) },
                                            onHover: { onHoverIndex(item.index) }
                                        )
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
        .padding(WindowPreviewLayout.panelPadding)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 18))
        .overlay(
            RoundedRectangle(cornerRadius: 18)
                .strokeBorder(Color.white.opacity(0.12), lineWidth: 1)
        )
    }
}
