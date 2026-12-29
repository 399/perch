import AppKit
import Carbon.HIToolbox

/// 五个可配置的全局热键槽位。
enum HotKeySlot: CaseIterable {
    case region
    case window
    case fullscreen
    case ocr
    case pin
}

/// 某个快捷键槽位的真实状态。
enum HotKeyState {
    /// 本应用已向 Carbon 注册，既有配置未进入验证流程。
    case registered
    /// 刚保存的新快捷键，等待用户实际按下一次验证。
    case awaitingVerification
    /// 本应用已注册，并且最近一次真实按键已由本应用收到。
    case verified
    /// 本应用注册成功，但与系统符号快捷键相同，按下时系统可能优先。
    case systemConflict
    /// Carbon 注册失败。
    case failed
    /// 全局监听看到按键，但本应用没有收到 Carbon 事件：多半被其他软件占用。
    case noResponse
}

/// Carbon 全局热键。优点：不需要“辅助功能”权限，系统级注册，冲突时能立刻知道。
final class HotKeyCenter {
    static let shared = HotKeyCenter()

    private struct Registration {
        let ref: EventHotKeyRef
        let handler: () -> Void
        let received: (() -> Void)?
        var lastPress: TimeInterval?
    }

    private var registrations: [UInt32: Registration] = [:]
    private var combos: [UInt32: KeyCombo] = [:]
    private var eventHandler: EventHandlerRef?
    private var nextID: UInt32 = 1
    private let signature: OSType = 0x534E4150 // 'SNAP'

    private init() {
        var spec = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )
        InstallEventHandler(
            GetEventDispatcherTarget(),
            { _, event, userData in
                guard let event, let userData else { return OSStatus(eventNotHandledErr) }
                var hotKeyID = EventHotKeyID()
                let status = GetEventParameter(
                    event,
                    EventParamName(kEventParamDirectObject),
                    EventParamType(typeEventHotKeyID),
                    nil,
                    MemoryLayout<EventHotKeyID>.size,
                    nil,
                    &hotKeyID
                )
                guard status == noErr else { return status }
                let center = Unmanaged<HotKeyCenter>.fromOpaque(userData).takeUnretainedValue()
                guard hotKeyID.signature == center.signature else { return OSStatus(eventNotHandledErr) }
                center.registrations[hotKeyID.id]?.received?()
                center.dispatch(id: hotKeyID.id, timestamp: GetEventTime(event))
                return noErr
            },
            1,
            &spec,
            Unmanaged.passUnretained(self).toOpaque(),
            &eventHandler
        )
    }

    /// 注册成功返回 token，失败（多为快捷键被占用）返回 nil。
    @discardableResult
    func register(_ combo: KeyCombo, received: (() -> Void)? = nil, handler: @escaping () -> Void) -> UInt32? {
        guard combo.isValid else { return nil }
        // 同一个组合只注册一次，避免自己和自己冲突。
        guard !isRegistered(combo) else { return nil }
        let id = nextID
        var ref: EventHotKeyRef?
        let hotKeyID = EventHotKeyID(signature: signature, id: id)
        let status = RegisterEventHotKey(
            combo.keyCode,
            combo.modifiers,
            hotKeyID,
            GetEventDispatcherTarget(),
            0,
            &ref
        )
        guard status == noErr, let ref else { return nil }
        nextID += 1
        registrations[id] = Registration(ref: ref, handler: handler, received: received)
        combos[id] = combo
        return id
    }

    func unregister(_ token: UInt32) {
        guard let reg = registrations.removeValue(forKey: token) else { return }
        combos.removeValue(forKey: token)
        UnregisterEventHotKey(reg.ref)
    }

    func unregisterAll() {
        for (_, reg) in registrations { UnregisterEventHotKey(reg.ref) }
        registrations.removeAll()
        combos.removeAll()
    }

    func registeredCombo(code: UInt32, modifiers: UInt32) -> KeyCombo? {
        combos.values.first { $0.keyCode == code && $0.modifiers == modifiers }
    }

    /// 这个组合当前是否由本应用注册。
    func isRegistered(_ combo: KeyCombo) -> Bool {
        combos.values.contains(combo)
    }

    /// 试探组合是否可用：同进程注册失败时返回 false。
    /// macOS 没有第三方全局热键查询接口；跨应用抢占由 HotKeyConflictMonitor
    /// 在用户按键后判断本应用是否收到 Carbon 事件（按下无响应）。
    /// 先注册再立刻注销，不会长期占用。
    func canRegister(_ combo: KeyCombo) -> Bool {
        guard combo.isValid else { return false }
        if isRegistered(combo) { return true }
        guard let token = register(combo, handler: {}) else { return false }
        unregister(token)
        return true
    }

    // 两条路径以原始按键时间去重，不能按菜单收起后的回调到达时间去重。
    func dispatchObserved(_ combo: KeyCombo, timestamp: TimeInterval) {
        guard let id = combos.first(where: { $0.value == combo })?.key else { return }
        dispatch(id: id, timestamp: timestamp)
    }

    private func dispatch(id: UInt32, timestamp: TimeInterval) {
        guard let entry = registrations[id] else { return }
        if let last = entry.lastPress, timestamp <= last + 0.045 { return }
        registrations[id]?.lastPress = timestamp
        RunLoop.main.perform(inModes: [.default, .eventTracking, .modalPanel]) { [weak self] in
            self?.registrations[id]?.handler()
        }
    }
}
