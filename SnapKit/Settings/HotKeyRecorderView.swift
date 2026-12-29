import AppKit
import QuartzCore

/// 一个按键徽标。修饰键单独成块，主键单独成块，尺寸对齐 demo 的 `.keycaps kbd`。
private final class KeyCapView: NSView {
    private let text: String
    private let attributes: [NSAttributedString.Key: Any]

    init(text: String) {
        self.text = text
        self.attributes = [
            .font: NSFont.systemFont(ofSize: 12, weight: .semibold),
            .foregroundColor: SettingsTheme.secondaryText
        ]
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        setContentHuggingPriority(.required, for: .horizontal)
        setContentCompressionResistancePriority(.required, for: .horizontal)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override var intrinsicContentSize: NSSize {
        let textWidth = (text as NSString).size(withAttributes: attributes).width
        return NSSize(width: max(20, ceil(textWidth) + 12), height: 20)
    }

    /// 键帽只负责绘制，点击要落到外层键帽框的录制手势上。
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func draw(_ dirtyRect: NSRect) {
        let path = NSBezierPath(roundedRect: bounds, xRadius: 6, yRadius: 6)
        SettingsTheme.keycapBackground.setFill()
        path.fill()

        let size = (text as NSString).size(withAttributes: attributes)
        let origin = CGPoint(
            x: bounds.midX - size.width / 2,
            y: bounds.midY - size.height / 2
        )
        (text as NSString).draw(at: origin, withAttributes: attributes)
    }
}

/// 未设置态的「点击设置」也只负责显示，点击穿透到外层键帽框。
private final class PassthroughLabel: NSTextField {
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}

/// 键帽外框：白底 / #EBEBEB 边框 / 小阴影，对齐 demo 的 `.keypill`。
private final class KeyPillView: NSView {
    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        translatesAutoresizingMaskIntoConstraints = false
        wantsLayer = true
        layer?.cornerRadius = 8
        layer?.borderWidth = 1
        layer?.shadowColor = NSColor.black.cgColor
        layer?.shadowOpacity = 0.05
        layer?.shadowRadius = 2
        layer?.shadowOffset = CGSize(width: 0, height: -1)
        updateColors()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override var wantsUpdateLayer: Bool { true }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        updateColors()
    }

    func updateColors() {
        layer?.backgroundColor = SettingsTheme.recorderBackground.cgColor
        layer?.borderColor = SettingsTheme.popupBorder.cgColor
    }
}

/// 键帽框尾部的清除按钮：16pt 圆形 ✕，hover 变红。
private final class ClearButton: NSButton {
    private var hovering = false

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        translatesAutoresizingMaskIntoConstraints = false
        isBordered = false
        bezelStyle = .regularSquare
        focusRingType = .none
        setButtonType(.momentaryChange)
        wantsLayer = true
        layer?.cornerRadius = 8
        setContentHuggingPriority(.required, for: .horizontal)
        setContentCompressionResistancePriority(.required, for: .horizontal)
        widthAnchor.constraint(equalToConstant: 16).isActive = true
        heightAnchor.constraint(equalToConstant: 16).isActive = true
        title = ""
        image = TablerIcon.close.image(pointSize: 12)
        contentTintColor = .systemRed
        setAccessibilityLabel(L("key.clear"))
        updateColors()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override var wantsUpdateLayer: Bool { true }

    override func updateLayer() {
        layer?.opacity = isHighlighted ? 0.65 : 1
        layer?.backgroundColor = (NSColor.systemRed.withAlphaComponent(hovering ? 0.23 : 0.09)).cgColor
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        updateColors()
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        for area in trackingAreas { removeTrackingArea(area) }
        addTrackingArea(NSTrackingArea(
            rect: bounds,
            options: [.mouseEnteredAndExited, .activeInActiveApp, .inVisibleRect],
            owner: self,
            userInfo: nil
        ))
    }

    override func mouseEntered(with event: NSEvent) {
        hovering = true
        updateColors()
    }

    override func mouseExited(with event: NSEvent) {
        hovering = false
        updateColors()
    }

    private func updateColors() {
        needsDisplay = true
        layer?.opacity = isHighlighted ? 0.65 : 1
        layer?.backgroundColor = (NSColor.systemRed.withAlphaComponent(hovering ? 0.23 : 0.09)).cgColor
    }
}

