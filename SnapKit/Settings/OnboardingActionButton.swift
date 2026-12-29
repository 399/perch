import AppKit

@MainActor
final class OnboardingActionButton: NSButton {
    enum Role { case primary, secondary }

    private let role: Role
    private var hovering = false
    private var tracking: NSTrackingArea?

    init(title: String, role: Role) {
        self.role = role
        super.init(frame: .zero)
        self.title = title
        font = .systemFont(ofSize: 13, weight: .medium)
        alignment = .center
        isBordered = false
        setButtonType(.momentaryPushIn)
        wantsLayer = true
        layer?.cornerRadius = 9
        translatesAutoresizingMaskIntoConstraints = false
        heightAnchor.constraint(equalToConstant: 34).isActive = true
        contentTintColor = role == .primary ? .white : .labelColor
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override var title: String {
        didSet { invalidateIntrinsicContentSize() }
    }

    override var intrinsicContentSize: NSSize {
        NSSize(width: max(role == .primary ? 112 : 88, super.intrinsicContentSize.width + 32), height: 34)
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let tracking { removeTrackingArea(tracking) }
        let area = NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self)
        addTrackingArea(area)
        tracking = area
    }

    override func mouseEntered(with event: NSEvent) { hovering = true; needsDisplay = true }
    override func mouseExited(with event: NSEvent) { hovering = false; needsDisplay = true }
    override var wantsUpdateLayer: Bool { true }

    override func updateLayer() {
        super.updateLayer()
        let pressed = isHighlighted
        let disabled = !isEnabled
        let color: NSColor
        switch role {
        case .primary:
            color = disabled ? NSColor.systemGray.withAlphaComponent(0.30) :
                pressed ? NSColor.systemBlue.withAlphaComponent(0.72) :
                hovering ? NSColor.systemBlue.withAlphaComponent(0.88) : NSColor.systemBlue
        case .secondary:
            color = disabled ? NSColor.systemGray.withAlphaComponent(0.12) :
                pressed ? NSColor.labelColor.withAlphaComponent(0.16) :
                hovering ? NSColor.labelColor.withAlphaComponent(0.08) : NSColor.labelColor.withAlphaComponent(0.05)
        }
        layer?.backgroundColor = color.cgColor
        layer?.borderWidth = role == .secondary ? 1 : 0
        layer?.borderColor = NSColor.labelColor.withAlphaComponent(disabled ? 0.08 : 0.14).cgColor
        layer?.transform = pressed ? CATransform3DMakeScale(0.98, 0.98, 1) : CATransform3DIdentity
        contentTintColor = role == .primary ? (disabled ? NSColor.white.withAlphaComponent(0.65) : .white) : .labelColor
    }
}
