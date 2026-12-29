// [INPUT]: 依赖 SwiftUI 与 Foundation (URL)
// [OUTPUT]: 提供可点击跳转至作者 GitHub 的“Winston 开发出品”署名组件 StudioAttributionView
// [POS]: UI/Components 模块的品牌署名复用组件，供 MenuBarPopoverView 与 SettingsView 关于页共同引用
// [PROTOCOL]: Update this header on change, then check GEMINI.md

import SwiftUI

struct StudioAttributionView: View {
    static let studioURL = URL(string: "https://github.com/Kyushh0521")!

    var font: Font = .caption
    @State private var isHovering = false

    var body: some View {
        HStack(spacing: 1) {
            Link(destination: Self.studioURL) {
                Text("Winston")
                    .fontWeight(.medium)
                    .underline(isHovering)
            }
            .help(L10n.t("Visit the author on GitHub", "访问作者 GitHub"))
            .onHover { hovering in
                isHovering = hovering
            }

            Text(L10n.t("by", "开发出品"))
                .foregroundStyle(.secondary)
        }
        .font(font)
    }
}
