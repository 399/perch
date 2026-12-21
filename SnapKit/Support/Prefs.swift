import AppKit
import Carbon.HIToolbox
import ServiceManagement
import UniformTypeIdentifiers

enum SaveFormat: String, CaseIterable {
    case png
    case jpeg
    case tiff

    var title: String {
        switch self {
        case .png: return "PNG（无损）"
        case .jpeg: return "JPEG（体积小）"
        case .tiff: return "TIFF（无损）"
        }
    }

    var fileExtension: String {
        switch self {
        case .png: return "png"
        case .jpeg: return "jpg"
        case .tiff: return "tiff"
        }
    }

    var contentType: UTType {
        switch self {
        case .png: return .png
        case .jpeg: return .jpeg
        case .tiff: return .tiff
        }
    }
}

/// 轻量偏好设置。全部落在 UserDefaults，不引入第三方依赖。
enum Prefs {
    private static let defaults = UserDefaults.standard

    private enum Key {
        static let region = "hotkey.region"
        static let window = "hotkey.window"
        static let fullscreen = "hotkey.fullscreen"
        static let ocr = "hotkey.ocr"
        static let pin = "hotkey.pin"
        static let copyAfterCapture = "behavior.copyAfterCapture"
        static let fastCapture = "behavior.fastCapture"
        static let saveDirectory = "behavior.saveDirectory"
        static let didOnboard = "app.didOnboard"
        static let showDockIcon = "app.showDockIcon"
        static let cancelOnAppSwitch = "behavior.cancelOnAppSwitch"
        static let saveFormat = "behavior.saveFormat"
        static let retinaDownscale = "behavior.retinaDownscale"
        static let showAfterCapture = "behavior.showAfterCapture"
        static let saveAfterCapture = "behavior.saveAfterCapture"
        static let language = "app.language"
    }

    static let defaultRegion = KeyCombo(
        keyCode: 0, // A
        modifiers: UInt32(controlKey | optionKey),
        display: "⌃⌥A"
    )

    static let defaultWindow = KeyCombo(
        keyCode: 13, // W
        modifiers: UInt32(controlKey | optionKey),
        display: "⌃⌥W"
    )

    static let defaultFullscreen = KeyCombo(
        keyCode: 3, // F
        modifiers: UInt32(controlKey | optionKey),
        display: "⌃⌥F"
    )

    static let defaultOCR = KeyCombo(
        keyCode: 31, // O
        modifiers: UInt32(controlKey | optionKey),
        display: "⌃⌥O"
    )

    static let defaultPin = KeyCombo(
        keyCode: 35, // P
        modifiers: UInt32(controlKey | optionKey),
        display: "⌃⌥P"
    )

    static var regionHotKey: KeyCombo {
        get { decode(Key.region) ?? defaultRegion }
        set { encode(newValue, Key.region) }
    }

    static var windowHotKey: KeyCombo {
        get { decode(Key.window) ?? defaultWindow }
        set { encode(newValue, Key.window) }
    }

    static var fullscreenHotKey: KeyCombo {
        get { decode(Key.fullscreen) ?? defaultFullscreen }
        set { encode(newValue, Key.fullscreen) }
    }

    static var ocrHotKey: KeyCombo {
        get { decode(Key.ocr) ?? defaultOCR }
        set { encode(newValue, Key.ocr) }
    }

    static var pinHotKey: KeyCombo {
        get { decode(Key.pin) ?? defaultPin }
        set { encode(newValue, Key.pin) }
    }

    /// 快速截图：跳过桌面编辑浮层。等价于取消「截图完成之后 → 显示」。
    static var fastCapture: Bool {
        get { !showAfterCapture }
        set { showAfterCapture = !newValue }
    }

