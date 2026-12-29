import AppKit

extension HotKeySlot {
    var combo: KeyCombo {
        get {
            switch self {
            case .region: return Prefs.regionHotKey
            case .window: return Prefs.windowHotKey
            case .fullscreen: return Prefs.fullscreenHotKey
            case .ocr: return Prefs.ocrHotKey
            case .pin: return Prefs.pinHotKey
            }
        }
        nonmutating set {
            switch self {
            case .region: Prefs.regionHotKey = newValue
            case .window: Prefs.windowHotKey = newValue
            case .fullscreen: Prefs.fullscreenHotKey = newValue
            case .ocr: Prefs.ocrHotKey = newValue
            case .pin: Prefs.pinHotKey = newValue
            }
        }
    }
}

extension HotKeyState {
    var isConflict: Bool {
        self == .failed || self == .systemConflict || self == .noResponse
    }

    var title: String {
        switch self {
        case .verified: return L("key.verified")
        case .registered, .awaitingVerification: return L("key.test")
        case .systemConflict: return L("key.system")
        case .failed: return L("key.failed")
        case .noResponse: return L("key.noResponse")
        }
    }

    var color: NSColor {
        if isConflict { return .systemRed }
        return self == .verified ? .systemGreen : .secondaryLabelColor
    }
}

/// 所有页面通过 recorder(for:) 绑定同一份偏好、录制会话和全局注册。
@MainActor
final class ShortcutController {
    private let center = HotKeyCenter.shared
    private let monitor = HotKeyConflictMonitor.shared
    private weak var recording: HotKeyRecorderView?
    private var registered: [HotKeySlot: KeyCombo] = [:]
    private var verified: [HotKeySlot: KeyCombo] = [:]
    private var pending: [HotKeySlot: TimeInterval] = [:]
    private(set) var states: [HotKeySlot: HotKeyState] = [:]
    var isRecording: Bool { recording != nil }
    var onUpdate: (() -> Void)?
    var onPress: ((HotKeySlot) -> Void)?
    private var testSlot: HotKeySlot?

    func activate(only slot: HotKeySlot? = nil) {
        testSlot = slot
        refresh()
    }

    func recorder(for slot: HotKeySlot) -> HotKeyRecorderView {
        let view = HotKeyRecorderView(combo: slot.combo)
        view.setStatus(states[slot])
        view.validate = { [weak self] combo in self?.validate(combo, for: slot) }
        view.onChange = { [weak self] combo in
            if slot.combo != combo { self?.verified[slot] = nil }
            slot.combo = combo
            self?.refresh()
        }
        view.onRecordingChanged = { [weak self, weak view] active in
            guard let self, let view else { return }
            if active {
                self.recording?.cancelRecordingSilently()
                self.recording = view
                self.pending.removeAll()
                self.center.unregisterAll()
                self.onUpdate?()
            } else if self.recording === view {
                self.recording = nil
                self.refresh()
            }
        }
        return view
    }

    private func duplicate(_ combo: KeyCombo, for slot: HotKeySlot) -> Bool {
        HotKeySlot.allCases.contains { $0 != slot && $0.combo == combo }
    }

    func validate(_ combo: KeyCombo, for slot: HotKeySlot) -> String? {
        guard combo.isValid else { return L("key.failed") }
        if duplicate(combo, for: slot) {
            return L("key.duplicate")
        }
        if SystemHotKeys.isTaken(combo) { return L("key.system") }
        return center.canRegister(combo) ? nil : L("key.failed")
    }

    func suspend() {
        center.unregisterAll()
        monitor.stop()
        pending.removeAll()
    }

    func refresh(retest: Bool = false) {
        guard !isRecording else { return }
        updateMonitoring()
        pending.removeAll()
        center.unregisterAll()
        if retest { verified.removeAll() }
        states.removeAll()
        registered.removeAll()
        for slot in HotKeySlot.allCases where testSlot == nil || testSlot == slot {
            let combo = slot.combo
            guard combo.isValid else { continue }
            if duplicate(combo, for: slot) {
                states[slot] = .failed
                continue
            }
            if SystemHotKeys.isTaken(combo) {
                states[slot] = .systemConflict
                continue
            }
            let token = center.register(combo, received: { [weak self] in
                self?.verify(slot)
            }) { [weak self] in self?.onPress?(slot) }
            guard token != nil else {
                states[slot] = .failed
                continue
            }
            registered[slot] = combo
            states[slot] = verified[slot] == combo ? .verified : .awaitingVerification
        }
        onUpdate?()
    }

    func updateMonitoring() {
        guard InputPermission.isGranted else {
            monitor.stop()
            pending.removeAll()
            return
        }
        monitor.onKeyObserved = { [weak self] combo, timestamp in
            self?.observed(combo, timestamp: timestamp)
        }
        _ = monitor.start()
    }

    private func verify(_ slot: HotKeySlot) {
        pending[slot] = nil
        verified[slot] = registered[slot]
        if states[slot] != .verified {
            states[slot] = .verified
            onUpdate?()
        }
    }

    private func observed(_ combo: KeyCombo, timestamp: TimeInterval) {
        guard !isRecording, let slot = registered.first(where: { $0.value == combo })?.key else { return }
        // 菜单跟踪期仍可响应；仅 Carbon 的真实回调能确认系统注册有效。
        if slot != .pin { center.dispatchObserved(combo, timestamp: timestamp) }
        guard states[slot] == .awaitingVerification else { return }
        pending[slot] = timestamp
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { [weak self] in
            guard let self, self.pending[slot] == timestamp else { return }
            self.pending[slot] = nil
            self.states[slot] = .noResponse
            self.onUpdate?()
        }
    }
}
