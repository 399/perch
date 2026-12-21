import AppKit

@MainActor
final class OnboardingIconButton: NSButton {
    private var hovering = false
    private var tracking: NSTrackingArea?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        isBordered = false
        setButtonType(.momentaryPushIn)
        wantsLayer = true
        layer?.cornerRadius = 8
        layer?.backgroundColor = NSColor.clear.cgColor
    }

    convenience init(image: NSImage, target: AnyObject?, action: Selector?) {
        self.init(frame: .zero)
        self.image = image
        self.target = target
        self.action = action
        imageScaling = .scaleProportionallyUpOrDown
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let tracking { removeTrackingArea(tracking) }
        let area = NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeAlways], owner: self)
        addTrackingArea(area)
        tracking = area
    }

    override func mouseEntered(with event: NSEvent) {
        hovering = true
        needsDisplay = true
    }

    override func mouseExited(with event: NSEvent) {
        hovering = false
        needsDisplay = true
    }

    override var wantsUpdateLayer: Bool { true }

    override func updateLayer() {
        super.updateLayer()
        let pressed = isHighlighted
        let color: NSColor = pressed
            ? NSColor.labelColor.withAlphaComponent(0.18)
            : hovering ? NSColor.labelColor.withAlphaComponent(0.09) : .clear
        layer?.backgroundColor = color.cgColor
        layer?.borderWidth = hovering || pressed ? 1 : 0
        layer?.borderColor = NSColor.labelColor.withAlphaComponent(pressed ? 0.24 : 0.12).cgColor
        layer?.transform = pressed ? CATransform3DMakeScale(0.92, 0.92, 1) : CATransform3DIdentity
    }
}