    /// 截图完成之后是否在原位显示浮层。
    static var showAfterCapture: Bool {
        get {
            if let stored = defaults.object(forKey: Key.showAfterCapture) as? Bool {
                return stored
            }
            // 旧版本的「快速截图」是反义开关；首次升级时迁移，避免用户设置被重置。
            if let legacyFast = defaults.object(forKey: Key.fastCapture) as? Bool {
                return !legacyFast
            }
            return true
        }
        set {
            defaults.set(newValue, forKey: Key.showAfterCapture)
            defaults.set(!newValue, forKey: Key.fastCapture)
        }
    }

    /// 截图完成之后是否自动写入剪贴板。
    static var language: AppLanguage {
        get { AppLanguage(rawValue: defaults.string(forKey: Key.language) ?? "") ?? .chinese }
        set { defaults.set(newValue.rawValue, forKey: Key.language) }
    }

    static var copyAfterCapture: Bool {
        get { defaults.object(forKey: Key.copyAfterCapture) as? Bool ?? true }
        set { defaults.set(newValue, forKey: Key.copyAfterCapture) }
    }

    /// 截图完成之后是否自动保存到「截图保存位置」。
    static var saveAfterCapture: Bool {
        get { defaults.object(forKey: Key.saveAfterCapture) as? Bool ?? false }
        set { defaults.set(newValue, forKey: Key.saveAfterCapture) }
    }

    static var saveFormat: SaveFormat {
        get {
            guard let raw = defaults.string(forKey: Key.saveFormat),
                  let format = SaveFormat(rawValue: raw) else { return .png }
            return format
        }
        set { defaults.set(newValue.rawValue, forKey: Key.saveFormat) }
    }

    /// 保存时是否把 Retina 2x 图缩回屏幕 point 尺寸（1x）。
    static var retinaDownscale: Bool {
        get { defaults.object(forKey: Key.retinaDownscale) as? Bool ?? false }
        set { defaults.set(newValue, forKey: Key.retinaDownscale) }
    }

    /// 没有显式选择目录时，自动保存落到桌面。
    static var defaultSaveDirectory: URL {
        FileManager.default.urls(for: .desktopDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser
    }

    static var effectiveSaveDirectory: URL {
        saveDirectory ?? defaultSaveDirectory
    }

    /// 登录启动由系统登记，不另外存一份可能过期的布尔值。
    static var launchAtLogin: Bool {
        SMAppService.mainApp.status == .enabled
    }

    static func setLaunchAtLogin(_ enabled: Bool) throws {
        if enabled {
            try SMAppService.mainApp.register()
        } else {
            try SMAppService.mainApp.unregister()
        }
    }

    static var saveDirectory: URL? {
        get {
            guard let path = defaults.string(forKey: Key.saveDirectory), !path.isEmpty else { return nil }
            return URL(fileURLWithPath: path, isDirectory: true)
        }
        set { defaults.set(newValue?.path, forKey: Key.saveDirectory) }
    }

    /// 其他应用被激活时，自动取消尚未完成的选区；不影响已完成的编辑浮层/贴图。
    static var cancelOnAppSwitch: Bool {
        get { defaults.object(forKey: Key.cancelOnAppSwitch) as? Bool ?? true }
        set { defaults.set(newValue, forKey: Key.cancelOnAppSwitch) }
    }

    /// 开发期默认在 Dock 显示图标；日常可关掉，只留菜单栏。
    static var showDockIcon: Bool {
        get { defaults.object(forKey: Key.showDockIcon) as? Bool ?? true }
        set { defaults.set(newValue, forKey: Key.showDockIcon) }
    }

    static var didOnboard: Bool {
        get { defaults.bool(forKey: Key.didOnboard) }
        set { defaults.set(newValue, forKey: Key.didOnboard) }
    }

    private static func decode(_ key: String) -> KeyCombo? {
        guard let data = defaults.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(KeyCombo.self, from: data)
    }

    private static func encode(_ combo: KeyCombo, _ key: String) {
        guard let data = try? JSONEncoder().encode(combo) else { return }
        defaults.set(data, forKey: key)
    }
}
