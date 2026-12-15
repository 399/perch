import AppKit
import QuartzCore

/// 42×24 的自绘开关，尺寸和圆角对齐设置页 demo 的 `.switch`。
/// 使用 NSControl 而不是 NSSwitch，是因为系统开关无法精确固定成 42×24。
@MainActor
final class SettingsSwitch: NSControl {
    private let track = CAGradientLayer()
    private let knob = CAGradientLayer()
    private var isOn = false
    private var onChange: ((Bool) -> Void)?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        translatesAutoresizingMaskIntoConstraints = false
        wantsLayer = true
        layer?.masksToBounds = false

        track.cornerRadius = 12
        track.startPoint = CGPoint(x: 0.5, y: 1)
        track.endPoint = CGPoint(x: 0.5, y: 0)
        layer?.addSublayer(track)

        knob.cornerRadius = 9
        knob.startPoint = CGPoint(x: 0.5, y: 1)
        knob.endPoint = CGPoint(x: 0.5, y: 0)
        knob.shadowColor = NSColor.black.cgColor
        knob.shadowOpacity = 0.08
        knob.shadowRadius = 2
        knob.shadowOffset = CGSize(width: 0, height: -1)
        layer?.addSublayer(knob)

        setAccessibilityElement(true)
        setAccessibilityRole(.checkBox)
        setAccessibilityValue(0)
        widthAnchor.constraint(equalToConstant: 42).isActive = true
        heightAnchor.constraint(equalToConstant: 24).isActive = true
        updateColors(animated: false)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override var intrinsicContentSize: NSSize { NSSize(width: 42, height: 24) }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        track.frame = bounds
        let knobX: CGFloat = isOn ? 21 : 3
        knob.frame = CGRect(x: knobX, y: 3, width: 18, height: 18)
        CATransaction.commit()
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        updateColors(animated: false)
    }

    override func mouseDown(with event: NSEvent) {
        guard isEnabled else { return }
        setOn(!isOn, animated: true)
        onChange?(isOn)
        sendAction(action, to: target)
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func accessibilityPerformPress() -> Bool {
        guard isEnabled else { return false }
        setOn(!isOn, animated: true)
        onChange?(isOn)
        sendAction(action, to: target)
        return true
    }

    func setOn(_ on: Bool, animated: Bool) {
        guard isOn != on else { return }
        isOn = on
        setAccessibilityValue(on ? 1 : 0)
        updateColors(animated: animated)
    }

    var isOnForDiagnostics: Bool { isOn }

    private func updateColors(animated: Bool) {
        let duration: CFTimeInterval = animated ? 0.18 : 0
        let onColors = [
            NSColor(srgbRed: 47.0 / 255.0, green: 128.0 / 255.0, blue: 237.0 / 255.0, alpha: 1).cgColor,
            NSColor(srgbRed: 6.0 / 255.0, green: 104.0 / 255.0, blue: 217.0 / 255.0, alpha: 1).cgColor
        ]
        let dark = NSApp.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
        let offColor = dark
            ? NSColor(srgbRed: 72.0 / 255.0, green: 72.0 / 255.0, blue: 74.0 / 255.0, alpha: 1).cgColor
            : NSColor(srgbRed: 235.0 / 255.0, green: 235.0 / 255.0, blue: 235.0 / 255.0, alpha: 1).cgColor
        let colors = isOn ? onColors : [offColor, offColor]

        CATransaction.begin()
        CATransaction.setAnimationDuration(duration)
        track.colors = colors
        track.borderWidth = isOn ? 0 : 0
        track.borderColor = NSColor.clear.cgColor
        knob.colors = [
            NSColor.white.cgColor,
            NSColor(srgbRed: 247.0 / 255.0, green: 247.0 / 255.0, blue: 247.0 / 255.0, alpha: 1).cgColor
        ]
        let targetX: CGFloat = isOn ? 21 : 3
        let oldFrame = knob.frame
        knob.frame = CGRect(x: targetX, y: 3, width: 18, height: 18)
        if animated {
            let animation = CABasicAnimation(keyPath: "position.x")
            animation.fromValue = oldFrame.midX
            animation.toValue = knob.frame.midX
            animation.duration = duration
            animation.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            knob.add(animation, forKey: "snapkit.switch.knob")
        }
        CATransaction.commit()
    }
}


