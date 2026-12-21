import AppKit

/// 临时调试入口。强度是系统模糊材质的混合比例，不是高斯半径。
@MainActor
final class ToolbarTuning: NSObject, NSWindowDelegate {
    static let shared = ToolbarTuning()
    static let changed = Notification.Name("SnapKit.toolbarTuning")
    enum Control: Int, CaseIterable {
        case transparency, blur, gap, padding, height, thickness
        var spec: (name: String, unit: String, initial: Double, range: ClosedRange<Double>, step: Double) {
            switch self {
            case .transparency: return ("底板透明度", "%", 83, 0...100, 1)
            case .blur: return ("磨砂层混合比例", "%", 98, 0...100, 0.1)
            case .gap: return ("工具间距", " pt", 6, 0...12, 1)
            case .padding: return ("分隔线每侧留白", " pt", 9, 2...20, 1)
            case .height: return ("分隔线高度", " pt", 16, 8...32, 1)
            case .thickness: return ("分隔线宽度", " pt", 1, 0.5...3, 0.5)
            }
        }
    }
    // 调试暂停。重新开启时恢复 AppDelegate 里的面板入口和下方调试代码。
    var material: NSVisualEffectView.Material { .popover }
    var active: Bool { false }
    subscript(_ control: Control) -> CGFloat { CGFloat(control.spec.initial) }

