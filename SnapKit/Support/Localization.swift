import AppKit

/// Perch 的显式界面语言。默认中文，用户可在通用设置中切换为英文。
enum AppLanguage: String, CaseIterable {
    case system = "system"
    case chinese = "zh-Hans"
    case english = "en"

    var title: String {
        switch self {
        case .system: return Localization.text("跟随系统", "System")
        case .chinese: return "中文"
        case .english: return "English"
        }
    }
}

enum Product {
    static let name = "Perch"
    static let tagline = "Capture. Mark. Pin."
    static let displayName = "Perch — Capture. Mark. Pin."
}

enum Localization {
    static let didChange = Notification.Name("Perch.languageDidChange")

    static var language: AppLanguage { Prefs.language }

    static var effectiveLanguage: AppLanguage {
        switch language {
        case .system:
            let code = Locale.current.language.languageCode?.identifier ?? "zh"
            return code.hasPrefix("en") ? .english : .chinese
        case .chinese, .english:
            return language
        }
    }

    static func text(_ chinese: String, _ english: String) -> String {
        effectiveLanguage == .english ? english : chinese
    }

    static func notifyChanged() {
        NotificationCenter.default.post(name: didChange, object: nil)
    }
}
