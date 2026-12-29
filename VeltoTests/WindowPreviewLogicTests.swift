// [INPUT]: 依赖 XCTest 与 Velto 主模块的 WindowPreviewLayout、SwitcherSelection、WindowCatalog 纯逻辑
// [OUTPUT]: 验证预览布局尺寸、Dock 方位判定、切换器选择循环/初始下标与 AX-CG 窗口匹配
// [POS]: VeltoTests 的窗口预览逻辑测试集
// [PROTOCOL]: Update this header on change, then check GEMINI.md

import CoreGraphics
import XCTest
@testable import Velto

final class WindowPreviewLogicTests: XCTestCase {

    // MARK: - 布局

    func testPreviewPanelWidthGrowsWithWindowCountAndCapsAtMaxWidth() {
        let frame = CGRect(x: 0, y: 0, width: 1280, height: 800)
        let one = WindowPreviewLayout.previewPanelSize(windowFrames: [frame], maxWidth: 1400)
        let three = WindowPreviewLayout.previewPanelSize(
            windowFrames: [frame, frame, frame], maxWidth: 1400
        )
        let many = WindowPreviewLayout.previewPanelSize(
            windowFrames: Array(repeating: frame, count: 20), maxWidth: 900
        )
        XCTAssertLessThan(one.width, three.width)
        XCTAssertEqual(many.width, 900)
        XCTAssertEqual(one.height, three.height)
    }

    func testThumbnailFrameMatchesWindowAspectAndPanelSizeIsDynamic() {
        // 宽窗口：框宽拉满，高度按比例。
        let wide = WindowPreviewLayout.thumbnailFrameSize(
            windowFrame: CGRect(x: 0, y: 0, width: 1600, height: 900)
        )
        XCTAssertEqual(wide.width, WindowPreviewLayout.cardWidth, accuracy: 0.5)
        XCTAssertEqual(wide.width / wide.height, 1600.0 / 900.0, accuracy: 0.01)
        // 竖长窗口：框高封顶，宽度按比例缩窄，比例不变。
        let tall = WindowPreviewLayout.thumbnailFrameSize(
            windowFrame: CGRect(x: 0, y: 0, width: 500, height: 1000)
        )
        XCTAssertEqual(tall.height, WindowPreviewLayout.maxThumbnailHeight, accuracy: 0.5)
        XCTAssertEqual(tall.width / tall.height, 0.5, accuracy: 0.01)
        // 面板总高由最高框决定：混入竖长窗口后变高。
        let wideOnly = WindowPreviewLayout.previewPanelSize(
            windowFrames: [CGRect(x: 0, y: 0, width: 1600, height: 900)], maxWidth: 1400
        )
        let mixed = WindowPreviewLayout.previewPanelSize(
            windowFrames: [
                CGRect(x: 0, y: 0, width: 1600, height: 900),
                CGRect(x: 0, y: 0, width: 500, height: 1000),
            ],
            maxWidth: 1400
        )
        XCTAssertGreaterThan(mixed.height, wideOnly.height)
        XCTAssertGreaterThan(mixed.width, wideOnly.width)
    }

    func testSwitcherColumnsCappedAtSixAndFitWidth() {
        XCTAssertEqual(WindowPreviewLayout.switcherColumns(windowCount: 3, maxWidth: 2000), 3)
        XCTAssertEqual(WindowPreviewLayout.switcherColumns(windowCount: 30, maxWidth: 2000), 4)
        XCTAssertEqual(WindowPreviewLayout.switcherColumns(windowCount: 30, maxWidth: 500), 2)
        XCTAssertEqual(WindowPreviewLayout.switcherColumns(windowCount: 0, maxWidth: 500), 1)
    }

    func testSwitcherPanelGrowsWithWindowCountUpToFourColumns() {
        let maxSize = CGSize(width: 2000, height: 1200)
        let three = WindowPreviewLayout.switcherPanelSize(windowCount: 3, maxSize: maxSize)
        let four = WindowPreviewLayout.switcherPanelSize(windowCount: 4, maxSize: maxSize)
        let five = WindowPreviewLayout.switcherPanelSize(windowCount: 5, maxSize: maxSize)
        // 4 个窗口一排排满：比 3 个更宽、等高；第 5 个换到第二行：等宽、更高。
        XCTAssertGreaterThan(four.width, three.width)
        XCTAssertEqual(four.height, three.height)
        XCTAssertEqual(five.width, four.width)
        XCTAssertGreaterThan(five.height, four.height)
        // 面板内宽必须容得下 4 张卡片外框 + 间距。
        let inner = four.width - WindowPreviewLayout.panelPadding * 2
        let needed = 4 * WindowPreviewLayout.cardOuterWidth + 3 * WindowPreviewLayout.cardSpacing
        XCTAssertGreaterThanOrEqual(inner, needed)
        // 最多显示三行：第 13 个窗口起面板不再变高，靠切换滚动定位。
        let twelve = WindowPreviewLayout.switcherPanelSize(windowCount: 12, maxSize: maxSize)
        let thirteen = WindowPreviewLayout.switcherPanelSize(windowCount: 13, maxSize: maxSize)
        XCTAssertGreaterThan(twelve.height, five.height)
        XCTAssertEqual(thirteen.height, twelve.height)
        XCTAssertEqual(thirteen.width, twelve.width)
    }