/// 录制提示条：与键帽外框一致的白底 / #EBEBEB 边 / 小阴影，只显示提示文字。
/// 状态点单独放在行首，由 HotKeyRecorderView 控制呼吸。
private final class RecordingPillView: NSView {
    private let label = NSTextField(labelWithString: L("key.prompt"))

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        translatesAutoresizingMaskIntoConstraints = false
        wantsLayer = true
        layer?.cornerRadius = 8
        layer?.borderWidth = 1
        layer?.shadowColor = NSColor.black.cgColor
        layer?.shadowOpacity = 0.05
        layer?.shadowRadius = 2
        layer?.shadowOffset = CGSize(width: 0, height: -1)

        label.font = .systemFont(ofSize: 13, weight: .medium)
        label.textColor = SettingsTheme.secondaryText
        label.translatesAutoresizingMaskIntoConstraints = false
        addSubview(label)
        NSLayoutConstraint.activate([
            widthAnchor.constraint(equalTo: label.widthAnchor, constant: 24),
            heightAnchor.constraint(equalToConstant: 32),
            label.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 12),
            label.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -12),
            label.centerYAnchor.constraint(equalTo: centerYAnchor)
        ])
        updateColors()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override var wantsUpdateLayer: Bool { true }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        updateColors()
    }

    func setMessage(_ text: String, isError: Bool) {
        label.stringValue = text
        label.textColor = isError ? .systemRed : SettingsTheme.secondaryText
    }

    private func updateColors() {
        layer?.backgroundColor = SettingsTheme.recorderBackground.cgColor
        layer?.borderColor = SettingsTheme.popupBorder.cgColor
    }
}

/// 点击键帽框进入录制，框尾 × 清除；录制时键帽框隐藏，提示条接管。
/// 状态点在键帽框外：灰=未设置，绿=可用，红=冲突，录制中绿点呼吸。
@MainActor
final class HotKeyRecorderView: NSView, NSGestureRecognizerDelegate {
    var combo: KeyCombo {
        didSet { rebuildBadges() }
    }
    var onChange: ((KeyCombo) -> Void)?
    /// 返回 nil 表示可用；返回字符串表示不可用，录制会继续并显示原因。
    var validate: ((KeyCombo) -> String?)?
    var onRecordingChanged: ((Bool) -> Void)?

    private let stateDot = NSView()
    private let keyPill = KeyPillView()
    private let pillContent = NSStackView()
    private let badgeStack = NSStackView()
    private let placeholder = PassthroughLabel(labelWithString: L("key.empty"))
    private let clearButton = ClearButton()
    private let recordingPill = RecordingPillView()
    private let cancelButton = SettingsButton(title: L("cancel"), target: nil, action: nil)
    private let contentStack = NSStackView()

    private var isRecording = false
    private var keyMonitor: Any?
    private var statusState: HotKeyState?
    private var validationError: String?
    private var hasValidationError = false

