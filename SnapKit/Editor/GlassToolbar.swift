import AppKit
import QuartzCore

/// 只模糊工具条覆盖的区域；上方的控件不参与系统 vibrancy 混色。
final class GlassToolbar: NSView {
    private let blur = NSVisualEffectView()
    var onImage = false {
        didSet {
            blur.blendingMode = onImage ? .withinWindow : .behindWindow
            refresh()
        }
    }
    private let veil = CAGradientLayer()
    private let rim = CALayer()

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.shadowColor = NSColor.black.withAlphaComponent(0.68).cgColor
        layer?.shadowOpacity = 0.24
        layer?.shadowRadius = 9
        layer?.shadowOffset = CGSize(width: 0, height: -3)
        blur.blendingMode = .behindWindow
        blur.state = .active
        blur.wantsLayer = true
        blur.layer?.masksToBounds = true
        addSubview(blur)
        let surface = NSView(frame: bounds)
        surface.wantsLayer = true
        surface.autoresizingMask = [.width, .height]
        addSubview(surface)
        surface.layer?.addSublayer(veil)
        surface.layer?.addSublayer(rim)
        veil.masksToBounds = true
        rim.borderWidth = 1
        veil.startPoint = CGPoint(x: 0.5, y: 1)
        veil.endPoint = CGPoint(x: 0.5, y: 0)
        for item in [blur.layer, veil, rim] { item?.cornerCurve = .circular }
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(refresh),
            name: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification, object: nil)
        refresh()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        refresh()
    }

    @objc func refresh() {
        let dark = effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
        let solid = NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency
        let base = dark
            ? NSColor(srgbRed: 0.10, green: 0.13, blue: 0.18, alpha: 1)
            : NSColor(srgbRed: 0.93, green: 0.95, blue: 0.98, alpha: 1)
        let tuning = ToolbarTuning.shared
        let opacity = solid ? 1 : (onImage ? 0.64 : 1 - tuning[.transparency] / 100)
        let falloff = min(0.06, opacity, 1 - opacity)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        blur.material = tuning.material
        blur.isHidden = solid || tuning[.blur] == 0
        blur.alphaValue = tuning[.blur] / 100
        veil.colors = [base.withAlphaComponent(opacity + falloff).cgColor,
                       base.withAlphaComponent(opacity - falloff).cgColor]
        // 参考 MiniMax 的 24% 底色与 32% 白边。浅色随底板调整，避免高透明时出现白圈。
        // 参考图的重点不是白色外框，而是浅灰底、白色内高光和柔和外阴影。
        let rimBase = dark ? 0.34 : 0.54
        rim.borderColor = NSColor.white.withAlphaComponent(solid ? 0.65 : rimBase).cgColor
        layer?.shadowColor = NSColor.black.withAlphaComponent(dark ? 0.75 : 0.38).cgColor
        layer?.shadowOpacity = 0.34
        layer?.shadowRadius = 8
        layer?.shadowOffset = CGSize(width: 0, height: -2)
        CATransaction.commit()
    }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        blur.frame = bounds
        veil.frame = bounds
        rim.frame = bounds
        let radius = min(24, bounds.height / 2)
        for item in [blur.layer, veil, rim] { item?.cornerRadius = radius }
        CATransaction.commit()
    }
}