    func testDockEdgeDetection() {
        let screen = CGRect(x: 0, y: 0, width: 1440, height: 900)
        XCTAssertEqual(
            WindowPreviewLayout.dockEdge(
                itemFrame: CGRect(x: 700, y: 830, width: 56, height: 56), screenFrame: screen
            ),
            .bottom
        )
        XCTAssertEqual(
            WindowPreviewLayout.dockEdge(
                itemFrame: CGRect(x: 8, y: 420, width: 56, height: 56), screenFrame: screen
            ),
            .left
        )
        XCTAssertEqual(
            WindowPreviewLayout.dockEdge(
                itemFrame: CGRect(x: 1376, y: 420, width: 56, height: 56), screenFrame: screen
            ),
            .right
        )
    }

    // MARK: - 切换器选择

    func testSwitcherSelectionCyclesBothDirections() {
        XCTAssertEqual(SwitcherSelection.moved(current: 0, count: 4, reverse: false), 1)
        XCTAssertEqual(SwitcherSelection.moved(current: 3, count: 4, reverse: false), 0)
        XCTAssertEqual(SwitcherSelection.moved(current: 0, count: 4, reverse: true), 3)
        XCTAssertEqual(SwitcherSelection.moved(current: 0, count: 0, reverse: false), 0)
    }

    func testSwitcherInitialIndexSelectsPreviousWindow() {
        XCTAssertEqual(SwitcherSelection.initialIndex(count: 5, reverse: false), 1)
        XCTAssertEqual(SwitcherSelection.initialIndex(count: 5, reverse: true), 4)
        XCTAssertEqual(SwitcherSelection.initialIndex(count: 1, reverse: false), 0)
        XCTAssertEqual(SwitcherSelection.initialIndex(count: 0, reverse: false), 0)
    }


    // MARK: - AX/CG 匹配

    func testBestCGMatchPrefersExactTitleOverFrameDistance() {
        let candidates = [
            WindowCatalog.CGWindowEntry(
                windowID: 10, pid: 1, title: "其它",
                frame: CGRect(x: 100, y: 100, width: 800, height: 600), zOrder: 0
            ),
            WindowCatalog.CGWindowEntry(
                windowID: 11, pid: 1, title: "目标窗口",
                frame: CGRect(x: 130, y: 120, width: 800, height: 600), zOrder: 1
            ),
        ]
        let index = WindowCatalog.bestCGMatchIndex(
            title: "目标窗口",
            frame: CGRect(x: 100, y: 100, width: 800, height: 600),
            in: candidates
        )
        XCTAssertEqual(index, 1)
    }

    func testBestCGMatchRejectsFarAwayUntitledCandidate() {
        let candidates = [
            WindowCatalog.CGWindowEntry(
                windowID: 10, pid: 1, title: "",
                frame: CGRect(x: 2000, y: 1500, width: 800, height: 600), zOrder: 0
            ),
        ]
        XCTAssertNil(WindowCatalog.bestCGMatchIndex(
            title: "某窗口",
            frame: CGRect(x: 0, y: 0, width: 800, height: 600),
            in: candidates
        ))
        XCTAssertNil(WindowCatalog.bestCGMatchIndex(title: "", frame: .zero, in: []))
    }

    func testSwitcherSortPutsOnScreenFirstThenZOrder() {
        let minimized = makeWindow(id: "m", app: "A", title: "", minimized: true, onScreen: false, z: 0)
        let back = makeWindow(id: "b", app: "A", title: "", onScreen: true, z: 5)
        let front = makeWindow(id: "f", app: "A", title: "", onScreen: true, z: 1)
        let sorted = WindowCatalog.sortedForSwitcher([minimized, back, front])
        XCTAssertEqual(sorted.map(\.id), ["f", "b", "m"])
    }

    // MARK: - 辅助

    private func makeWindow(
        id: String,
        app: String,
        title: String,
        minimized: Bool = false,
        onScreen: Bool = true,
        z: Int = 0
    ) -> WindowDescriptor {
        WindowDescriptor(
            id: id,
            cgWindowID: nil,
            processIdentifier: 1,
            appName: app,
            bundleIdentifier: nil,
            title: title,
            frame: .zero,
            isMinimized: minimized,
            isOnScreen: onScreen,
            zOrder: z,
            axWindow: nil
        )
    }
}
