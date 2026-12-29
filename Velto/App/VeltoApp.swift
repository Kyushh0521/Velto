// [INPUT]: 依赖 SwiftUI、AppKit、App/AppState、UI/MenuBarPopoverView 与 UI/SettingsView
// [OUTPUT]: 定义应用入口 VeltoApp（支持经典符号与 iPhone Duo 实时信号图标切换的 MenuBarExtra 菜单栏常驻与按需打开的设置窗口）
// [POS]: App 模块的主入口点，装配全局 AppState 并声明应用全部 Scene
// [PROTOCOL]: Update this header on change, then check GEMINI.md

import AppKit
import SwiftUI

@MainActor
final class AppLifecycleDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        let isTesting = ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
        guard !isTesting else { return }

        // 首次启动且尚未授权时主动弹出系统辅助功能授权引导
        if !AccessibilityPermission.isTrusted {
            _ = AccessibilityPermission.requestPromptIfNeeded()
        }
    }
}

@main
struct VeltoApp: App {
    static let settingsWindowID = "velto-settings"

    @NSApplicationDelegateAdaptor(AppLifecycleDelegate.self) private var appDelegate
    @State private var appState = AppState()

    var body: some Scene {
        MenuBarExtra {
            MenuBarPopoverView(appState: appState)
        } label: {
            menuBarIconLabel
        }
        .menuBarExtraStyle(.window)

        Window("Velto 偏好设置", id: Self.settingsWindowID) {
            SettingsView(appState: appState)
        }
        .windowResizability(.contentSize)
        .defaultPosition(.center)
    }

    @ViewBuilder
    private var menuBarIconLabel: some View {
        switch appState.menuBarIconStyle {
        case .classic:
            if isWarningStatus {
                Image(systemName: "exclamationmark.triangle")
                    .accessibilityLabel("Velto")
            } else {
                Image(nsImage: VeltoMenuBarIcon.image(filled: appState.engineStatus == .running))
                    .accessibilityLabel("Velto")
            }
        case .statusTrio:
            Image(nsImage: appState.statusTrioMenuBarImage)
                .accessibilityLabel("Velto")
        }
    }

    private var isWarningStatus: Bool {
        switch appState.engineStatus {
        case .waitingForPermission, .failed: true
        case .running, .stopped: false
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
