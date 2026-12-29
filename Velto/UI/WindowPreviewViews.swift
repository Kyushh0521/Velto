// [INPUT]: 依赖 SwiftUI、AppKit (NSImage) 与 Core/WindowCatalog (WindowDescriptor)
// [OUTPUT]: 提供窗口缩略图卡片、Dock 悬停预览条、Alt+Tab 切换器视图，以及可单测的布局/选择纯逻辑
// [POS]: UI 模块的窗口预览界面层，由 DockPreviewController 与 AltTabSwitcherController 以 NSPanel 承载
// [PROTOCOL]: Update this header on change, then check GEMINI.md

import AppKit
import SwiftUI

// ============================================================================
// 纯逻辑：布局尺寸、切换选择、Dock 方位判定（零副作用，支持单元测试）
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

    /// 单个预览框的高度上限：竖长窗口按比例缩窄，而不是无限拉高面板。
    static var maxThumbnailHeight: CGFloat { cardWidth * 0.85 }

    /// 为单个窗口规划符合其当前大小的边框：按窗口真实宽高比等比缩放，
    /// 完整落入 cardWidth × maxThumbnailHeight 上限内；极端比例钳制宽高比，
    /// 画面在框内居中留白，永不裁切。
    static func thumbnailFrameSize(windowFrame: CGRect) -> CGSize {
        guard windowFrame.width > 0, windowFrame.height > 0 else {
            return CGSize(width: cardWidth, height: cardThumbnailHeight)
        }
        let aspect = min(max(windowFrame.width / windowFrame.height, 0.45), 2.8)
        let width = min(cardWidth, maxThumbnailHeight * aspect)
        return CGSize(width: width, height: width / aspect)
    }

    /// 预览条面板尺寸：总宽为各窗口边框宽之和，总高由最高边框决定，
    /// 随窗口实际大小动态分配；超出屏幕可用宽度时封顶（内部横向滚动）。
    static func previewPanelSize(windowFrames: [CGRect], maxWidth: CGFloat) -> CGSize {
        let frames = windowFrames.isEmpty ? [CGRect.zero] : windowFrames
        let sizes = frames.map(thumbnailFrameSize)
        // 每张卡片在边框外还有 6pt 内边距。
        let contentWidth = sizes.reduce(0) { $0 + $1.width + 12 }
            + CGFloat(sizes.count - 1) * cardSpacing
        let width = min(contentWidth + panelPadding * 2, maxWidth)
        let maxFrameHeight = sizes.map(\.height).max() ?? cardThumbnailHeight
        let height = headerHeight + maxFrameHeight + 34 + panelPadding * 2
        return CGSize(width: width, height: height)
    }

    /// 卡片外框宽：缩略图宽 + 卡片左右内边距。
    static var cardOuterWidth: CGFloat { cardWidth + 12 }

    /// 切换器面板尺寸：最多 4 列、最多显示 3 行，宽度随列数、高度随行数
    /// 自动增长；超过 3 行的部分不显示，切换选中时自动滚动定位到那一行。
    static func switcherPanelSize(windowCount: Int, maxSize: CGSize) -> CGSize {
        let columns = switcherColumns(windowCount: windowCount, maxWidth: maxSize.width)
        let rows = min(3, max(1, Int(ceil(Double(max(windowCount, 1)) / Double(columns)))))
        let width = CGFloat(columns) * cardOuterWidth + CGFloat(columns - 1) * cardSpacing
            + panelPadding * 2
        let rowHeight = cardThumbnailHeight + 34
        let height = CGFloat(rows) * rowHeight + CGFloat(rows - 1) * cardSpacing
            + headerHeight + panelPadding * 2
        return CGSize(width: min(width, maxSize.width), height: min(height, maxSize.height))
    }

    static func switcherColumns(windowCount: Int, maxWidth: CGFloat) -> Int {
        let fit = Int((maxWidth - panelPadding * 2 + cardSpacing) / (cardOuterWidth + cardSpacing))
        return max(1, min(max(windowCount, 1), max(fit, 1), 4))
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

    var selectedWindow: WindowDescriptor? {
        let visible = windows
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
    /// 该窗口专属边框尺寸（按窗口宽高比规划）；nil 时用统一固定框（切换器网格）。
    var frameSize: CGSize? = nil
    var onSelect: () -> Void
    var onHover: (() -> Void)?
    var onClose: (() -> Void)?
    var onMinimize: (() -> Void)?
    var onFullScreen: (() -> Void)?
    var onQuit: (() -> Void)?

    @State private var isHovering = false

    private var resolvedFrameSize: CGSize {
        frameSize ?? CGSize(
            width: WindowPreviewLayout.cardWidth,
            height: WindowPreviewLayout.cardThumbnailHeight
        )
    }

    var body: some View {
        VStack(spacing: 6) {
            ZStack(alignment: .topLeading) {
                thumbnailView
                    .frame(width: resolvedFrameSize.width, height: resolvedFrameSize.height)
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
                        controlButton(symbol: "xmark", color: Color(red: 1, green: 0.37, blue: 0.34), help: L10n.t("Close window", "关闭窗口"), action: onClose)
                        controlButton(symbol: "minus", color: Color(red: 1, green: 0.74, blue: 0.18), help: L10n.t("Minimize window", "最小化窗口"), action: onMinimize)
                        controlButton(symbol: "arrow.up.left.and.arrow.down.right", color: Color(red: 0.16, green: 0.78, blue: 0.25), help: L10n.t("Toggle full screen", "全屏切换"), action: onFullScreen)
                        controlButton(symbol: "power", color: Color(red: 0.55, green: 0.55, blue: 0.58), help: L10n.t("Quit app", "退出应用"), action: onQuit)
                    }
                    .padding(6)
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
            .frame(width: resolvedFrameSize.width)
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
            ZStack {
                Color(nsColor: .windowBackgroundColor).opacity(0.6)
                Image(decorative: thumbnail, scale: 2)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(width: resolvedFrameSize.width, height: resolvedFrameSize.height)
            }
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
    private func controlButton(symbol: String, color: Color, help: String, action: (() -> Void)?) -> some View {
        if let action {
            Button {
                action()
            } label: {
                Image(systemName: symbol)
                    .font(.system(size: 9, weight: .bold))
                    .frame(width: 18, height: 18)
                    // macOS 26 Liquid Glass 风格：毛玻璃底 + 半透明彩色 + 高光描边
                    .background(.ultraThinMaterial, in: Circle())
                    .background(color.opacity(0.72), in: Circle())
                    .overlay(
                        Circle().strokeBorder(
                            LinearGradient(
                                colors: [.white.opacity(0.75), .white.opacity(0.15)],
                                startPoint: .top, endPoint: .bottom
                            ),
                            lineWidth: 0.75
                        )
                    )
                    .shadow(color: .black.opacity(0.18), radius: 2, y: 1)
                    .foregroundStyle(.black.opacity(0.82))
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
                HStack(alignment: .center, spacing: WindowPreviewLayout.cardSpacing) {
                    ForEach(Array(model.windows.enumerated()), id: \.element.id) { index, window in
                        WindowThumbnailCard(
                            window: window,
                            thumbnail: window.cgWindowID.flatMap { model.thumbnails[$0] },
                            isSelected: index == model.selectedIndex,
                            showsControls: true,
                            frameSize: WindowPreviewLayout.thumbnailFrameSize(windowFrame: window.frame),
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


    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "rectangle.stack")
                    .foregroundStyle(.secondary)
                Text(L10n.t("Switch windows · release to confirm", "切换窗口 · 松开确认"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                Text(L10n.t("\(model.windows.count) windows", "\(model.windows.count) 个窗口"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .frame(height: WindowPreviewLayout.headerHeight - 8)

            if model.windows.isEmpty {
                Text(L10n.t("No windows", "没有窗口"))
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, minHeight: 80)
            } else {
                ScrollViewReader { proxy in
                ScrollView(.vertical, showsIndicators: false) {
                    LazyVGrid(
                        columns: [GridItem(
                            .adaptive(minimum: WindowPreviewLayout.cardOuterWidth),
                            spacing: WindowPreviewLayout.cardSpacing,
                            alignment: .top
                        )],
                        spacing: WindowPreviewLayout.cardSpacing
                    ) {
                        ForEach(Array(model.windows.enumerated()), id: \.element.id) { index, window in
                            WindowThumbnailCard(
                                window: window,
                                thumbnail: window.cgWindowID.flatMap { model.thumbnails[$0] },
                                isSelected: index == model.selectedIndex,
                                showsControls: false,
                                onSelect: { onSelect(window) },
                                onHover: { onHoverIndex(index) }
                            )
                            .id(window.id)
                        }
                    }
                    .scrollTargetLayout()
                }
                // 滚轮按行滚动，步长与行高一致，不再一点点挪。
                .scrollTargetBehavior(.viewAligned)
                // 选中未显示的窗口（如第二行）时自动滚动到可见位置。
                .onChange(of: model.selectedIndex) { _, newIndex in
                    guard model.windows.indices.contains(newIndex) else { return }
                    withAnimation(.easeOut(duration: 0.15)) {
                        proxy.scrollTo(model.windows[newIndex].id, anchor: .center)
                    }
                }
                .onAppear {
                    guard model.windows.indices.contains(model.selectedIndex) else { return }
                    proxy.scrollTo(model.windows[model.selectedIndex].id, anchor: .center)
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