class GlassToolButton: NSButton {
    var selectedTool = false {
        didSet {
            setAccessibilitySelected(selectedTool)
            needsDisplay = true
        }
    }
    var isClose = false
    private var hovered = false { didSet { needsDisplay = true } }
    private var area: NSTrackingArea?
    override var wantsUpdateLayer: Bool { true }
    override var acceptsFirstResponder: Bool { isEnabled }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let area { removeTrackingArea(area) }
        let tracking = NSTrackingArea(rect: .zero, options: [.activeAlways, .inVisibleRect, .mouseEnteredAndExited], owner: self)
        addTrackingArea(tracking)
        area = tracking
    }
    override func mouseEntered(with event: NSEvent) { hovered = true }
    override func mouseExited(with event: NSEvent) { hovered = false }
    override func viewDidHide() { super.viewDidHide(); hovered = false }
    override func viewDidChangeEffectiveAppearance() { super.viewDidChangeEffectiveAppearance(); needsDisplay = true }
    override func becomeFirstResponder() -> Bool { needsDisplay = true; return super.becomeFirstResponder() }
    override func resignFirstResponder() -> Bool { needsDisplay = true; return super.resignFirstResponder() }

    override func updateLayer() {
        super.updateLayer()
        guard let layer else { return }
        let dark = effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
        let focus = window?.firstResponder === self && isEnabled
        let hover = hovered && isEnabled
        let blue = NSColor(srgbRed: 0, green: 148/255, blue: 252/255, alpha: 1)
        let accent: NSColor = blue
        let semanticAccent = isClose ? NSColor.systemRed : blue
        let face: NSColor
        if isHighlighted && isEnabled {
            face = accent.withAlphaComponent(dark ? 0.46 : 0.32)
        } else if selectedTool {
            face = blue.withAlphaComponent(hover ? 0.30 : (dark ? 0.27 : 0.18))
        } else if hover || focus {
            face = NSColor.white.withAlphaComponent(dark ? 0.19 : 0.86)
        } else {
            face = NSColor.white.withAlphaComponent(isEnabled ? (dark ? 0.07 : 0.48) : 0)
        }
        // 浅色底上用低对比冷灰边收住高光；深色底仍由透白面形成轮廓。
        let edge: NSColor
        if focus || selectedTool {
            edge = focus ? semanticAccent : blue.withAlphaComponent(0.65)
        } else if dark {
            edge = NSColor.white.withAlphaComponent(hover ? 0.30 : 0.09)
        } else {
            edge = NSColor(srgbRed: 0.12, green: 0.18, blue: 0.25, alpha: hover ? 0.19 : 0.10)
        }
        if let old = layer.backgroundColor, old != face.cgColor, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            let fade = CABasicAnimation(keyPath: "backgroundColor")
            fade.fromValue = layer.presentation()?.backgroundColor ?? old
            fade.toValue = face.cgColor
            fade.duration = isHighlighted ? 0.055 : 0.14
            layer.add(fade, forKey: "face")
        }
        // 角标采用工具条同款：浅灰玻璃底 + 白色内高光 + 柔和外阴影。
        let pin = self is PinCornerButton
        if pin {
            let pinHighlight = hovered || isHighlighted
            layer.backgroundColor = NSColor(srgbRed: 0.76, green: 0.78, blue: 0.81, alpha: pinHighlight ? 0.62 : 0.46).cgColor
            layer.borderColor = NSColor.white.withAlphaComponent(pinHighlight ? 0.92 : 0.64).cgColor
            layer.borderWidth = pinHighlight ? 1.2 : 0.8
            layer.shadowColor = NSColor.black.withAlphaComponent(dark ? 0.70 : 0.34).cgColor
            layer.shadowOpacity = 0.30
            layer.shadowRadius = 8
            layer.shadowOffset = CGSize(width: 0, height: -2)
        } else {
            layer.backgroundColor = face.cgColor
            layer.borderColor = edge.cgColor
            layer.borderWidth = !isEnabled ? 0 : focus ? 2 : selectedTool ? 1 : 0.5
        }
    }
}

/// 贴图查看态的两个独立角标；复用工具条按钮的玻璃、描边和状态逻辑。
final class PinCornerButton: GlassToolButton {
    private var pinHovered = false { didSet { needsDisplay = true } }

    init(icon: TablerIcon, label: String) {
        super.init(frame: NSRect(x: 0, y: 0, width: 28, height: 28))
        title = ""
        image = icon.image(pointSize: 17)
        imagePosition = .imageOnly
        isClose = icon == .close
        contentTintColor = isClose ? .systemRed : .labelColor
        isBordered = false
        bezelStyle = .regularSquare
        focusRingType = .none
        wantsLayer = true
        layer?.cornerRadius = 14
        layer?.shadowColor = NSColor.black.withAlphaComponent(0.7).cgColor
        layer?.shadowOpacity = 0.16
        layer?.shadowRadius = 6
        layer?.shadowOffset = CGSize(width: 0, height: -2)
        setAccessibilityLabel(label)
        toolTip = label
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.activeAlways, .inVisibleRect, .mouseEnteredAndExited], owner: self))
    }

    override func mouseEntered(with event: NSEvent) { pinHovered = true; super.mouseEntered(with: event) }
    override func mouseExited(with event: NSEvent) { pinHovered = false; super.mouseExited(with: event) }
    override func updateLayer() {
        super.updateLayer()
        let dark = effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
        let high = pinHovered || isHighlighted
        // 与工具条外围一致：灰色玻璃底、灰色描边、柔和黑色外阴影；不使用白色描边。
        let base = dark
            ? NSColor(srgbRed: 0.16, green: 0.18, blue: 0.22, alpha: high ? 0.78 : 0.62)
            : NSColor(srgbRed: 0.78, green: 0.80, blue: 0.83, alpha: high ? 0.86 : 0.72)
        let rim = dark
            ? NSColor(srgbRed: 0.32, green: 0.35, blue: 0.40, alpha: high ? 0.78 : 0.62)
            : NSColor(srgbRed: 0.38, green: 0.41, blue: 0.45, alpha: high ? 0.70 : 0.52)
        layer?.backgroundColor = base.cgColor
        layer?.borderColor = rim.cgColor
        layer?.borderWidth = high ? 1 : 0.8
        layer?.shadowColor = NSColor.black.withAlphaComponent(dark ? 0.72 : 0.38).cgColor
        layer?.shadowOpacity = high ? 0.42 : 0.30
        layer?.shadowRadius = 8
        layer?.shadowOffset = CGSize(width: 0, height: -3)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }
}
