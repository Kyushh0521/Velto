// [INPUT]: 依赖 Testing 框架、ApplicationServices、CoreGraphics 与 @testable import Velto 核心模块
// [OUTPUT]: 验证鼠标中键新开窗口策略、菜单栏“新建窗口”匹配器、Status Trio 信号/音量映射与渲染器及新增偏好持久化
// [POS]: VeltoTests 模块的新增功能测试集（覆盖中键新开窗口与 iPhone Duo 状态栏图标）
// [PROTOCOL]: Update this header on change, then check GEMINI.md

import ApplicationServices
import CoreGraphics
import Foundation
import Testing
@testable import Velto

// ============================================================================
// 鼠标中键点击 Dock 图标新开窗口判定单元测试
// ============================================================================

@Suite("鼠标中键新开窗口判定策略")
struct MiddleClickPolicyTests {
    private let chromeDockItem = DockItemInfo(
        title: "Google Chrome",
        bundleURL: URL(fileURLWithPath: "/Applications/Google Chrome.app"),
        resolvedBundleIdentifier: "com.google.Chrome",
        isRunning: true,
        subrole: "AXApplicationDockItem"
    )

    private let safariNotRunningItem = DockItemInfo(
        title: "Safari 浏览器",
        bundleURL: URL(fileURLWithPath: "/Applications/Safari.app"),
        resolvedBundleIdentifier: "com.apple.Safari",
        isRunning: false,
        subrole: "AXApplicationDockItem"
    )

    private let trashDockItem = DockItemInfo(
        title: "废纸篓",
        bundleURL: nil,
        resolvedBundleIdentifier: nil,
        isRunning: false,
        subrole: "AXTrashDockItem"
    )

    @Test("默认配置下中键新开窗口关闭，按下时返回 middleClickDisabled")
    func defaultConfigDisablesMiddleClick() {
        let result = ClickDecisionPolicy.evaluateMiddleMouseDown(
            location: CGPoint(x: 400, y: 1050),
            timestamp: 10.0,
            clickCount: 1,
            modifiers: [],
            dockItem: chromeDockItem,
            config: .default
        )

        #expect(result == .failure(.middleClickDisabled))
    }

    @Test("开启开关后中键单击运行中或未运行的应用图标均触发新开窗口")
    func enabledMiddleClickTriggersForRunningAndStoppedApps() throws {
        var config = ClickPolicyConfig.default
        config.middleClickNewWindowEnabled = true

        for item in [chromeDockItem, safariNotRunningItem] {
            let downRecord = try ClickDecisionPolicy.evaluateMiddleMouseDown(
                location: CGPoint(x: 420, y: 1055),
                timestamp: 50.0,
                clickCount: 1,
                modifiers: [],
                dockItem: item,
                config: config
            ).get()

            let upResult = ClickDecisionPolicy.evaluateMiddleMouseUp(
                downRecord: downRecord,
                upLocation: CGPoint(x: 422, y: 1056),
                upTimestamp: 50.10,
                modifiers: [],
                releaseDockItem: item,
                lastTriggeredTimestamp: nil,
                config: config
            )

            #expect(upResult == .success(item))
        }
    }

    @Test("中键点击非应用 Dock 项、拖拽超阈、松开到不同图标或冷却期内均被拒绝")
    func middleClickGuardsRejectInvalidGestures() throws {
        var config = ClickPolicyConfig.default
        config.middleClickNewWindowEnabled = true

        let trashResult = ClickDecisionPolicy.evaluateMiddleMouseDown(
            location: CGPoint(x: 900, y: 1055),
            timestamp: 60.0,
            clickCount: 1,
            modifiers: [],
            dockItem: trashDockItem,
            config: config
        )
        #expect(trashResult == .failure(.notDockApplicationItem))

        let downRecord = try ClickDecisionPolicy.evaluateMiddleMouseDown(
            location: CGPoint(x: 400, y: 1055),
            timestamp: 60.0,
            clickCount: 1,
            modifiers: [],
            dockItem: chromeDockItem,
            config: config
        ).get()

        let dragResult = ClickDecisionPolicy.evaluateMiddleMouseUp(
            downRecord: downRecord,
            upLocation: CGPoint(x: 430, y: 1055),
            upTimestamp: 60.1,
            modifiers: [],
            releaseDockItem: chromeDockItem,
            lastTriggeredTimestamp: nil,
            config: config
        )
        #expect(dragResult == .failure(.dragExceeded))

        let diffItemResult = ClickDecisionPolicy.evaluateMiddleMouseUp(
            downRecord: downRecord,
            upLocation: CGPoint(x: 401, y: 1055),
            upTimestamp: 60.1,
            modifiers: [],
            releaseDockItem: safariNotRunningItem,
            lastTriggeredTimestamp: nil,
            config: config
        )
        #expect(diffItemResult == .failure(.differentDockItemOnRelease))

        let cooldownResult = ClickDecisionPolicy.evaluateMiddleMouseUp(
            downRecord: downRecord,
            upLocation: CGPoint(x: 401, y: 1055),
            upTimestamp: 60.1,
            modifiers: [],
            releaseDockItem: chromeDockItem,
            lastTriggeredTimestamp: 59.95,
            config: config
        )
        #expect(cooldownResult == .failure(.cooldownActive))
    }
}