    init(combo: KeyCombo) {
        self.combo = combo
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        heightAnchor.constraint(equalToConstant: 32).isActive = true
        toolTip = L("key.click")

        stateDot.translatesAutoresizingMaskIntoConstraints = false
        stateDot.wantsLayer = true
        stateDot.layer?.cornerRadius = 4
        stateDot.setContentHuggingPriority(.required, for: .horizontal)
        stateDot.setContentCompressionResistancePriority(.required, for: .horizontal)

        badgeStack.orientation = .horizontal
        badgeStack.alignment = .centerY
        badgeStack.spacing = 4

        placeholder.font = .systemFont(ofSize: 13)
        placeholder.textColor = SettingsTheme.secondaryText
        placeholder.translatesAutoresizingMaskIntoConstraints = false

        clearButton.target = self
        clearButton.action = #selector(clearCombo)

        pillContent.orientation = .horizontal
        pillContent.alignment = .centerY
        pillContent.spacing = 4
        pillContent.translatesAutoresizingMaskIntoConstraints = false
        pillContent.addArrangedSubview(badgeStack)
        pillContent.addArrangedSubview(placeholder)
        pillContent.addArrangedSubview(clearButton)
        keyPill.addSubview(pillContent)
        NSLayoutConstraint.activate([
            keyPill.heightAnchor.constraint(equalToConstant: 32),
            keyPill.widthAnchor.constraint(equalTo: pillContent.widthAnchor, constant: 12),
            pillContent.leadingAnchor.constraint(equalTo: keyPill.leadingAnchor, constant: 6),
            pillContent.trailingAnchor.constraint(equalTo: keyPill.trailingAnchor, constant: -6),
            pillContent.centerYAnchor.constraint(equalTo: keyPill.centerYAnchor)
        ])
        keyPill.setContentHuggingPriority(.required, for: .horizontal)
        keyPill.setContentCompressionResistancePriority(.required, for: .horizontal)

        let keyClick = NSClickGestureRecognizer(target: self, action: #selector(keyPillClicked(_:)))
        keyClick.delegate = self
        keyPill.addGestureRecognizer(keyClick)

        cancelButton.target = self
        cancelButton.action = #selector(cancelAction)
        cancelButton.setContentHuggingPriority(.required, for: .horizontal)
        cancelButton.setContentCompressionResistancePriority(.required, for: .horizontal)

        recordingPill.isHidden = true
        cancelButton.isHidden = true

        contentStack.orientation = .horizontal
        contentStack.alignment = .centerY
        contentStack.spacing = 8
        contentStack.translatesAutoresizingMaskIntoConstraints = false
        contentStack.addArrangedSubview(stateDot)
        contentStack.addArrangedSubview(keyPill)
        contentStack.addArrangedSubview(recordingPill)
        contentStack.addArrangedSubview(cancelButton)
        addSubview(contentStack)
        NSLayoutConstraint.activate([
            contentStack.leadingAnchor.constraint(equalTo: leadingAnchor),
            contentStack.trailingAnchor.constraint(equalTo: trailingAnchor),
            contentStack.topAnchor.constraint(equalTo: topAnchor),
            contentStack.bottomAnchor.constraint(equalTo: bottomAnchor),
            stateDot.widthAnchor.constraint(equalToConstant: 8),
            stateDot.heightAnchor.constraint(equalToConstant: 8)
        ])
        rebuildBadges()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override var intrinsicContentSize: NSSize {
        let width = contentStack.fittingSize.width
        return NSSize(width: ceil(width), height: 32)
    }

    override var acceptsFirstResponder: Bool { true }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    func gestureRecognizerShouldBegin(_ gestureRecognizer: NSGestureRecognizer) -> Bool {
        guard gestureRecognizer.view === keyPill else { return true }
        let point = gestureRecognizer.location(in: pillContent)
        return clearButton.isHidden || !clearButton.frame.contains(point)
    }

    override func keyDown(with event: NSEvent) {
        if isRecording {
            handleKey(event)
        } else {
            super.keyDown(with: event)
        }
    }

    override func viewWillMove(toWindow newWindow: NSWindow?) {
        if newWindow == nil { endRecording() }
        super.viewWillMove(toWindow: newWindow)
    }

    override func resignFirstResponder() -> Bool {
        endRecording()
        return true
    }

    @objc func cancelRecording() {
        endRecording()
    }

    /// 同一时间只保留一个录制框时使用：静默结束，不触发全局热键恢复。
    func cancelRecordingSilently() {
        endRecording(notify: false)
    }

    /// 状态点颜色：灰=未设置，绿=可用，红=异常。
    func setStatus(_ state: HotKeyState?) {
        statusState = state
        toolTip = state?.title ?? L("key.click")
        setAccessibilityValue(combo.display + " " + (state?.title ?? ""))
        updateStatusDot()
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        NotificationCenter.default.removeObserver(self, name: NSWindow.didResignKeyNotification, object: nil)
        if let window {
            NotificationCenter.default.addObserver(self, selector: #selector(cancelRecording),
                                                   name: NSWindow.didResignKeyNotification, object: window)
        }
    }

    var isRecordingForDiagnostics: Bool { isRecording }
    var badgePartsForDiagnostics: [String] { combo.badgeParts }
    var recordingPillVisibleForDiagnostics: Bool { !recordingPill.isHidden }
    var recordingPillBreathingForDiagnostics: Bool { isDotBreathing }
    var recordingPillFrameBreathingForDiagnostics: Bool { false }
    var recordingPillDotBreathingForDiagnostics: Bool { isDotBreathing }
    var statusDotColorForDiagnostics: NSColor? {
        stateDot.layer?.backgroundColor.flatMap(NSColor.init(cgColor:))
    }
    var isUnsetForDiagnostics: Bool { !combo.isValid }

    func beginRecordingForDiagnostics() { beginRecording() }

    func clearForDiagnostics() { clearCombo() }

    // MARK: - 录制

    @objc private func keyPillClicked(_ gesture: NSClickGestureRecognizer) {
        guard !isRecording else { return }
        let point = gesture.location(in: pillContent)
        if !clearButton.isHidden, clearButton.frame.contains(point) { return }
        beginRecording()
    }

    @objc private func clearCombo() {
        guard !isRecording else { return }
        combo = .unset
        statusState = nil
        validationError = nil
        hasValidationError = false
        onChange?(combo)
        updateStatusDot()
    }

    @objc private func cancelAction() {
        endRecording()
        window?.makeFirstResponder(nil)
    }

    private func beginRecording() {
        guard !isRecording else { return }
        validationError = nil
        hasValidationError = false
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        window?.makeFirstResponder(self)
        isRecording = true
        recordingPill.setMessage(L("key.prompt"), isError: false)
        setRecordingUI(true)
        installMonitor()
        onRecordingChanged?(true)
    }

    private func installMonitor() {
        guard keyMonitor == nil else { return }
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, self.isRecording, event.window === self.window else { return event }
            self.handleKey(event)
            return nil
        }
    }

    private func endRecording(notify: Bool = true) {
        guard isRecording || keyMonitor != nil else { return }
        isRecording = false
        validationError = nil
        hasValidationError = false
        if let monitor = keyMonitor {
            NSEvent.removeMonitor(monitor)
            keyMonitor = nil
        }
        setRecordingUI(false)
        if notify { onRecordingChanged?(false) }
    }

    private func setRecordingUI(_ recording: Bool) {
        keyPill.isHidden = recording
        recordingPill.isHidden = !recording
        cancelButton.isHidden = !recording
        updateStatusDot()
        invalidateIntrinsicContentSize()
        needsLayout = true
    }

    private func handleKey(_ event: NSEvent) {
        if event.keyCode == 53 { // Esc
            endRecording()
            window?.makeFirstResponder(nil)
            return
        }

        validationError = nil
        hasValidationError = false
        guard let newCombo = KeyCombo.from(event: event) else {
            showValidationError(L("key.unknown"))
            return
        }

        if let error = validate?(newCombo) {
            showValidationError(error)
            return
        }

        combo = newCombo
        onChange?(newCombo)
        endRecording()
        window?.makeFirstResponder(nil)
    }

    private func showValidationError(_ message: String) {
        NSSound.beep()
        validationError = message
        hasValidationError = true
        recordingPill.setMessage(message, isError: true)
        updateStatusDot()
    }

    private func rebuildBadges() {
        for view in badgeStack.arrangedSubviews {
            badgeStack.removeArrangedSubview(view)
            view.removeFromSuperview()
        }
        for part in combo.badgeParts {
            badgeStack.addArrangedSubview(KeyCapView(text: part))
        }
        let configured = combo.isValid
        badgeStack.isHidden = !configured
        placeholder.isHidden = configured
        clearButton.isHidden = !configured
        updateStatusDot()
        invalidateIntrinsicContentSize()
        needsLayout = true
    }

    private var isDotBreathing: Bool {
        stateDot.layer?.animation(forKey: "snapkit.dotBreathing") != nil
    }

    private func updateStatusDot() {
        let color: NSColor
        if hasValidationError {
            color = .systemRed
        } else if isRecording {
            color = .systemGreen
            startDotBreathing()
        } else {
            stopDotBreathing()
            if !combo.isValid {
                color = .tertiaryLabelColor
            } else {
                color = statusState?.color ?? .secondaryLabelColor
            }
        }
        stateDot.layer?.backgroundColor = color.cgColor
        if hasValidationError { stopDotBreathing() }
    }

    private func startDotBreathing() {
        guard !isDotBreathing, let layer = stateDot.layer else { return }
        let animation = CABasicAnimation(keyPath: "opacity")
        animation.fromValue = 1.0
        animation.toValue = 0.35
        animation.duration = 0.85
        animation.autoreverses = true
        animation.repeatCount = .infinity
        animation.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        layer.add(animation, forKey: "snapkit.dotBreathing")
    }

    private func stopDotBreathing() {
        stateDot.layer?.removeAnimation(forKey: "snapkit.dotBreathing")
    }
}