    /*
    private let materials: [(String, NSVisualEffectView.Material)] = [
        ("浮层 · Popover", .popover), ("菜单 · Menu", .menu),
        ("侧栏 · Sidebar", .sidebar), ("悬浮窗 · HUD", .hudWindow)
    ]
    private let materialKey = "debug.toolbar.material"
    private var materialIndex = 0
    var material: NSVisualEffectView.Material { materials[materialIndex].1 }
    private let picker = NSPopUpButton()
    private let fine = NSButton(checkboxWithTitle: "精调 95–100%", target: nil, action: nil)
    private let key = "debug.toolbar.values"
    private var values: [Double]
    private var sliders: [NSSlider] = []
    private var readouts: [NSTextField] = []
    private var panel: NSPanel?
    private(set) var active = false
    private override init() {
        let saved = UserDefaults.standard.array(forKey: "debug.toolbar.values") as? [Double]
        values = Control.allCases.map { c in
            let spec = c.spec
            guard let saved, saved.indices.contains(c.rawValue), spec.range.contains(saved[c.rawValue]) else { return spec.initial }
            return saved[c.rawValue]
        }
        super.init()
        let index = UserDefaults.standard.integer(forKey: materialKey)
        if materials.indices.contains(index) { materialIndex = index }
    }
    subscript(_ control: Control) -> CGFloat { CGFloat(values[control.rawValue]) }
    private func formatted(_ c: Control) -> String { String(format: "%g", values[c.rawValue]) + c.spec.unit }
    private func notify() { NotificationCenter.default.post(name: Self.changed, object: self) }
    func show() {
        if panel == nil { build() }
        active = true
        panel?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        notify()
    }
    func windowWillClose(_ notification: Notification) { active = false; notify() }
    private func build() {
        let window = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 398, height: 410), styleMask: [.titled, .closable], backing: .buffered, defer: false)
        window.title = "工具条调试"
        window.level = NSWindow.Level(rawValue: NSWindow.Level.screenSaver.rawValue + 1)
        window.hidesOnDeactivate = false
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        if let frame = NSScreen.main?.visibleFrame {
            window.setFrameTopLeftPoint(NSPoint(x: frame.maxX - window.frame.width - 20, y: frame.maxY - 20))
        }
        window.setFrameAutosaveName("SnapKitToolbarTuning")
        let root = NSStackView()
        root.orientation = .vertical
        root.spacing = 12
        root.alignment = .leading
        root.translatesAutoresizingMaskIntoConstraints = false
        let content = window.contentView!
        content.addSubview(root)
        root.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 20).isActive = true
        root.topAnchor.constraint(equalTo: content.topAnchor, constant: 18).isActive = true
        let hint = NSTextField(labelWithString: "调试时贴图工具条常显。关闭面板后恢复自动隐藏。")
        hint.font = .systemFont(ofSize: 12)
        hint.textColor = .secondaryLabelColor
        root.addArrangedSubview(hint)
        picker.addItems(withTitles: materials.map { $0.0 })
        picker.selectItem(at: materialIndex)
        picker.target = self
        picker.action = #selector(selectMaterial)
        picker.widthAnchor.constraint(equalToConstant: 193).isActive = true
        picker.setAccessibilityLabel("系统磨砂材质")
        fine.target = self
        fine.action = #selector(changeRange)
        fine.state = self[.blur] >= 95 ? .on : .off
        root.addArrangedSubview(NSStackView(views: [picker, fine]))
        for c in Control.allCases {
            let spec = c.spec
            let label = NSTextField(labelWithString: spec.name)
            let value = NSTextField(labelWithString: formatted(c))
            value.alignment = .right
            value.font = .monospacedDigitSystemFont(ofSize: 12, weight: .medium)
            let slider = NSSlider(value: values[c.rawValue], minValue: spec.range.lowerBound, maxValue: spec.range.upperBound, target: self, action: #selector(change(_:)))
            slider.setAccessibilityLabel(spec.name)
            slider.isContinuous = true
            slider.tag = c.rawValue
            sliders.append(slider)
            readouts.append(value)
            let row = NSStackView(views: [label, slider, value])
            row.spacing = 8
            row.alignment = .centerY
            label.widthAnchor.constraint(equalToConstant: 116).isActive = true
            slider.widthAnchor.constraint(equalToConstant: 170).isActive = true
            value.widthAnchor.constraint(equalToConstant: 56).isActive = true
            row.heightAnchor.constraint(equalToConstant: 24).isActive = true
            root.addArrangedSubview(row)
            if c == .blur { root.setCustomSpacing(22, after: row) }
        }
        changeRange()
        let note = NSTextField(labelWithString: NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency
            ? "系统已开启「降低透明度」，当前显示不透明底板。"
            : "混合比例影响背景透出程度，不是模糊半径。")
        note.font = .systemFont(ofSize: 12)
        note.textColor = .secondaryLabelColor
        root.addArrangedSubview(note)
        let copy = NSButton(title: "复制参数", target: self, action: #selector(copyValues(_:)))
        let reset = NSButton(title: "恢复默认", target: self, action: #selector(resetValues))
        root.addArrangedSubview(NSStackView(views: [copy, reset]))
        panel = window
    }
    @objc private func selectMaterial() {
        materialIndex = picker.indexOfSelectedItem
        UserDefaults.standard.set(materialIndex, forKey: materialKey)
        notify()
    }
    @objc private func changeRange() {
        let slider = sliders[Control.blur.rawValue]
        let current = values[Control.blur.rawValue]
        slider.minValue = fine.state == .on ? 95 : 0
        slider.doubleValue = max(slider.minValue, current)
        change(slider)
    }
    @objc private func change(_ slider: NSSlider) {
        let c = Control.allCases[slider.tag]
        let step = c.spec.step
        let value = (slider.doubleValue / step).rounded() * step
        guard value != values[slider.tag] else { return }
        values[slider.tag] = value
        readouts[slider.tag].stringValue = formatted(c)
        UserDefaults.standard.set(values, forKey: key)
        notify()
    }
    @objc private func resetValues() {
        for c in Control.allCases {
            values[c.rawValue] = c.spec.initial
            sliders[c.rawValue].doubleValue = c.spec.initial
            readouts[c.rawValue].stringValue = formatted(c)
        }
        materialIndex = 0
        picker.selectItem(at: 0)
        fine.state = .on
        changeRange()
        UserDefaults.standard.removeObject(forKey: materialKey)
        UserDefaults.standard.removeObject(forKey: key)
        notify()
    }
    @objc private func copyValues(_ sender: NSButton) {
        let text = "系统材质：" + materials[materialIndex].0 + "\n" + Control.allCases.map { $0.spec.name + "：" + formatted($0) }.joined(separator: "\n")
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        sender.title = "已复制"
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { sender.title = "复制参数" }
    }
    */
}
