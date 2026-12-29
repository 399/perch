import AppKit
import CoreGraphics

enum ScreenPermission {
    static var isGranted: Bool { CGPreflightScreenCaptureAccess() }

    static func openSystemSettings() {
        let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture")
        if let url { NSWorkspace.shared.open(url) }
    }

    @MainActor private static var explaining = false

    @MainActor static func explainAndOpenSettings() {
        guard !explaining else { return }
        explaining = true
        defer { explaining = false }
        let alert = NSAlert()
        alert.messageText = L("permission.required")
        alert.window.level = .modalPanel
        alert.addButton(withTitle: L("open.settings"))
        alert.addButton(withTitle: L("permission.dismiss")).keyEquivalent = "\u{1b}"
        NSApp.activate(ignoringOtherApps: true)
        if alert.runModal() == .alertFirstButtonReturn {
            PermissionGuide.present(.screen)
        }
    }
}
