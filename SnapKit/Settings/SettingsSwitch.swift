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


/// demo `.popup select`：32pt 高、8pt 圆角、白底、#EBEBEB 描边，右侧自绘三角。
/// 保留 NSPopUpButton 的菜单行为，但完全隐藏系统 bezel/箭头，文字由内部 label 绘制。
@MainActor
final class SettingsPopUpButton: NSPopUpButton {
    private let valueLabel = NSTextField(labelWithString: "")
    private let chevron = SettingsChevronView()

    convenience init() {
        self.init(frame: .zero, pullsDown: false)
    }

    override init(frame frameRect: NSRect, pullsDown flag: Bool) {
        super.init(frame: frameRect, pullsDown: flag)
        translatesAutoresizingMaskIntoConstraints = false
        isBordered = false
        bezelStyle = .regularSquare
        focusRingType = .none
        wantsLayer = true
        layer?.cornerRadius = 8
        layer?.borderWidth = 1
        layer?.masksToBounds = false
        layer?.shadowColor = NSColor.black.cgColor
        layer?.shadowOpacity = 0.05
        layer?.shadowRadius = 2
        layer?.shadowOffset = CGSize(width: 0, height: -1)

        valueLabel.font = .systemFont(ofSize: 13.5, weight: .medium)
        valueLabel.textColor = .labelColor
        valueLabel.lineBreakMode = .byTruncatingTail
        valueLabel.translatesAutoresizingMaskIntoConstraints = false
        addSubview(valueLabel)
        chevron.translatesAutoresizingMaskIntoConstraints = false
        addSubview(chevron)
        NSLayoutConstraint.activate([
            valueLabel.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 10),
            valueLabel.centerYAnchor.constraint(equalTo: centerYAnchor),
            valueLabel.trailingAnchor.constraint(lessThanOrEqualTo: chevron.leadingAnchor, constant: -6),
            chevron.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -6),
            chevron.centerYAnchor.constraint(equalTo: centerYAnchor),
            chevron.widthAnchor.constraint(equalToConstant: 7),
            chevron.heightAnchor.constraint(equalToConstant: 5)
        ])
        widthAnchor.constraint(equalToConstant: 172).isActive = true
        heightAnchor.constraint(equalToConstant: 32).isActive = true
        setAccessibilityElement(true)
        setAccessibilityRole(.popUpButton)
        updateAppearance()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override var intrinsicContentSize: NSSize { NSSize(width: 172, height: 32) }

    /// 系统 popup 的 draw 会绘制 bezel、标题和箭头；这里全部交给 layer + 子视图。
    override func draw(_ dirtyRect: NSRect) {}

    /// AppKit 传入的是父视图坐标，必须先用 super.hitTest 判断，再统一返回 self，
    /// 否则位于非零 x 的 popup 会把所有点击都判成空白（实测保存格式点不开）。
    override func hitTest(_ point: NSPoint) -> NSView? {
        guard super.hitTest(point) != nil else { return nil }
        return self
    }

    /// 设置窗口从菜单栏打开时，第一次点击也应该直接展开菜单/触发按钮。
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        updateAppearance()
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        updateAppearance()
    }

    override func addItems(withTitles itemTitles: [String]) {
        super.addItems(withTitles: itemTitles)
        refreshTitle()
    }

    override func selectItem(at index: Int) {
        super.selectItem(at: index)
        refreshTitle()
    }

    override func selectItem(withTitle title: String) {
        super.selectItem(withTitle: title)
        refreshTitle()
    }

    func refreshTitle() {
        valueLabel.stringValue = titleOfSelectedItem ?? ""
        valueLabel.textColor = .labelColor
    }

    private func updateAppearance() {
        layer?.backgroundColor = SettingsTheme.popupBackground.cgColor
        layer?.borderColor = SettingsTheme.popupBorder.cgColor
        chevron.tintColor = SettingsTheme.secondaryText
        needsDisplay = true
    }
}

/// 自绘 7×5 下拉三角。
@MainActor
private final class SettingsChevronView: NSView {
    var tintColor: NSColor = .secondaryLabelColor {
        didSet { needsDisplay = true }
    }

    override var isFlipped: Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        let path = NSBezierPath()
        path.move(to: NSPoint(x: 0, y: 0))
        path.line(to: NSPoint(x: bounds.width, y: 0))
        path.line(to: NSPoint(x: bounds.width / 2, y: bounds.height))
        path.close()
        tintColor.setFill()
        path.fill()
    }
}

/// 设置页白色按钮，固定 32pt 高，尺寸对齐 demo 的 `.btn`。
@MainActor
final class SettingsButton: NSButton {
    init(title: String, target: AnyObject?, action: Selector?) {
        super.init(frame: .zero)
        self.title = title
        self.target = target
        self.action = action
        isBordered = false
        bezelStyle = .regularSquare
        focusRingType = .none
        setButtonType(.momentaryChange)
        alignment = .center
        wantsLayer = true
        layer?.cornerRadius = 8
        layer?.borderWidth = 1
        layer?.backgroundColor = buttonBackground.cgColor
        layer?.borderColor = buttonBorder.cgColor
        layer?.shadowColor = NSColor.black.cgColor
        layer?.shadowOpacity = 0.05
        layer?.shadowRadius = 2
        layer?.shadowOffset = CGSize(width: 0, height: -1)
        translatesAutoresizingMaskIntoConstraints = false
        heightAnchor.constraint(equalToConstant: 32).isActive = true
        updateAppearance()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override var wantsUpdateLayer: Bool { true }

    override func updateLayer() {
        super.updateLayer()
        layer?.backgroundColor = buttonBackground.cgColor
        layer?.borderColor = buttonBorder.cgColor
    }

    private var buttonBackground: NSColor {
        NSApp.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            ? NSColor(srgbRed: 91.0 / 255.0, green: 91.0 / 255.0, blue: 91.0 / 255.0, alpha: 1)
            : .white
    }

    private var buttonBorder: NSColor {
        NSApp.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            ? NSColor.white.withAlphaComponent(0.14)
            : NSColor(srgbRed: 235.0 / 255.0, green: 235.0 / 255.0, blue: 235.0 / 255.0, alpha: 1)
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        updateAppearance()
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        needsDisplay = true
        updateAppearance()
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    /// demo .btn 的左右 padding 各 10px。直接按文字宽度 +20 计算，
    /// 避免 AppKit 原生按钮 cell 自带的额外留白把按钮撑宽。
    override var intrinsicContentSize: NSSize {
        let titleWidth = attributedTitle.size().width
        let width = titleWidth > 0 ? ceil(titleWidth + 20) : super.intrinsicContentSize.width
        return NSSize(width: width, height: 32)
    }

    func setButtonTitle(_ title: String) {
        self.title = title
        updateAppearance()
    }

    private func updateAppearance() {
        attributedTitle = NSAttributedString(
            string: title,
            attributes: [
                .font: NSFont.systemFont(ofSize: 14, weight: .medium),
                .foregroundColor: NSColor.labelColor
            ]
        )
        needsDisplay = true
    }
}
