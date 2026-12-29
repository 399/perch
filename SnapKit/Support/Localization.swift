import AppKit

/// Perch 的显式界面语言。默认跟随系统，用户可在通用设置中切换为英文。
enum AppLanguage: String, CaseIterable {
    case system = "system"
    case chinese = "zh-Hans"
    case english = "en"

    var title: String {
        switch self {
        case .system: return L("language.system")
        case .chinese: return "中文"
        case .english: return "English"
        }
    }
}

extension Bundle {
    static let perchResources: Bundle = Bundle.main.bundleURL.pathExtension == "app" ? .main : .module
}

enum Product {
    static let name = "Perch"
    static let tagline = "Capture. Mark. Pin."
    static let displayName = "Perch — Capture. Mark. Pin."
}

enum Localization {
    static let didChange = Notification.Name("Perch.languageDidChange")

    private static let resources = Bundle.perchResources
    private static var bundle = bundle(for: Prefs.language)

    private static func bundle(for language: AppLanguage) -> Bundle {
        let available = resources.localizations
        let preferred = Bundle.preferredLocalizations(from: available, forPreferences: Locale.preferredLanguages)
        let code = language == .system ? preferred.first : language.rawValue
        guard let code, let name = available.first(where: { $0.lowercased() == code.lowercased() }),
              let url = resources.url(forResource: name, withExtension: "lproj"),
              let bundle = Bundle(url: url) else {
            preconditionFailure("Missing Perch localization: \(language.rawValue)")
        }
        return bundle
    }

    static func select(_ language: AppLanguage) {
        guard Prefs.language != language else { return }
        Prefs.language = language
        bundle = bundle(for: language)
        NotificationCenter.default.post(name: didChange, object: nil)
    }

    static func string(_ key: String) -> String {
        bundle.localizedString(forKey: key, value: nil, table: nil)
    }
}

func L(_ key: String, _ arguments: CVarArg...) -> String {
    let text = Localization.string(key)
    return arguments.isEmpty ? text : String(format: text, arguments: arguments)
}
