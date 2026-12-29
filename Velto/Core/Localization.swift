// [INPUT]: 依赖 Foundation (UserDefaults)
// [OUTPUT]: 提供 AppLanguage 与 L10n 双语文案选择（默认英文，可在设置中切换中文）
// [POS]: Core 模块的本地化入口，UI 层所有用户可见文案经此选择语言
// [PROTOCOL]: Update this header on change, then check GEMINI.md

import Foundation

/// 应用界面语言。默认英文，用户可在设置中切换为中文。
enum AppLanguage: String, CaseIterable, Identifiable, Sendable {
    case english
    case chinese

    var id: String { rawValue }

    var label: String {
        switch self {
        case .english: "English"
        case .chinese: "简体中文"
        }
    }

    static let defaultsKey = "velto.language"

    static var current: AppLanguage {
        guard let raw = UserDefaults.standard.string(forKey: defaultsKey),
              let language = AppLanguage(rawValue: raw) else {
            return .english
        }
        return language
    }
}

/// 双语文案：L10n.t("Settings", "设置") 按当前语言返回。
enum L10n {
    static func t(_ english: String, _ chinese: String) -> String {
        AppLanguage.current == .chinese ? chinese : english
    }
}
