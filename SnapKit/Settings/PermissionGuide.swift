import AppKit

/// 只读窗口几何信息，不需要辅助功能权限，也不读取其他应用的窗口标题。
@MainActor
final class PermissionGuide {
    enum Kind { case screen, input }
    private static var active: PermissionGuide?

    static func present(_ kind: Kind) {
        dismiss()
        let granted: Bool
        switch kind {
        case .screen:
            granted = ScreenPermission.isGranted
            ScreenPermission.openSystemSettings()
        case .input:
            granted = InputPermission.isGranted
            InputPermission.openSystemSettings()
        }
        guard !granted else { return }
        let guide = PermissionGuide()
        active = guide
        guide.open(kind)
    }

    static func dismiss() {
        active?.timer?.invalidate()
        active?.panel.orderOut(nil)
        active = nil
    }

    private let panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 304, height: 198),
                                styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
    private var timer: Timer?
    private var targetID: CGWindowID?
    private var dragging = false

    private func open(_ kind: Kind) {
        panel.isReleasedWhenClosed = false
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.level = .floating
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        panel.hasShadow = true
        let view = NSVisualEffectView()
        view.material = .popover
        view.state = .active
        view.wantsLayer = true
        view.layer?.cornerRadius = 16
        view.layer?.masksToBounds = true
        panel.contentView = view

        let title = NSTextField(labelWithString: kind == .screen ? L("guide.screen") : L("guide.input"))
        title.font = .systemFont(ofSize: 15, weight: .semibold)
        let instructions = NSTextField(wrappingLabelWithString: L("guide.instructions"))
        instructions.font = .systemFont(ofSize: 13)
        instructions.textColor = .secondaryLabelColor
        instructions.preferredMaxLayoutWidth = 268
        let drag = AppDragArea(frame: .zero)
        drag.onDrag = { [weak self] active in self?.dragging = active }
        for child in [title, instructions, drag] {
            child.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview(child)
            child.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 18).isActive = true
            child.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -18).isActive = true
        }
        NSLayoutConstraint.activate([
            title.topAnchor.constraint(equalTo: view.topAnchor, constant: 17),
            instructions.topAnchor.constraint(equalTo: title.bottomAnchor, constant: 8),
            drag.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: -16),
            drag.heightAnchor.constraint(equalToConstant: 64)
        ])
        let timer = Timer(timeInterval: 0.08, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.follow() }
        }
        self.timer = timer
        RunLoop.main.add(timer, forMode: .common)
        follow()
    }

    private func follow() {
        guard !dragging else { return }
        if targetID != nil && NSApp.isActive {
            Self.dismiss()
            return
        }
        guard let app = NSWorkspace.shared.frontmostApplication,
              app.bundleIdentifier == "com.apple.systempreferences",
              let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]],
              let primary = NSScreen.screens.first else {
            if panel.isVisible { panel.orderOut(nil) }
            return
        }
        let candidates = windows.compactMap { info -> (CGWindowID, CGRect)? in
            guard info[kCGWindowOwnerPID as String] as? pid_t == app.processIdentifier,
                  info[kCGWindowLayer as String] as? Int == 0,
                  let id = info[kCGWindowNumber as String] as? CGWindowID,
                  let bounds = info[kCGWindowBounds as String] as? [String: Any],
                  var rect = CGRect(dictionaryRepresentation: bounds as CFDictionary),
                  rect.width > 400, rect.height > 300 else { return nil }
            rect.origin.y = primary.frame.maxY - rect.maxY
            return (id, rect)
        }
        guard let (id, frame) = candidates.first(where: { $0.0 == targetID }) ?? candidates.first else {
            targetID = nil
            if panel.isVisible { panel.orderOut(nil) }
            return
        }
        targetID = id
        func area(_ screen: NSScreen) -> CGFloat {
            let rect = screen.frame.intersection(frame)
            return rect.width * rect.height
        }
        let screen = NSScreen.screens.max { area($0) < area($1) } ?? primary
        let origin = Self.placement(beside: frame, within: screen.visibleFrame.insetBy(dx: 8, dy: 8), size: panel.frame.size)
        if panel.frame.origin != origin { panel.setFrameOrigin(origin) }
        if !panel.isVisible { panel.orderFrontRegardless() }
    }

    static func placement(beside frame: CGRect, within visible: CGRect, size: CGSize) -> CGPoint {
        let right = frame.maxX + 12
        let left = frame.minX - size.width - 12
        var x = right
        var y = frame.maxY - size.height - 52
        if right + size.width > visible.maxX {
            x = left
            if left < visible.minX {
                // 窄屏优先放在上下空位，否则只遮住左下角边栏，保留右侧的授权开关。
                x = visible.minX
                if frame.minY - size.height - 12 >= visible.minY { y = frame.minY - size.height - 12 }
                else if frame.maxY + size.height + 12 <= visible.maxY { y = frame.maxY + 12 }
                else { y = visible.minY }
            }
        }
        return CGPoint(x: min(max(x, visible.minX), visible.maxX - size.width),
                       y: min(max(y, visible.minY), visible.maxY - size.height))
    }
}

private final class AppDragArea: NSView, NSDraggingSource {
    var onDrag: ((Bool) -> Void)?
    private var start = NSPoint.zero

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.cornerRadius = 11
        layer?.borderWidth = 1
        let icon = NSImageView(image: NSApp.applicationIconImage)
        icon.imageScaling = .scaleProportionallyUpOrDown
        let title = NSTextField(labelWithString: Product.name)
        title.font = .systemFont(ofSize: 14, weight: .semibold)
        let hint = NSTextField(labelWithString: L("guide.drag"))
        hint.font = .systemFont(ofSize: 12)
        hint.textColor = .secondaryLabelColor
        let row = NSStackView(views: [icon, title, NSView(), hint])
        row.alignment = .centerY
        row.translatesAutoresizingMaskIntoConstraints = false
        addSubview(row)
        NSLayoutConstraint.activate([
            icon.widthAnchor.constraint(equalToConstant: 44), icon.heightAnchor.constraint(equalToConstant: 44),
            row.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 10),
            row.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -14),
            row.centerYAnchor.constraint(equalTo: centerYAnchor)
        ])
        setAccessibilityLabel(L("guide.drag"))
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        layer?.backgroundColor = NSColor.labelColor.withAlphaComponent(0.05).cgColor
        layer?.borderColor = NSColor.labelColor.withAlphaComponent(0.14).cgColor
    }

    override func hitTest(_ point: NSPoint) -> NSView? { super.hitTest(point) == nil ? nil : self }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func resetCursorRects() { addCursorRect(bounds, cursor: .openHand) }
    override func mouseDown(with event: NSEvent) { start = convert(event.locationInWindow, from: nil) }

    override func mouseDragged(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        guard hypot(point.x - start.x, point.y - start.y) > 3 else { return }
        let item = NSDraggingItem(pasteboardWriter: Bundle.main.bundleURL as NSURL)
        item.setDraggingFrame(NSRect(x: point.x - 22, y: point.y - 22, width: 44, height: 44), contents: NSApp.applicationIconImage)
        onDrag?(true)
        beginDraggingSession(with: [item], event: event, source: self)
    }

    func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation { .copy }
    func draggingSession(_ session: NSDraggingSession, endedAt screenPoint: NSPoint, operation: NSDragOperation) { onDrag?(false) }
}
