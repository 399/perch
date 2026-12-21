import AppKit

/// 全局按键监听：只观察、不拦截。用于判断按下快捷键后本应用是否真的收到了。
@MainActor
final class HotKeyConflictMonitor {
    static let shared = HotKeyConflictMonitor()

    private var tap: CFMachPort?
    private var source: CFRunLoopSource?
    var onKeyObserved: ((KeyCombo, TimeInterval) -> Void)?
    var isRunning: Bool { tap.map { CFMachPortIsValid($0) } ?? false }

    @discardableResult
    func start() -> Bool {
        if isRunning { return true }
        guard InputPermission.isGranted else { return false }
        stop()
        // 在菜单分发前只读匹配已配置的快捷键。不读取字符，也不吞掉按键。
        guard let port = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap,
            options: .listenOnly, eventsOfInterest: 1 << CGEventType.keyDown.rawValue,
            callback: { _, type, event, _ in
                MainActor.assumeIsolated { HotKeyConflictMonitor.shared.receive(type, event) }
                return Unmanaged.passUnretained(event)
            }, userInfo: nil), let source = CFMachPortCreateRunLoopSource(nil, port, 0) else { return false }
        self.tap = port
        self.source = source
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: port, enable: true)
        return true
    }

    private func receive(_ type: CGEventType, _ event: CGEvent) {
        if type == .tapDisabledByTimeout, let tap { CGEvent.tapEnable(tap: tap, enable: true) }
        guard type == .keyDown, event.getIntegerValueField(.keyboardEventAutorepeat) == 0 else { return }
        let code = UInt32(event.getIntegerValueField(.keyboardEventKeycode))
        let modifiers = KeyCombo.carbonModifiers(NSEvent.ModifierFlags(rawValue: UInt(event.flags.rawValue)))
        guard let combo = HotKeyCenter.shared.registeredCombo(code: code, modifiers: modifiers) else { return }
        onKeyObserved?(combo, Double(event.timestamp) / 1_000_000_000)
    }

    func stop() {
        if let source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
        if let tap { CFMachPortInvalidate(tap) }
        source = nil
        tap = nil
    }
}
