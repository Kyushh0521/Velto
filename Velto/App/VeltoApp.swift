// [INPUT]: 依赖 SwiftUI、AppKit、Observation、App/AppState、UI/MenuBarPopoverView 与 UI/SettingsView
// [OUTPUT]: 定义应用入口 VeltoApp 与自有状态栏控制器（NSStatusItem + 自定义面板，高亮/关闭完全自控）
// [POS]: App 模块的主入口点，装配全局 AppState 并管理菜单栏图标、弹出面板与设置窗口
// [PROTOCOL]: Update this header on change, then check GEMINI.md

import AppKit
import Observation
import SwiftUI

// ============================================================================
// 状态栏控制器：不用 SwiftUI MenuBarExtra（无公开关闭 API，直接关窗会让
// 图标高亮与内部状态脱节、残留椭圆毛玻璃背景）。自有 NSStatusItem +
// 无边框面板后，点击选项立刻关闭、移开 300ms 关闭、点击外部关闭、
// 图标高亮的亮起与熄灭全部由这里同步控制。
// ============================================================================

@MainActor
final class AppLifecycleDelegate: NSObject, NSApplicationDelegate {
    private let appState = AppState()
    private var statusItem: NSStatusItem?
    private var popoverPanel: NSPanel?
    private var popoverHostingView: NSHostingView<MenuBarPopoverView>?
    private var settingsWindow: NSWindow?
    private var globalClickMonitor: Any?
    private var localEventMonitor: Any?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let isTesting = ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
        guard !isTesting else { return }

        setupStatusItem()

        // 首次启动且尚未授权时主动弹出系统辅助功能授权引导
        if !AccessibilityPermission.isTrusted {
            _ = AccessibilityPermission.requestPromptIfNeeded()
        }
    }

    // ------------------------------------------------------------------------
    // 状态栏图标
    // ------------------------------------------------------------------------

    private func setupStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = item.button {
            button.target = self
            button.action = #selector(statusItemClicked)
            button.sendAction(on: [.leftMouseDown])
            button.toolTip = "Velto"
        }
        statusItem = item
        updateIcon()
        observeEngineStatus()
    }

    private func updateIcon() {
        guard let button = statusItem?.button else { return }
        switch appState.engineStatus {
        case .waitingForPermission, .failed:
            button.image = NSImage(
                systemSymbolName: "exclamationmark.triangle",
                accessibilityDescription: "Velto"
            )
        case .running:
            button.image = VeltoMenuBarIcon.image(filled: true)
        case .stopped:
            button.image = VeltoMenuBarIcon.image(filled: false)
        }
    }

    private func observeEngineStatus() {
        withObservationTracking {
            _ = appState.engineStatus
        } onChange: { [weak self] in
            Task { @MainActor in
                self?.updateIcon()
                self?.observeEngineStatus()
            }
        }
    }

    @objc private func statusItemClicked() {
        if popoverPanel?.isVisible == true {
            closePopover()
        } else {
            showPopover()
        }
    }

    // ------------------------------------------------------------------------
    // 弹出面板：显示 / 关闭 / 定位
    // ------------------------------------------------------------------------

    private func showPopover() {
        guard let button = statusItem?.button, let buttonWindow = button.window else { return }
        appState.refreshPermissionStatus()

        let panel = popoverPanel ?? makePopoverPanel()
        popoverPanel = panel
        guard let hostingView = popoverHostingView else { return }

        let size = hostingView.fittingSize
        let buttonFrame = buttonWindow.frame
        let screen = buttonWindow.screen ?? NSScreen.main
        var originX = buttonFrame.midX - size.width / 2
        if let visible = screen?.visibleFrame {
            originX = min(max(originX, visible.minX + 8), visible.maxX - size.width - 8)
        }
        let originY = buttonFrame.minY - size.height - 6
        panel.setFrame(NSRect(x: originX, y: originY, width: size.width, height: size.height), display: true)

        button.isHighlighted = true
        panel.makeKeyAndOrderFront(nil)
        installDismissMonitors()
    }

    func closePopover() {
        guard popoverPanel?.isVisible == true else {
            statusItem?.button?.isHighlighted = false
            return
        }
        popoverPanel?.orderOut(nil)
        statusItem?.button?.isHighlighted = false
        removeDismissMonitors()
    }

    private func makePopoverPanel() -> NSPanel {
        let view = MenuBarPopoverView(
            appState: appState,
            onClose: { [weak self] in self?.closePopover() },
            onOpenSettings: { [weak self] in self?.openSettings() }
        )
        let hostingView = NSHostingView(rootView: view)
        popoverHostingView = hostingView

        let panel = PopoverPanel(
            contentRect: NSRect(x: 0, y: 0, width: 288, height: 300),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.level = .popUpMenu
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = true
        panel.isReleasedWhenClosed = false
        panel.contentView = hostingView
        return panel
    }

    /// 点击面板外部（其它应用或本应用其它窗口）或按 Esc 时关闭。
    private func installDismissMonitors() {
        removeDismissMonitors()
        globalClickMonitor = NSEvent.addGlobalMonitorForEvents(
            matching: [.leftMouseDown, .rightMouseDown]
        ) { [weak self] _ in
            Task { @MainActor in self?.closePopover() }
        }
        localEventMonitor = NSEvent.addLocalMonitorForEvents(
            matching: [.leftMouseDown, .rightMouseDown, .keyDown]
        ) { [weak self] event in
            guard let self else { return event }
            if event.type == .keyDown {
                if event.keyCode == 53 { // Esc
                    self.closePopover()
                    return nil
                }
                return event
            }
            // 面板内点击与状态栏按钮点击（由按钮 action 切换）不走这里关闭。
            if event.window === self.popoverPanel
                || event.window === self.statusItem?.button?.window {
                return event
            }
            self.closePopover()
            return event
        }
    }

    private func removeDismissMonitors() {
        if let globalClickMonitor {
            NSEvent.removeMonitor(globalClickMonitor)
            self.globalClickMonitor = nil
        }
        if let localEventMonitor {
            NSEvent.removeMonitor(localEventMonitor)
            self.localEventMonitor = nil
        }
    }

    // ------------------------------------------------------------------------
    // 设置窗口（独立 NSWindow，单例复用）
    // ------------------------------------------------------------------------

    private func openSettings() {
        closePopover()
        if settingsWindow == nil {
            let window = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 520, height: 500),
                styleMask: [.titled, .closable, .miniaturizable],
                backing: .buffered,
                defer: false
            )
            window.title = "Velto 偏好设置"
            window.contentView = NSHostingView(rootView: SettingsView(appState: appState))
            window.center()
            window.isReleasedWhenClosed = false
            settingsWindow = window
        }
        NSApplication.shared.activate(ignoringOtherApps: true)
        settingsWindow?.makeKeyAndOrderFront(nil)
    }
}

