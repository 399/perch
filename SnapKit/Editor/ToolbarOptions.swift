import AppKit

/// 参数组共用一层轻底，保留系统控件的键盘和辅助功能行为。
final class ToolbarOptionGroup: NSStackView {
    override var wantsUpdateLayer: Bool { true }
    override func updateLayer() {
        super.updateLayer()
        let dark = effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
        layer?.backgroundColor = NSColor.white.withAlphaComponent(dark ? 0.08 : 0.46).cgColor
        layer?.borderColor = NSColor.labelColor.withAlphaComponent(0.09).cgColor
        layer?.borderWidth = 0.5
        layer?.cornerRadius = 15
    }
    override func viewDidChangeEffectiveAppearance() { super.viewDidChangeEffectiveAppearance(); needsDisplay = true }
}

final class ToolbarSliderCell: NSSliderCell {
    // AppKit 的轨道与滑块绘制区域中心不同，统一按控件中线绘制。
    private func centerY(_ rect: NSRect) -> CGFloat { controlView?.bounds.midY ?? rect.midY }

    override func drawBar(inside rect: NSRect, flipped: Bool) {
        let track = CGRect(x: rect.minX, y: centerY(rect) - 2.5, width: rect.width, height: 5)
        NSColor.labelColor.withAlphaComponent(0.12).setFill()
        NSBezierPath(roundedRect: track, xRadius: 2.5, yRadius: 2.5).fill()
        var fill = track
        fill.size.width = max(0, min(track.width, knobRect(flipped: flipped).midX - track.minX))
        NSColor.systemBlue.setFill()
        NSBezierPath(roundedRect: fill, xRadius: 2.5, yRadius: 2.5).fill()
    }
    override func drawKnob(_ knobRect: NSRect) {
        let size: CGFloat = isHighlighted ? 19 : 17
        let rect = CGRect(x: knobRect.midX - size / 2, y: centerY(knobRect) - size / 2, width: size, height: size)
        let path = NSBezierPath(ovalIn: rect)
        NSGraphicsContext.saveGraphicsState()
        let shadow = NSShadow()
        shadow.shadowOffset = NSSize(width: 0, height: -1)
        shadow.shadowBlurRadius = 2
        shadow.shadowColor = NSColor.black.withAlphaComponent(0.20)
        shadow.set()
        NSColor.white.setFill()
        path.fill()
        NSGraphicsContext.restoreGraphicsState()
        NSColor.black.withAlphaComponent(0.10).setStroke()
        path.lineWidth = 0.5
        path.stroke()
        NSColor.systemBlue.setFill()
        NSBezierPath(ovalIn: rect.insetBy(dx: (size - 7) / 2, dy: (size - 7) / 2)).fill()
    }
}

final class ToolbarSwatch: NSButton {
    var color: NSColor = .clear { didSet { needsDisplay = true } }
    var chosen = false { didSet { needsDisplay = true; setAccessibilitySelected(chosen) } }
    private var over = false { didSet { needsDisplay = true } }
    override init(frame: NSRect) {
        super.init(frame: frame)
        title = ""
        isBordered = false
        translatesAutoresizingMaskIntoConstraints = false
        widthAnchor.constraint(equalToConstant: 26).isActive = true
        heightAnchor.constraint(equalToConstant: 26).isActive = true
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.activeAlways, .inVisibleRect, .mouseEnteredAndExited], owner: self))
    }
    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }
    override func mouseEntered(with event: NSEvent) { over = true }
    override func mouseExited(with event: NSEvent) { over = false }
    override func viewDidHide() { super.viewDidHide(); over = false }
    override var wantsUpdateLayer: Bool { false }
    override func draw(_ dirtyRect: NSRect) {
        let pad: CGFloat = isHighlighted ? 5 : (over && !chosen ? 2 : 3.5)
        let disk = NSBezierPath(ovalIn: bounds.insetBy(dx: pad, dy: pad))
        color.setFill()
        disk.fill()
        NSColor.black.withAlphaComponent(0.16).setStroke()
        disk.lineWidth = 0.75
        disk.stroke()
        if chosen {
            let ring = NSBezierPath(ovalIn: bounds.insetBy(dx: 1, dy: 1))
            NSColor.labelColor.withAlphaComponent(0.8).setStroke()
            ring.lineWidth = 1.5
            ring.stroke()
        }
    }
}
