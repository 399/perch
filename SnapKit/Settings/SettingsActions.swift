import AppKit

/// 引导和设置共用系统面板、持久化及错误提示。调用方从 Prefs 回读实际状态。
@MainActor
enum SettingsActions {
    static func chooseSaveDirectory() -> Bool {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.prompt = L("choose.action")
        panel.directoryURL = Prefs.saveDirectory ?? URL.documentsDirectory
        guard panel.runModal() == .OK, let url = panel.url else { return false }
        Prefs.saveDirectory = url
        return true
    }

    static func setLaunchAtLogin(_ enabled: Bool) {
        do {
            try Prefs.setLaunchAtLogin(enabled)
        } catch {
            let alert = NSAlert()
            alert.messageText = enabled ? L("login.enable.error") : L("login.disable.error")
            alert.informativeText = L("login.error", error.localizedDescription)
            alert.addButton(withTitle: L("ok"))
            alert.runModal()
        }
    }
}