/// 按钮和格式选择器共享表面；用 AppKit 的高亮状态跟踪拖出、松开和键盘激活。
@MainActor
class SettingsButton: NSButton {
    private var hovering = false
    private var pressed = false
    private var tracking: NSTrackingArea?
    var expanded = false { didSet { needsDisplay = true } }
    var isOption = false

    init(title: String, target: AnyObject?, action: Selector?) {
        super.init(frame: .zero)
        self.target = target
        self.action = action
        isBordered = false
        bezelStyle = .regularSquare
        setButtonType(.momentaryPushIn)
        (cell as? NSButtonCell)?.highlightsBy = []
        wantsLayer = true
        layer?.cornerRadius = 8
        layer?.borderWidth = 1
        layer?.shadowColor = NSColor.black.cgColor
        layer?.shadowOpacity = 0.05
        layer?.shadowRadius = 2
        layer?.shadowOffset = CGSize(width: 0, height: -1)
        translatesAutoresizingMaskIntoConstraints = false
        heightAnchor.constraint(equalToConstant: 32).isActive = true
        setLabel(title)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    func setLabel(_ text: String, size: CGFloat = 14, inset: CGFloat = 0) {
        let style = NSMutableParagraphStyle()
        style.alignment = inset == 0 ? .center : .left
        style.firstLineHeadIndent = inset
        attributedTitle = NSAttributedString(string: text, attributes: [
            .font: NSFont.systemFont(ofSize: size, weight: .medium),
            .foregroundColor: SettingsTheme.primaryText, .paragraphStyle: style
        ])
        invalidateIntrinsicContentSize()
    }

    override var intrinsicContentSize: NSSize {
        NSSize(width: ceil(attributedTitle.size().width) + 22, height: 32)
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let tracking { removeTrackingArea(tracking) }
        let area = NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self)
        addTrackingArea(area)
        tracking = area
    }
    override func mouseEntered(with event: NSEvent) { hovering = true; needsDisplay = true }
    override func mouseExited(with event: NSEvent) { hovering = false; needsDisplay = true }
    override func viewDidChangeEffectiveAppearance() { super.viewDidChangeEffectiveAppearance(); needsDisplay = true }
    override var wantsUpdateLayer: Bool { true }
    override func updateLayer() {
        super.updateLayer()
        if pressed != isHighlighted {
            pressed = isHighlighted
            animatePress(pressed)
        }
        let active = pressed || expanded
        let hover = hovering && isEnabled
        let dark = SettingsTheme.isDark
        let normal = isOption ? SettingsTheme.contentBackground : SettingsTheme.popupBackground
        let shade = active ? (dark ? 112 : 235) : (dark ? (isOption ? 48 : 101) : 247)
        let bg = active || hover || (isOption && state == .on) ? NSColor(srgbRed: CGFloat(shade)/255, green: CGFloat(shade)/255, blue: CGFloat(shade)/255, alpha: 1) : normal
        let border = active || hover ? SettingsTheme.primaryText.withAlphaComponent(active ? 0.28 : 0.18) : SettingsTheme.popupBorder
        guard let layer else { return }
        if !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            for (key, previous, color) in [("backgroundColor", layer.backgroundColor, bg), ("borderColor", layer.borderColor, border)] {
                guard let old = previous, old != color.cgColor else { continue }
                let fade = CABasicAnimation(keyPath: key)
                fade.fromValue = layer.presentation()?.value(forKey: key) ?? old
                fade.toValue = color.cgColor
                fade.duration = 0.15
                fade.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
                layer.add(fade, forKey: key)
            }
        }
        layer.backgroundColor = bg.cgColor
        layer.borderColor = border.cgColor
    }

    private func animatePress(_ flag: Bool) {
        guard !isOption, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion, let layer else { return }
        let animation = CABasicAnimation(keyPath: "transform")
        let dx = bounds.width * (0.5 - layer.anchorPoint.x) * 0.02
        let dy = bounds.height * (0.5 - layer.anchorPoint.y) * 0.02
        let down = CATransform3DScale(CATransform3DMakeTranslation(dx, dy, 0), 0.98, 0.98, 1)
        animation.fromValue = layer.presentation()?.transform ?? (flag ? CATransform3DIdentity : down)
        animation.toValue = flag ? down : CATransform3DIdentity
        animation.duration = flag ? 0.22 : 0.42
        animation.timingFunction = CAMediaTimingFunction(controlPoints: 0.4, 0, 0.2, 1)
        animation.fillMode = .forwards
        animation.isRemovedOnCompletion = !flag
        layer.add(animation, forKey: "press")
    }
}

