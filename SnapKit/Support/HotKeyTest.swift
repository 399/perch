import AppKit
import Carbon.HIToolbox

/// 快捷键自检：真实注册一遍五个全局热键，确认 Carbon 注册没有被占用。
@MainActor
enum HotKeyTest {
    static var isEnabled: Bool { CommandLine.arguments.contains("--hotkey-test") }

    private static let logURL = URL(fileURLWithPath: "/tmp/snapkit-hotkey-test.txt")

    static func run() {
        try? FileManager.default.removeItem(at: logURL)

        var presses = 0
        // 诊断不应因用户清空了某个快捷键而把其他注册链路判成失败。
        let regionCombo = Prefs.regionHotKey.isValid ? Prefs.regionHotKey : Prefs.defaultRegion
        let windowCombo = Prefs.windowHotKey.isValid ? Prefs.windowHotKey : Prefs.defaultWindow
        let fullscreenCombo = Prefs.fullscreenHotKey.isValid ? Prefs.fullscreenHotKey : Prefs.defaultFullscreen
        let ocrCombo = Prefs.ocrHotKey.isValid ? Prefs.ocrHotKey : Prefs.defaultOCR
        let pinCombo = Prefs.pinHotKey.isValid ? Prefs.pinHotKey : Prefs.defaultPin
        let region = HotKeyCenter.shared.register(regionCombo) { presses += 1 }
        let window = HotKeyCenter.shared.register(windowCombo) { }
        let fullscreen = HotKeyCenter.shared.register(fullscreenCombo) { }
        let ocr = HotKeyCenter.shared.register(ocrCombo) { }
        let pin = HotKeyCenter.shared.register(pinCombo) { }

        log("region \(regionCombo.display) -> \(region != nil ? "OK" : "FAIL") systemTaken=\(SystemHotKeys.isTaken(regionCombo))")
        log("window \(windowCombo.display) -> \(window != nil ? "OK" : "FAIL") systemTaken=\(SystemHotKeys.isTaken(windowCombo))")
        log("fullscreen \(fullscreenCombo.display) -> \(fullscreen != nil ? "OK" : "FAIL") systemTaken=\(SystemHotKeys.isTaken(fullscreenCombo))")
        log("ocr \(ocrCombo.display) -> \(ocr != nil ? "OK" : "FAIL") systemTaken=\(SystemHotKeys.isTaken(ocrCombo))")
        log("pin \(pinCombo.display) -> \(pin != nil ? "OK" : "FAIL") systemTaken=\(SystemHotKeys.isTaken(pinCombo))")

        let bareF9 = syntheticKey(101, flags: [])
        let shiftF9 = syntheticKey(101, flags: [.shift])
        let policyOK = bareF9?.isValid == true && bareF9?.modifiers == 0
            && shiftF9?.isValid == true && shiftF9?.modifiers == UInt32(shiftKey)
        log("policy bare F9=\(bareF9?.display ?? "nil") valid=\(bareF9?.isValid == true) " +
            "shift F9=\(shiftF9?.display ?? "nil") valid=\(shiftF9?.isValid == true)")

        // 同一物理按键的两次通知：菜单跟踪循环内触发一次，回普通模式不再补发。
        let time = GetCurrentEventTime()
        HotKeyCenter.shared.dispatchObserved(regionCombo, timestamp: time)
        RunLoop.main.run(mode: .eventTracking, before: Date().addingTimeInterval(0.04))
        let duringMenu = presses == 1
        HotKeyCenter.shared.dispatchObserved(regionCombo, timestamp: time + 0.001)
        RunLoop.main.run(mode: .default, before: Date().addingTimeInterval(0.04))
        let once = presses == 1
        HotKeyCenter.shared.dispatchObserved(regionCombo, timestamp: time + 0.2)
        RunLoop.main.run(mode: .default, before: Date().addingTimeInterval(0.04))
        log("tracking=\(duringMenu) deduplicated=\(once) next=\(presses == 2)")
        log("inputMonitoring=\(InputPermission.isGranted) screen=\(ScreenPermission.isGranted)")

        let allOK = region != nil && window != nil && fullscreen != nil && ocr != nil && pin != nil && policyOK && duringMenu && once && presses == 2
        log("RESULT: \(allOK ? "OK" : "FAIL")")
        exit(allOK ? 0 : 1)
    }

    private static func syntheticKey(_ keyCode: UInt16, flags: NSEvent.ModifierFlags) -> KeyCombo? {
        guard let event = NSEvent.keyEvent(
            with: .keyDown,
            location: .zero,
            modifierFlags: flags,
            timestamp: 0,
            windowNumber: 0,
            context: nil,
            characters: "",
            charactersIgnoringModifiers: "",
            isARepeat: false,
            keyCode: keyCode
        ) else { return nil }
        return KeyCombo.from(event: event)
    }

    private static func log(_ text: String) {
        print(text)
        let line = text + "\n"
        guard let data = line.data(using: .utf8) else { return }
        if let handle = try? FileHandle(forWritingTo: logURL) {
            handle.seekToEndOfFile()
            handle.write(data)
            try? handle.close()
        } else {
            try? data.write(to: logURL)
        }
    }
}