/// 无边框面板默认不能成为 key window，键盘快捷键（⌘, / ⌘Q / Esc）需要它。
private final class PopoverPanel: NSPanel {
    override var canBecomeKey: Bool { true }
}

@main
struct VeltoApp: App {
    @NSApplicationDelegateAdaptor(AppLifecycleDelegate.self) private var appDelegate

    var body: some Scene {
        // 菜单栏与设置窗口均由 AppLifecycleDelegate 以 AppKit 管理；
        // 这里保留一个不主动呈现的 Settings 场景作为 SwiftUI 入口占位。
        Settings {
            EmptyView()
        }
    }
}

/// 菜单栏双窗图标：与应用图标同造型（后窗描边 + 前窗），模板图自动适配深/浅菜单栏。
/// filled=true（运行中）前窗实心并镂空 V；filled=false（已停止）双窗均为描边。
enum VeltoMenuBarIcon {
    static func image(filled: Bool) -> NSImage {
        let size = NSSize(width: 20, height: 18)
        let image = NSImage(size: size, flipped: false) { _ in
            NSColor.black.setStroke()
            NSColor.black.setFill()

            // 后窗（右上，描边）
            let back = NSBezierPath(
                roundedRect: NSRect(x: 8.5, y: 8, width: 10.5, height: 8.5),
                xRadius: 2.2, yRadius: 2.2
            )
            back.lineWidth = 1.5
            back.stroke()

            // 前窗（左下）
            let frontRect = NSRect(x: 1, y: 1.5, width: 12, height: 9.5)
            let front = NSBezierPath(roundedRect: frontRect, xRadius: 2.4, yRadius: 2.4)
            if filled {
                front.fill()
                // 镂空 V
                NSGraphicsContext.current?.compositingOperation = .destinationOut
                let v = NSBezierPath()
                v.move(to: NSPoint(x: 4.2, y: 8.2))
                v.line(to: NSPoint(x: 7, y: 4.4))
                v.line(to: NSPoint(x: 9.8, y: 8.2))
                v.lineWidth = 1.7
                v.lineCapStyle = .round
                v.lineJoinStyle = .round
                v.stroke()
                NSGraphicsContext.current?.compositingOperation = .sourceOver
            } else {
                front.lineWidth = 1.5
                front.stroke()
            }
            return true
        }
        image.isTemplate = true
        return image
    }
}