/// 格式选项用同一套按钮，不依赖系统菜单的蓝色选中条或系统字号。
@MainActor
final class SettingsPopUpButton: SettingsButton {
    private var titles: [String] = []
    private(set) var indexOfSelectedItem = -1
    var numberOfItems: Int { titles.count }
    private let arrow = NSImageView()
    private var list: SettingsListPanel?
    private var outsideClick: Any?

    init() {
        super.init(title: "", target: nil, action: nil)
        widthAnchor.constraint(equalToConstant: 172).isActive = true
        alignment = .left
        arrow.image = TablerIcon.chevronDown.image(pointSize: 16)
        arrow.contentTintColor = SettingsTheme.secondaryText
        arrow.translatesAutoresizingMaskIntoConstraints = false
        arrow.wantsLayer = true
        addSubview(arrow)
        NSLayoutConstraint.activate([arrow.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -7),
                                     arrow.centerYAnchor.constraint(equalTo: centerYAnchor)])
        setAccessibilityRole(.popUpButton)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override var intrinsicContentSize: NSSize { NSSize(width: 172, height: 32) }
    override func hitTest(_ point: NSPoint) -> NSView? { super.hitTest(point) == nil ? nil : self }
    func addItems(withTitles items: [String]) {
        titles.append(contentsOf: items)
        if indexOfSelectedItem < 0 { selectItem(at: 0) }
    }
    func selectItem(at index: Int) {
        guard titles.indices.contains(index) else { return }
        indexOfSelectedItem = index
        setLabel(titles[index], size: 13.5, inset: 10)
        setAccessibilityValue(titles[index])
    }

    override func sendAction(_ action: Selector?, to target: Any?) -> Bool {
        if let list { list.dismiss(); return true }
        guard let window, !titles.isEmpty else { return false }
        let panel = SettingsListPanel(titles: titles, selected: indexOfSelectedItem, width: bounds.width)
        list = panel
        setOpen(true)
        outsideClick = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] event in
            guard let self, let list = self.list, event.window !== list else { return event }
            let onTrigger = event.window === self.window && self.bounds.contains(self.convert(event.locationInWindow, from: nil))
            list.dismiss()
            return onTrigger ? nil : event
        }
        panel.onDismiss = { [weak self] index in
            guard let self else { return }
            if let monitor = self.outsideClick { NSEvent.removeMonitor(monitor) }
            self.outsideClick = nil
            self.list = nil
            self.setOpen(false)
            if let index { self.commit(index) }
        }
        let rect = window.convertToScreen(convert(bounds, to: nil))
        var y = rect.minY - panel.frame.height - 4
        if let screen = window.screen, y < screen.visibleFrame.minY { y = rect.maxY + 4 }
        panel.setFrameOrigin(NSPoint(x: rect.minX, y: y))
        window.addChildWindow(panel, ordered: .above)
        panel.makeKeyAndOrderFront(nil)
        return true
    }
    private func commit(_ index: Int) {
        selectItem(at: index)
        _ = super.sendAction(action, to: target)
    }
    private func setOpen(_ value: Bool) {
        expanded = value
        setAccessibilityExpanded(value)
        guard let layer = arrow.layer else { return }
        let x = arrow.bounds.width * (0.5 - layer.anchorPoint.x)
        let y = arrow.bounds.height * (0.5 - layer.anchorPoint.y)
        let angle: CGFloat = value ? .pi : 0
        let transform = CATransform3DRotate(CATransform3DMakeTranslation(x, y, 0), angle, 0, 0, 1)
        let target = CATransform3DTranslate(transform, -x, -y, 0)
        let rotation = CABasicAnimation(keyPath: "transform")
        rotation.fromValue = layer.presentation()?.transform ?? layer.transform
        rotation.toValue = target
        rotation.duration = 0.2
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer.transform = target
        if !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion { layer.add(rotation, forKey: "expand") }
        CATransaction.commit()
    }
    override func keyDown(with event: NSEvent) {
        if [36, 125, 126].contains(event.keyCode) { performClick(nil) } else { super.keyDown(with: event) }
    }
    func closeList() { list?.dismiss() }
    override func viewWillMove(toWindow newWindow: NSWindow?) {
        if newWindow == nil { list?.dismiss() }
        super.viewWillMove(toWindow: newWindow)
    }
}