// ============================================================================
// 菜单栏“新建窗口”项匹配器单元测试
// ============================================================================

@Suite("NewWindowMenuMatcher 菜单项匹配")
struct NewWindowMenuMatcherTests {
    private let shiftMask = NewWindowMenuMatcher.shiftModifierMask

    @Test("访达/Chrome/Edge 菜单优先命中新建窗口并跳过无痕窗口与新建标签页")
    func selectsNormalNewWindowAndSkipsPrivateAndTab() {
        let chromeFileMenu: [MenuItemDescriptor] = [
            MenuItemDescriptor(title: "新建标签页", cmdChar: "T", cmdModifiers: 0, isEnabled: true, menuIndex: 2),
            MenuItemDescriptor(title: "新建无痕式窗口", cmdChar: "N", cmdModifiers: shiftMask, isEnabled: true, menuIndex: 2),
            MenuItemDescriptor(title: "打开新窗口", cmdChar: "N", cmdModifiers: 0, isEnabled: true, menuIndex: 2),
        ]
        #expect(NewWindowMenuMatcher.selectBestIndex(from: chromeFileMenu) == 2)

        let edgeFileMenu: [MenuItemDescriptor] = [
            MenuItemDescriptor(title: "New InPrivate Window", cmdChar: "N", cmdModifiers: shiftMask, isEnabled: true, menuIndex: 2),
            MenuItemDescriptor(title: "New Tab", cmdChar: "T", cmdModifiers: 0, isEnabled: true, menuIndex: 2),
            MenuItemDescriptor(title: "New Window", cmdChar: "N", cmdModifiers: 0, isEnabled: true, menuIndex: 2),
        ]
        #expect(NewWindowMenuMatcher.selectBestIndex(from: edgeFileMenu) == 2)

        let finderFileMenu: [MenuItemDescriptor] = [
            MenuItemDescriptor(title: "新建“访达”窗口", cmdChar: "N", cmdModifiers: 0, isEnabled: true, menuIndex: 2),
            MenuItemDescriptor(title: "新建文件夹", cmdChar: "N", cmdModifiers: shiftMask, isEnabled: true, menuIndex: 2),
        ]
        #expect(NewWindowMenuMatcher.selectBestIndex(from: finderFileMenu) == 0)
    }

    @Test("VS Code 中优先命中 ⌘⇧N 新建窗口而非 ⌘N 新建文本文件")
    func vsCodePrefersNewWindowOverNewTextFile() {
        let vsCodeFileMenu: [MenuItemDescriptor] = [
            MenuItemDescriptor(title: "New Text File", cmdChar: "N", cmdModifiers: 0, isEnabled: true, menuIndex: 2),
            MenuItemDescriptor(title: "New Window", cmdChar: "N", cmdModifiers: shiftMask, isEnabled: true, menuIndex: 2),
        ]
        #expect(NewWindowMenuMatcher.selectBestIndex(from: vsCodeFileMenu) == 1)
    }
}

// ============================================================================
// 偏好持久化测试
// ============================================================================

@Suite("偏好持久化")
@MainActor
struct PreferencesTests {
    @Test("中键新开窗口默认关闭，写入后可完整还原")
    func newPreferencesRoundTrip() throws {
        let suiteName = "com.winstonlab.velto.tests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let store = PreferencesStore(defaults: defaults)
        #expect(store.middleClickNewWindowEnabled == false)
        #expect(store.makePolicyConfig().middleClickNewWindowEnabled == false)

        store.middleClickNewWindowEnabled = true

        let reloaded = PreferencesStore(defaults: defaults)
        #expect(reloaded.middleClickNewWindowEnabled == true)
        #expect(reloaded.makePolicyConfig().middleClickNewWindowEnabled == true)
    }
}