@MainActor
private final class SettingsListPanel: NSPanel {
    var onDismiss: ((Int?) -> Void)?
    private var options: [SettingsButton] = []
    private var cursor: Int
    override var canBecomeKey: Bool { true }

    init(titles: [String], selected: Int, width: CGFloat) {
        cursor = selected
        let rect = NSRect(x: 0, y: 0, width: width, height: CGFloat(titles.count * 36 + 6))
        super.init(contentRect: rect, styleMask: [.borderless], backing: .buffered, defer: false)
        isReleasedWhenClosed = false
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        let stack = NSStackView(frame: rect)
        stack.orientation = .vertical
        stack.spacing = 4
        stack.edgeInsets = NSEdgeInsets(top: 5, left: 5, bottom: 5, right: 5)
        stack.wantsLayer = true
        stack.layer?.backgroundColor = SettingsTheme.contentBackground.cgColor
        stack.layer?.cornerRadius = 14
        stack.layer?.borderWidth = 1
        stack.layer?.borderColor = SettingsTheme.popupBorder.cgColor
        contentView = stack
        for (index, title) in titles.enumerated() {
            let row = SettingsButton(title: title, target: self, action: #selector(choose(_:)))
            row.tag = index
            row.isOption = true
            row.alignment = .left
            row.setLabel(title, inset: 8)
            row.layer?.cornerRadius = 10
            row.layer?.borderWidth = 0
            row.layer?.shadowOpacity = 0
            row.widthAnchor.constraint(equalToConstant: width - 10).isActive = true
            row.state = index == selected ? .on : .off
            row.setAccessibilitySelected(index == selected)
            options.append(row)
            stack.addArrangedSubview(row)
        }
    }
    @objc private func choose(_ sender: NSButton) { dismiss(sender.tag) }
    override func resignKey() { super.resignKey(); dismiss() }
    override func cancelOperation(_ sender: Any?) { dismiss() }
    override func sendEvent(_ event: NSEvent) {
        guard event.type == .keyDown else { super.sendEvent(event); return }
        switch event.keyCode {
        case 53: dismiss()
        case 36, 76, 49: dismiss(cursor)
        case 125, 126:
            cursor = min(options.count - 1, max(0, cursor + (event.keyCode == 125 ? 1 : -1)))
            for row in options { row.state = row.tag == cursor ? .on : .off; row.needsDisplay = true }
        case 48:
            let owner = parent
            dismiss()
            owner?.sendEvent(event)
        default:
            if let key = event.charactersIgnoringModifiers, !key.isEmpty,
               let index = options.firstIndex(where: { $0.attributedTitle.string.lowercased().hasPrefix(key.lowercased()) }) {
                dismiss(index)
            } else { super.sendEvent(event) }
        }
    }
    func dismiss(_ index: Int? = nil) {
        guard let callback = onDismiss else { return }
        onDismiss = nil
        parent?.removeChildWindow(self)
        orderOut(nil)
        callback(index)
    }
}
