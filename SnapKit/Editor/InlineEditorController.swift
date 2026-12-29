import AppKit
import UniformTypeIdentifiers

/// 截图后的原位编辑：截图留在桌面原位并带阴影，可拖动/滚轮缩放，保存/复制时才合成标注。
@MainActor
final class InlineEditorController: NSWindowController, NSWindowDelegate, NSTextFieldDelegate {
    var onClose: (() -> Void)?

    private let image: CGImage
    private let capturePointSize: CGSize
    private let canvas: InlineCanvasView
    private let toolDiameter: CGFloat = 34
    private let toolbar = GlassToolbar(frame: .zero)
    private let stack = NSStackView()
    private let toolbarStack = NSStackView()
    private let optionsSlot = NSView()
    private let optionsRow = NSStackView()
    private let widthGroup = ToolbarOptionGroup()
    private let colorGroup = ToolbarOptionGroup()
    private let fontGroup = ToolbarOptionGroup()
    private let mosaicGroup = ToolbarOptionGroup()

    private let toolOrder: [AnnotationTool] = [
        .select, .rectangle, .ellipse, .line, .arrow, .pen, .highlighter, .text, .mosaic
    ]
    private var toolButtons: [GlassToolButton] = []

    private let palette: [NSColor] = [
        .systemRed, .systemOrange, .systemYellow, .systemGreen, .systemBlue, .white, .black
    ]
    private var colorButtons: [ToolbarSwatch] = []
    private let customSwatch = ToolbarSwatch(frame: .zero)
    private let densityValue = NSTextField(labelWithString: "")
    private static var sampler: NSColorSampler?
    private var sampling = false

    private var languageUpdates: [() -> Void] = []
    private let textStyleValues: [(outline: CGFloat, background: Bool)] = [
        (0, false), (0.05, false), (0, true)
    ]
    private var textStylePopup: NSPopUpButton?
    private var fontSizeField: NSTextField?

    private var annotations: [Annotation] = [] {
        didSet { clearButton?.isEnabled = !annotations.isEmpty }
    }
    private var clearButton: NSButton?
    private var annotationClipboard: Annotation?
    private var undoStack: [[Annotation]] = []
    private var redoStack: [[Annotation]] = []

    private var undoButton: NSButton?
    private var redoButton: NSButton?
    private var widthSlider: NSSlider?
    private var mosaicModeControl: NSSegmentedControl?
    private var mosaicDensitySlider: NSSlider?
    private var ocrButton: NSButton?
    private var confirmButton: NSButton?
    private var keyMonitor: Any?
    private(set) var isEditingPin = false
    private let editPinButton = PinCornerButton(icon: .pen, label: L("edit"))
    private let closePinButton = PinCornerButton(icon: .close, label: L("pin.close"))
    private var editingItem: NSMenuItem?
    private var passthroughTimer: Timer?
    private var isRecognizing = false
    private var statusToken = UUID()

    private var textField: NSTextField?
    private var textFieldPoint: CGPoint?
    private var editingTextIndex: Int?
    private var isCommittingText = false
    private var isApplyingFontSize = false

    init(image: CGImage, screen: NSScreen, captureRect: CGRect) {
        self.image = image
        self.capturePointSize = captureRect.size

        let screenFrame = screen.frame
        let screenBounds = CGRect(origin: .zero, size: screenFrame.size)
        let local = CGRect(
            x: captureRect.minX - screenFrame.minX,
            y: captureRect.minY - screenFrame.minY,
            width: captureRect.width,
            height: captureRect.height
        )
        let clipped = local.intersection(screenBounds)
        let imageRect: CGRect
        if clipped.width >= 2, clipped.height >= 2 {
            imageRect = clipped
        } else {
            let scale = min(screenBounds.width / CGFloat(image.width), screenBounds.height / CGFloat(image.height))
            let size = CGSize(width: CGFloat(image.width) * scale, height: CGFloat(image.height) * scale)
            imageRect = CGRect(
                x: screenBounds.midX - size.width / 2,
                y: screenBounds.midY - size.height / 2,
                width: size.width,
                height: size.height
            )
        }

        self.canvas = InlineCanvasView(image: image, imageRect: imageRect)
        self.canvas.textFontSize = max(20, (CGFloat(image.height) * 0.024).rounded())

        let window = InlineEditorWindow(
            contentRect: screenFrame,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        super.init(window: window)

        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.sharingType = .readOnly
        window.level = .floating
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .managed, .ignoresCycle]
        window.isReleasedWhenClosed = false
        window.hidesOnDeactivate = false
        window.acceptsMouseMovedEvents = true
        window.delegate = self
        window.keyHandler = { [weak self] event in
            self?.handleKey(event) ?? false
        }

        canvas.frame = CGRect(origin: .zero, size: screenFrame.size)
        canvas.autoresizingMask = [.width, .height]
        window.contentView = canvas

        canvas.onAdd = { [weak self] annotation in self?.add(annotation) }
        canvas.onTextRequest = { [weak self] point in self?.beginText(at: point) }
        canvas.onTextEditRequest = { [weak self] index in self?.beginTextEditing(index: index) }
        canvas.onCancel = { [weak self] in self?.handleEscape() }
        canvas.onTab = { [weak self] in self?.toggleLineArrow() }
        canvas.onLineWidthChange = { [weak self] width in
            self?.widthSlider?.doubleValue = Double(width)
        }
        canvas.onTextSizeChange = { [weak self] size in
            guard let self, self.fontSizeField?.currentEditor() == nil else { return }
            self.fontSizeField?.stringValue = String(Int(size.rounded()))
        }
        canvas.onMosaicSettingsChange = { [weak self] style, density in
            self?.syncMosaicControls(style: style, density: density)
        }
        canvas.onSelectionChange = { [weak self] _ in
            self?.updateToolOptions()
        }
        canvas.onEditBegin = { [weak self] in self?.pushUndoSnapshot() }
        canvas.onAnnotationsChanged = { [weak self] updated in
            guard let self else { return }
            self.annotations = updated
            self.updateHistoryButtons()
            self.updateToolOptions()
        }
        canvas.onImageRectChange = { [weak self] in
            guard let self else { return }
            self.layoutToolbar()
            self.updateTextFieldPosition()
            self.updateToolbarVisibilityAtCurrentMouse()
        }

        NotificationCenter.default.addObserver(self, selector: #selector(languageChanged), name: Localization.didChange, object: nil)
        buildToolbar()
        buildPinControls()
        for name in [NSApplication.didBecomeActiveNotification, NSApplication.didResignActiveNotification] {
            NotificationCenter.default.addObserver(self, selector: #selector(refreshFocus), name: name, object: nil)
        }
        // NotificationCenter.default.addObserver(self, selector: #selector(applyTuning), name: ToolbarTuning.changed, object: nil)
        applyTuning()
        toolbar.isHidden = true
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown]) { [weak self] event in
            guard let self,
                  self.window?.isVisible == true,
                  event.window === self.window, self.window?.isKeyWindow == true,
                  Self.sampler == nil,
                  event.keyCode == 53,
                  // !(ToolbarTuning.shared.active && event.window is NSPanel),
                  NSApp.modalWindow == nil else { return event }
            self.handleEscape()
            return nil
        }
        updateToolButtons()
        updateColorButtons()
        updateHistoryButtons()
        updateToolOptions()
        window.makeFirstResponder(canvas)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func showWindow(_ sender: Any?) {
        super.showWindow(sender)
        layoutToolbar()
        updateToolbarVisibilityAtCurrentMouse()
        window?.makeKeyAndOrderFront(nil)
        window?.sharingType = .readOnly
        NSApp.activate(ignoringOtherApps: true)
        window?.orderFrontRegardless()
        window?.makeKeyAndOrderFront(nil)
        window?.makeFirstResponder(canvas)
        canvas.needsDisplay = true
        // 窗口上屏后按指针位置刷新角标。
        updateToolbarVisibilityAtCurrentMouse()
        startPassthroughTimer()
        canvas.enableLiveText()
    }

    // MARK: - 鼠标穿透

    /// 全屏透明浮层只在截图和工具条热区内接收鼠标，其他区域直接穿透给其它应用。
    /// 这样浮层可以一直 pin 在桌面上，既能继续拖动/编辑，也不会挡住后面的窗口。
    private func startPassthroughTimer() {
        guard passthroughTimer == nil else { return }
        let timer = Timer(timeInterval: 0.03, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.updateMousePassthrough()
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        passthroughTimer = timer
        updateMousePassthrough()
    }

    private func stopPassthroughTimer() {
        passthroughTimer?.invalidate()
        passthroughTimer = nil
    }

    private func updateMousePassthrough() {
        guard let window, window.isVisible else { return }
        let point = canvas.convert(window.convertPoint(fromScreen: NSEvent.mouseLocation), from: nil)
        updateMousePassthrough(at: point)
    }

    func updateMousePassthrough(at point: CGPoint) {
        guard let window else { return }
        updateToolbarVisibility(at: point)
        let textFieldZone = textField?.frame.insetBy(dx: -4, dy: -4)
        let interactive = canvas.isMouseDown
            || (NSEvent.pressedMouseButtons & 1 != 0 && canvas.liveText?.overlay.hasActiveTextSelection == true && window.isKeyWindow)
            || overPinButton(point)
            || canvas.imageRect.contains(point)
            || (!toolbar.isHidden && toolbar.frame.contains(point))
            || (textFieldZone?.contains(point) ?? false)
        let shouldIgnore = Self.sampler != nil || !interactive
        if window.ignoresMouseEvents != shouldIgnore {
            window.ignoresMouseEvents = shouldIgnore
            if shouldIgnore {
                canvas.clearHover()
            }
        }
    }

    // MARK: - 工具条

    // 只重设控件文案，保留画布、选区、撤销历史以及正在编辑的文字。
    private func localized(_ update: @escaping () -> Void) {
        update()
        languageUpdates.append(update)
    }

    @objc private func languageChanged() {
        languageUpdates.forEach { $0() }
        textField?.placeholderString = L("text.placeholder")
        updateColorButtons()
        resizeToolbar()
    }

    private func buildToolbar() {
        func smallLabel(_ text: @autoclosure @escaping () -> String) -> NSTextField {
            let label = NSTextField(labelWithString: "")
            localized { label.stringValue = text() }
            label.font = .systemFont(ofSize: 12, weight: .medium)
            label.textColor = .labelColor
            label.translatesAutoresizingMaskIntoConstraints = false
            return label
        }

        // 第一行：只放工具与全局动作。
        stack.orientation = .horizontal
        stack.alignment = .centerY
        stack.spacing = ToolbarTuning.shared[.gap]
        stack.edgeInsets = NSEdgeInsets(top: 0, left: 10, bottom: 0, right: 10)
        stack.heightAnchor.constraint(equalToConstant: 52).isActive = true

        for (index, tool) in toolOrder.enumerated() {
            let button = iconButton(
                icon: tool.tablerIcon,
                tooltip: tool.title,
                tag: index,
                action: #selector(selectTool(_:))
            )
            toolButtons.append(button)
            stack.addArrangedSubview(button)
        }

        let ocr = iconButton(
            icon: .ocr,
            tooltip: L("tool.ocr"),
            action: #selector(recognizeText)
        )
        ocrButton = ocr
        stack.addArrangedSubview(ocr)

        addSeparator()

        let undo = iconButton(icon: .undo, tooltip: L("undo"), action: #selector(undoAction))
        let redo = iconButton(icon: .redo, tooltip: L("redo"), action: #selector(redoAction))
        // 禁用色已由 updateHistoryButtons 指定，避免 AppKit 再次淡化模板图。
        for button in [undo, redo] {
            (button.cell as? NSButtonCell)?.imageDimsWhenDisabled = false
        }
        undoButton = undo
        redoButton = redo
        stack.addArrangedSubview(undo)
        stack.addArrangedSubview(redo)
        let clear = iconButton(icon: .clear, tooltip: L("editor.clear"), action: #selector(clearAnnotations))
        clear.isEnabled = false
        clearButton = clear
        stack.addArrangedSubview(clear)

        addSeparator()

        stack.addArrangedSubview(iconButton(
            icon: .save,
            tooltip: L("editor.save"),
            action: #selector(saveAction)
        ))
        stack.addArrangedSubview(iconButton(
            icon: .copy,
            tooltip: L("editor.copy"),
            action: #selector(copyPin)
        ))
        let confirm = iconButton(icon: .confirm, tooltip: L("editor.confirm"), action: #selector(finishPinEditing))
        confirmButton = confirm
        stack.addArrangedSubview(confirm)

        // 第二行：当前工具/选中标注对应的参数，没用到时整行收起。
        optionsRow.orientation = .horizontal
        optionsRow.alignment = .centerY
        optionsRow.spacing = 10
        optionsRow.edgeInsets = NSEdgeInsets(top: 1, left: 10, bottom: 11, right: 10)
        optionsSlot.isHidden = true
        optionsRow.heightAnchor.constraint(equalToConstant: 46).isActive = true
        for group in [widthGroup, colorGroup, fontGroup, mosaicGroup] {
            group.wantsLayer = true
            group.edgeInsets = NSEdgeInsets(top: 0, left: 12, bottom: 0, right: 12)
            group.heightAnchor.constraint(equalToConstant: 34).isActive = true
        }
        densityValue.font = .monospacedDigitSystemFont(ofSize: 12, weight: .medium)
        densityValue.alignment = .right
        densityValue.widthAnchor.constraint(equalToConstant: 44).isActive = true
        densityValue.setContentCompressionResistancePriority(.required, for: .horizontal)
        func makeSlider(_ value: Double, _ min: Double, _ max: Double, _ action: Selector) -> NSSlider {
            let slider = NSSlider()
            slider.cell = ToolbarSliderCell()
            slider.minValue = min
            slider.maxValue = max
            slider.doubleValue = value
            slider.target = self
            slider.action = action
            slider.isContinuous = true
            slider.heightAnchor.constraint(equalToConstant: 24).isActive = true
            slider.widthAnchor.constraint(equalToConstant: 138).isActive = true
            return slider
        }

        widthGroup.orientation = .horizontal
        widthGroup.alignment = .centerY
        widthGroup.spacing = 9
        widthGroup.addArrangedSubview(smallLabel(L("width")))
        let slider = makeSlider(4, 1, 16, #selector(changeWidth(_:)))
        localized {
            slider.toolTip = L("width.tip")
            slider.setAccessibilityLabel(L("width.label"))
        }
        widthSlider = slider
        widthGroup.addArrangedSubview(slider)
        optionsRow.addArrangedSubview(widthGroup)

        colorGroup.orientation = .horizontal
        colorGroup.alignment = .centerY
        colorGroup.spacing = 4
        colorGroup.edgeInsets = NSEdgeInsets(top: 0, left: 8, bottom: 0, right: 5)
        let names = ["red", "orange", "yellow", "green", "blue", "white", "black"]
        for (index, color) in palette.enumerated() {
            let button = ToolbarSwatch(frame: .zero)
            button.color = color
            localized {
                button.toolTip = L(names[index])
                button.setAccessibilityLabel(L(names[index]))
            }
            colorButtons.append(button)
        }
        customSwatch.isHidden = true
        localized { [customSwatch] in customSwatch.setAccessibilityLabel(L("color.last")) }
        colorButtons.append(customSwatch)
        for button in colorButtons {
            button.target = self
            button.action = #selector(selectColor(_:))
            colorGroup.addArrangedSubview(button)
        }
        let divider = NSBox()
        divider.boxType = .separator
        divider.heightAnchor.constraint(equalToConstant: 16).isActive = true
        divider.widthAnchor.constraint(equalToConstant: 1).isActive = true
        colorGroup.addArrangedSubview(divider)
        let picker = GlassToolButton()
        picker.image = TablerIcon.colorPicker.image(pointSize: 18)
        picker.imagePosition = .imageOnly
        picker.contentTintColor = .labelColor
        picker.isBordered = false
        picker.wantsLayer = true
        picker.layer?.cornerRadius = 14
        picker.widthAnchor.constraint(equalToConstant: 28).isActive = true
        picker.heightAnchor.constraint(equalToConstant: 28).isActive = true
        localized {
            picker.toolTip = L("color.tip")
            picker.setAccessibilityLabel(L("color.label"))
        }
        picker.target = self
        picker.action = #selector(sampleScreenColor)
        colorGroup.addArrangedSubview(picker)

        let stylePopup = NSPopUpButton()
        stylePopup.controlSize = .regular
        stylePopup.isBordered = false
        stylePopup.font = .systemFont(ofSize: 12, weight: .medium)
        localized {
            let selected = max(0, stylePopup.indexOfSelectedItem)
            stylePopup.removeAllItems()
            stylePopup.addItems(withTitles: [L("style.shadow"), L("style.stroke"), L("style.fill")])
            stylePopup.selectItem(at: selected)
        }
        stylePopup.target = self
        stylePopup.action = #selector(changeTextStyle(_:))
        localized {
            stylePopup.toolTip = L("style.tip")
            stylePopup.setAccessibilityLabel(L("style.label"))
        }
        stylePopup.translatesAutoresizingMaskIntoConstraints = false
        stylePopup.widthAnchor.constraint(equalToConstant: 104).isActive = true
        textStylePopup = stylePopup
        fontGroup.addArrangedSubview(stylePopup)

        fontGroup.orientation = .horizontal
        fontGroup.alignment = .centerY
        fontGroup.spacing = 6
        fontGroup.addArrangedSubview(smallLabel(L("size")))
        let sizeField = NSTextField()
        sizeField.controlSize = .regular
        sizeField.font = .monospacedDigitSystemFont(ofSize: 12, weight: .medium)
        sizeField.alignment = .right
        sizeField.isEditable = true
        sizeField.isSelectable = true
        sizeField.bezelStyle = .roundedBezel
        sizeField.stringValue = "24"
        sizeField.target = self
        sizeField.action = #selector(changeFontSize(_:))
        sizeField.delegate = self
        let number = NumberFormatter()
        number.numberStyle = .none
        number.allowsFloats = false
        number.minimum = 6
        number.maximum = 600
        number.usesGroupingSeparator = false
        sizeField.formatter = number
        localized {
            sizeField.toolTip = L("size.tip")
            sizeField.setAccessibilityLabel(L("size.label"))
        }
        sizeField.translatesAutoresizingMaskIntoConstraints = false
        sizeField.widthAnchor.constraint(equalToConstant: 44).isActive = true
        fontSizeField = sizeField
        fontGroup.addArrangedSubview(sizeField)
        fontGroup.addArrangedSubview(smallLabel("px"))
        optionsRow.addArrangedSubview(fontGroup)
        optionsRow.addArrangedSubview(colorGroup)

        mosaicGroup.orientation = .horizontal
        mosaicGroup.alignment = .centerY
        mosaicGroup.spacing = 10
        let mosaicMode = NSSegmentedControl(
            labels: [L("tool.mosaic"), L("tool.blur")],
            trackingMode: .selectOne,
            target: self,
            action: #selector(changeMosaicStyle(_:))
        )
        mosaicMode.controlSize = .regular
        mosaicMode.segmentStyle = .rounded
        mosaicMode.font = .systemFont(ofSize: 12, weight: .medium)
        mosaicMode.selectedSegment = 0
        localized {
            mosaicMode.setLabel(L("tool.mosaic"), forSegment: 0)
            mosaicMode.setLabel(L("tool.blur"), forSegment: 1)
            mosaicMode.toolTip = L("blur.tip")
        }
        mosaicMode.translatesAutoresizingMaskIntoConstraints = false
        mosaicMode.widthAnchor.constraint(equalToConstant: 166).isActive = true
        mosaicModeControl = mosaicMode
        mosaicGroup.addArrangedSubview(mosaicMode)
        mosaicGroup.addArrangedSubview(smallLabel(L("density")))
        let density = makeSlider(0.4, 0.05, 1, #selector(changeMosaicDensity(_:)))
        localized {
            density.setAccessibilityLabel(L("density.label"))
            density.toolTip = L("density.tip")
        }
        mosaicDensitySlider = density
        mosaicGroup.addArrangedSubview(density)
        mosaicGroup.addArrangedSubview(densityValue)
        optionsRow.addArrangedSubview(mosaicGroup)

        toolbarStack.orientation = .vertical
        toolbarStack.alignment = .centerX
        toolbarStack.spacing = 0
        toolbarStack.translatesAutoresizingMaskIntoConstraints = false
        toolbarStack.addArrangedSubview(stack)
        // 保持各工具的参数组合居中，不让滑杆吸收主行剩余宽度。
        optionsRow.translatesAutoresizingMaskIntoConstraints = false
        optionsSlot.addSubview(optionsRow)
        toolbarStack.addArrangedSubview(optionsSlot)
        NSLayoutConstraint.activate([
            optionsSlot.widthAnchor.constraint(equalTo: stack.widthAnchor),
            optionsRow.centerXAnchor.constraint(equalTo: optionsSlot.centerXAnchor),
            optionsRow.topAnchor.constraint(equalTo: optionsSlot.topAnchor),
            optionsRow.bottomAnchor.constraint(equalTo: optionsSlot.bottomAnchor)
        ])
        toolbar.addSubview(toolbarStack)
        canvas.addSubview(toolbar)

        toolbar.frame = CGRect(x: 0, y: 0, width: 600, height: 52)
        NSLayoutConstraint.activate([
            toolbarStack.leadingAnchor.constraint(equalTo: toolbar.leadingAnchor),
            toolbarStack.trailingAnchor.constraint(equalTo: toolbar.trailingAnchor),
            toolbarStack.topAnchor.constraint(equalTo: toolbar.topAnchor),
            toolbarStack.bottomAnchor.constraint(equalTo: toolbar.bottomAnchor)
        ])
        updateToolOptions()
    }

    /// 开发期诊断：读取第二行各参数分组的显隐状态。
    func visibleOptionGroups() -> (row: Bool, width: Bool, color: Bool, font: Bool, mosaic: Bool, textStyle: Bool) {
        (
            !optionsSlot.isHidden,
            !widthGroup.isHidden,
            !colorGroup.isHidden,
            !fontGroup.isHidden,
            !mosaicGroup.isHidden,
            !(textStylePopup?.isHidden ?? true)
        )
    }

    /// 开发期诊断：工具条实际尺寸（第二行出现时应变高）。
    func toolbarSizeForDiagnostics() -> CGSize { toolbar.frame.size }

    /// 开发期诊断：两行各自的拟合高度，用于确认隐藏参数行后不再占位。
    func toolbarRowHeights() -> (stack: CGFloat, options: CGFloat, optionsHidden: Bool) {
        (stack.fittingSize.height, optionsRow.fittingSize.height, optionsSlot.isHidden)
    }

    /// 开发期诊断：撤销/重做是否可用，用于核对图标黑/灰。
    func historyAvailability() -> (undo: Bool, redo: Bool) {
        (!undoStack.isEmpty, !redoStack.isEmpty)
    }

    /// 开发期诊断：触发一次撤销，等价于点按钮。
    func undoForDiagnostics() { undoAction() }

    func checkPinEditingForDiagnostics() -> Bool {
        guard let menu = canvas.menu, let editingItem,
              let tool = toolOrder.firstIndex(of: .arrow) else { return false }
        let index = menu.index(of: editingItem)
        guard index >= 0, editingItem.state == .on else { return false }
        toolButtons[tool].performClick(nil)
        guard canvas.tool == .arrow else { return false }
        toolButtons[tool].performClick(nil)
        guard canvas.tool == .select else { return false }
        add(Annotation(tool: .arrow, start: CGPoint(x: 10, y: 20), end: CGPoint(x: 90, y: 60)))
        confirmButton?.performClick(nil)
        guard !isEditingPin, editingItem.state == .off, canvas.annotations.count == 1 else { return false }
        menu.performActionForItem(at: index)
        guard isEditingPin, editingItem.state == .on, clearButton?.isEnabled == true else { return false }
        clearButton?.performClick(nil)
        guard canvas.annotations.isEmpty, clearButton?.isEnabled == false else { return false }
        undoButton?.performClick(nil)
        guard canvas.annotations.count == 1 else { return false }
        redoButton?.performClick(nil)
        guard canvas.annotations.isEmpty else { return false }
        undoButton?.performClick(nil)
        menu.performActionForItem(at: index)
        return !isEditingPin && editingItem.state == .off && canvas.annotations.count == 1
    }

    /// 开发期诊断：工具条图标的实际配色（label/tertiary/red/nil）。
    func toolbarIconTints() -> [String: String] {
        func name(_ color: NSColor?) -> String {
            guard let color = color?.usingColorSpace(.sRGB) else { return "nil" }
            func near(_ target: NSColor) -> Bool {
                guard let t = target.usingColorSpace(.sRGB) else { return false }
                return abs(color.redComponent - t.redComponent) < 0.02
                    && abs(color.greenComponent - t.greenComponent) < 0.02
                    && abs(color.blueComponent - t.blueComponent) < 0.02
                    && abs(color.alphaComponent - t.alphaComponent) < 0.02
            }
            if near(.labelColor) { return "label" }
            if near(.tertiaryLabelColor) { return "tertiary" }
            if near(.systemRed) { return "red" }
            return "other"
        }
        var result: [String: String] = [:]
        for (index, button) in toolButtons.enumerated() {
            result["tool\(index)"] = name(button.contentTintColor)
        }
        result["ocr"] = name(ocrButton?.contentTintColor)
        result["undo"] = name(undoButton?.contentTintColor)
        result["redo"] = name(redoButton?.contentTintColor)
        result["confirm"] = name(confirmButton?.contentTintColor)
        return result
    }

    /// 开发期诊断：每个工具按钮实际使用的图标（应为 Tabler 对应项）。
    func toolButtonIcons() -> [(String, Bool)] {
        zip(toolOrder, toolButtons).map { tool, button in
            (tool.tablerIcon.rawValue, button.image != nil && button.image!.isTemplate)
        }
    }

    /// 开发期快照入口：切换工具并立即刷新上下文工具条。
    func setToolForSnapshot(_ tool: AnnotationTool) {
        beginPinEditing()
        finishTextEditing(commit: true)
        canvas.tool = tool
        canvas.selectedIndex = nil
        updateToolButtons()
        updateToolOptions()
    }

    private func iconButton(
        icon: TablerIcon,
        tooltip: @autoclosure @escaping () -> String,
        tag: Int = 0,
        action: Selector
    ) -> GlassToolButton {
        let button = GlassToolButton()
        button.isClose = icon == .close
        localized {
            let text = tooltip()
            button.setAccessibilityLabel(text)
            button.toolTip = text
        }
        button.focusRingType = .none
        (button.cell as? NSButtonCell)?.highlightsBy = []
        if let image = icon.image(pointSize: 20) {
            button.image = image
            button.imagePosition = .imageOnly
        } else {
            // 矢量解析失败时退回文字，避免出现空按钮。
            button.title = tooltip()
        }
        // 图标配色规则：默认一律黑色；只有关闭是红色，撤销/重做按可用性黑/灰。
        button.contentTintColor = .labelColor
        button.isBordered = false
        button.bezelStyle = .regularSquare
        button.target = self
        button.action = action
        button.tag = tag
        button.wantsLayer = true
        button.layer?.cornerRadius = toolDiameter / 2
        button.translatesAutoresizingMaskIntoConstraints = false
        button.widthAnchor.constraint(equalToConstant: toolDiameter).isActive = true
        button.heightAnchor.constraint(equalToConstant: toolDiameter).isActive = true
        return button
    }

    private var dividers: [(line: NSBox, width: NSLayoutConstraint, height: NSLayoutConstraint)] = []

    private func addSeparator() {
        let line = NSBox()
        line.boxType = .custom
        line.borderWidth = 0
        line.titlePosition = .noTitle
        line.fillColor = .tertiaryLabelColor
        line.cornerRadius = 0.5
        line.translatesAutoresizingMaskIntoConstraints = false
        let width = line.widthAnchor.constraint(equalToConstant: ToolbarTuning.shared[.thickness])
        let height = line.heightAnchor.constraint(equalToConstant: ToolbarTuning.shared[.height])
        NSLayoutConstraint.activate([width, height])
        stack.addArrangedSubview(line)
        dividers.append((line, width, height))
    }

    @objc private func applyTuning() {
        let tuning = ToolbarTuning.shared
        toolbar.refresh()
        stack.spacing = tuning[.gap]
        let items = stack.arrangedSubviews
        for (line, width, height) in dividers {
            guard let i = items.firstIndex(of: line) else { continue }
            stack.setCustomSpacing(tuning[.padding], after: items[i - 1])
            stack.setCustomSpacing(tuning[.padding], after: line)
            width.constant = tuning[.thickness]
            height.constant = tuning[.height]
            line.cornerRadius = width.constant / 2
        }
        resizeToolbar()
        updateToolbarVisibilityAtCurrentMouse()
    }

    /// 第二行只显示当前工具或当前选中标注真正需要的设置。
    private func updateToolOptions() {
        let selected = canvas.selectedIndex.flatMap {
            annotations.indices.contains($0) ? annotations[$0] : nil
        }
        let kind = selected?.tool ?? canvas.tool
        let showStroke: Bool
        switch kind {
        case .rectangle, .ellipse, .line, .arrow, .pen, .highlighter:
            showStroke = true
        default:
            showStroke = false
        }
        let showText = kind == .text
        let showMosaic = kind == .mosaic
        let showColor = showStroke || showText

        widthGroup.isHidden = !showStroke
        colorGroup.isHidden = !showColor
        textStylePopup?.isHidden = !showText
        fontGroup.isHidden = !showText
        mosaicGroup.isHidden = !showMosaic
        optionsSlot.isHidden = !(showStroke || showText || showMosaic)

        widthSlider?.doubleValue = Double(selected?.lineWidth ?? canvas.lineWidth)
        if showColor { updateColorButtons() }
        if showText {
            syncTextControls()
        }
        if showMosaic {
            let style = selected?.mosaicStyle ?? canvas.mosaicStyle
            let density = selected?.mosaicDensity ?? canvas.mosaicDensity
            syncMosaicControls(style: style, density: density)
        }
        resizeToolbar()
    }

    private func syncMosaicControls(style: MosaicStyle, density: CGFloat) {
        mosaicModeControl?.selectedSegment = style == .gaussian ? 1 : 0
        mosaicDensitySlider?.doubleValue = Double(density)
        densityValue.stringValue = String(format: "%.0f%%", density * 100)
    }

    private func resizeToolbar() {
        toolbarStack.layoutSubtreeIfNeeded()
        // 直接由当前约束计算，避免调整半点分隔线后 fittingSize 沿用上一帧的宽度。
        let count = stack.arrangedSubviews.count - dividers.count
        let gaps = count - 1 - dividers.count
        let buttons = CGFloat(count) * toolDiameter + CGFloat(gaps) * stack.spacing
        let lines = dividers.reduce(CGFloat.zero) { $0 + $1.width.constant + 2 * ToolbarTuning.shared[.padding] }
        let width = ceil(buttons + lines + stack.edgeInsets.left + stack.edgeInsets.right)
        let height = max(52, ceil(toolbarStack.fittingSize.height))
        let size = CGSize(width: width, height: height)
        guard toolbar.frame.size != size else { return }
        toolbar.frame.size = size
        layoutToolbar()
    }

    private func layoutToolbar() {
        canvas.layoutSubtreeIfNeeded()
        layoutPinButtons()
        let size = toolbar.frame.size
        let margin: CGFloat = 12
        let gap: CGFloat = 12
        let rect = canvas.imageRect

        var origin = CGPoint(
            x: rect.midX - size.width / 2,
            y: rect.minY - gap - size.height
        )
        if origin.y < margin {
            origin.y = rect.maxY + gap
            if origin.y + size.height > canvas.bounds.maxY - margin {
                origin.y = max(margin, rect.minY + gap)
            }
        }
        origin.x = min(max(margin, origin.x), canvas.bounds.maxX - size.width - margin)
        toolbar.frame.origin = origin
    }

    // MARK: - 工具栏显隐

    private func updateToolbarVisibilityAtCurrentMouse() {
        guard let window else { return }
        let windowPoint = window.convertPoint(fromScreen: NSEvent.mouseLocation)
        updateToolbarVisibility(at: canvas.convert(windowPoint, from: nil))
    }

    private func buildPinControls() {
        localized { [editPinButton, closePinButton] in
            editPinButton.toolTip = L("edit")
            editPinButton.setAccessibilityLabel(L("edit"))
            closePinButton.toolTip = L("pin.close")
            closePinButton.setAccessibilityLabel(L("pin.close"))
        }
        editPinButton.target = self
        editPinButton.action = #selector(beginPinEditing)
        closePinButton.target = self
        closePinButton.action = #selector(closePin)
        for button in [editPinButton, closePinButton] {
            button.isHidden = true
            canvas.addSubview(button)
        }
        let menu = NSMenu()
        menu.autoenablesItems = false
        func item(_ title: @autoclosure @escaping () -> String, _ action: Selector, target: AnyObject) -> NSMenuItem {
            let item = menu.addItem(withTitle: "", action: action, keyEquivalent: "")
            localized { item.title = title() }
            item.target = target
            return item
        }
        _ = item(L("copy"), #selector(copySelectionOrPin), target: self)
        _ = item(L("download"), #selector(downloadPin), target: self)
        menu.addItem(.separator())
        editingItem = item(L("edit"), #selector(toggleToolbar), target: self)
        _ = item(L("restore"), #selector(InlineCanvasView.restoreScale), target: canvas)
        menu.addItem(.separator())
        _ = item(L("close"), #selector(closePin), target: self)
        canvas.menu = menu
    }

    private func overPinButton(_ point: CGPoint) -> Bool {
        (!editPinButton.isHidden && editPinButton.frame.contains(point)) ||
        (!closePinButton.isHidden && closePinButton.frame.contains(point))
    }

    private func layoutPinButtons() {
        let rect = canvas.imageRect.intersection(canvas.bounds)
        guard !rect.isNull else { return }
        let side = editPinButton.frame.width
        let y = max(0, min(canvas.bounds.maxY - side, rect.maxY - min(8, rect.height / 4) - side))
        let span = max(side * 2 + 6, rect.width - 16)
        let x = min(max(0, rect.midX - span / 2), canvas.bounds.width - span)
        editPinButton.setFrameOrigin(CGPoint(x: x, y: y))
        closePinButton.setFrameOrigin(CGPoint(x: x + span - side, y: y))
    }

    private func updateToolbarVisibility(at point: CGPoint) {
        let showBar = isEditingPin && !sampling
        let showCorners = !isEditingPin && !canvas.isMouseDown && Self.sampler == nil &&
            (canvas.imageRect.contains(point) || overPinButton(point)) &&
            canvas.liveText?.overlay.hasActiveTextSelection != true
        guard toolbar.isHidden == showBar || editPinButton.isHidden == showCorners else { return }
        toolbar.isHidden = !showBar
        editPinButton.isHidden = !showCorners
        closePinButton.isHidden = !showCorners
    }

    var toolbarForDiagnostics: NSView { toolbar }

    @objc func beginPinEditing() {
        guard !isEditingPin else { return }
        isEditingPin = true
        statusToken = UUID()
        canvas.statusMessage = nil
        editingItem?.state = .on
        window?.makeKeyAndOrderFront(nil)
        window?.makeFirstResponder(canvas)
        layoutToolbar()
        updateMousePassthrough()
    }

    @objc private func closePin() { close() }

    // MARK: - 工具栏动作

    @objc private func selectTool(_ sender: NSButton) {
        guard sender.tag >= 0, sender.tag < toolOrder.count else { return }
        finishTextEditing(commit: true)
        let selectedTool = toolOrder[sender.tag]
        canvas.tool = canvas.tool == selectedTool ? .select : selectedTool
        canvas.selectedIndex = nil
        updateToolButtons()
        updateToolOptions()
        window?.makeFirstResponder(canvas)
    }

    @objc private func selectColor(_ sender: ToolbarSwatch) {
        applyColor(sender.color)
    }

    @objc private func sampleScreenColor() {
        guard Self.sampler == nil else { return }
        finishTextEditing(commit: true)
        let sampler = NSColorSampler()
        Self.sampler = sampler
        sampling = true
        updateMousePassthrough()
        window?.displayIfNeeded()
        sampler.show { [weak self] color in
            Self.sampler = nil
            self?.finishSampling(color)
        }
    }

    func finishSampling(_ color: NSColor?) {
        guard let window, window.isVisible else { return }
        sampling = false
        if let color { applyColor(color.usingColorSpace(.sRGB) ?? color) }
        window.makeKey()
        window.makeFirstResponder(canvas)
        updateMousePassthrough()
    }

    private func applyColor(_ color: NSColor) {
        canvas.color = color
        if let index = canvas.selectedIndex, annotations.indices.contains(index), annotations[index].color != color {
            pushUndoSnapshot()
            annotations[index].color = color
            canvas.annotations = annotations
        }
        updateColorButtons()
        window?.makeFirstResponder(canvas)
    }

    @objc private func changeWidth(_ sender: NSSlider) {
        let width = CGFloat(sender.doubleValue)
        canvas.lineWidth = width
        if let index = canvas.selectedIndex, annotations.indices.contains(index) {
            pushUndoSnapshot()
            annotations[index].lineWidth = width
            canvas.annotations = annotations
        }
        window?.makeFirstResponder(canvas)
    }

    @objc private func changeMosaicStyle(_ sender: NSSegmentedControl) {
        applyMosaicStyle(sender.selectedSegment == 1 ? .gaussian : .mosaic)
    }

    /// 开发期诊断入口：等价于点选马赛克/高斯模糊段控。
    func setMosaicStyleForSnapshot(_ style: MosaicStyle) {
        applyMosaicStyle(style)
    }

    private func applyMosaicStyle(_ style: MosaicStyle) {
        canvas.mosaicStyle = style
        if let index = canvas.selectedIndex,
           annotations.indices.contains(index),
           annotations[index].tool == .mosaic {
            pushUndoSnapshot()
            annotations[index].mosaicStyle = style
            canvas.annotations = annotations
        }
        syncMosaicControls(style: style, density: canvas.mosaicDensity)
        window?.makeFirstResponder(canvas)
    }

    @objc private func changeMosaicDensity(_ sender: NSSlider) {
        let density = min(max(CGFloat(sender.doubleValue), 0.05), 1)
        canvas.mosaicDensity = density
        syncMosaicControls(style: canvas.mosaicStyle, density: density)
        if let index = canvas.selectedIndex,
           annotations.indices.contains(index),
           annotations[index].tool == .mosaic {
            pushUndoSnapshot()
            annotations[index].mosaicDensity = density
            canvas.annotations = annotations
        }
        window?.makeFirstResponder(canvas)
    }

    @objc private func changeTextStyle(_ sender: NSPopUpButton) {
        guard textStyleValues.indices.contains(sender.indexOfSelectedItem) else { return }
        let style = textStyleValues[sender.indexOfSelectedItem]
        canvas.textOutlineRatio = style.outline
        canvas.textBackgroundFill = style.background

        if let index = canvas.selectedIndex,
           annotations.indices.contains(index),
           annotations[index].tool == .text {
            pushUndoSnapshot()
            annotations[index].textOutlineRatio = style.outline
            annotations[index].textBackgroundFill = style.background
            canvas.annotations = annotations
            canvas.needsDisplay = true
        }
        syncTextControls()
        window?.makeFirstResponder(canvas)
    }

    @objc private func changeFontSize(_ sender: NSTextField) {
        applyFontSize(CGFloat(sender.integerValue))
    }

    private func applyFontSize(_ raw: CGFloat) {
        guard !isApplyingFontSize else { return }
        isApplyingFontSize = true
        defer { isApplyingFontSize = false }
        let size = min(600, max(6, raw.rounded()))

        // 点击字号框会结束正在进行的文字输入；先提交再改字号。
        if textField != nil {
            finishTextEditing(commit: true)
        }

        guard let index = canvas.selectedIndex,
              annotations.indices.contains(index),
              annotations[index].tool == .text else {
            canvas.textFontSize = size
            syncTextControls()
            window?.makeFirstResponder(canvas)
            return
        }

        guard abs(annotations[index].fontSize - size) > 0.001 else {
            syncTextControls()
            window?.makeFirstResponder(canvas)
            return
        }
        pushUndoSnapshot()
        annotations[index].fontSize = size
        canvas.textFontSize = size
        canvas.annotations = annotations
        canvas.needsDisplay = true
        syncTextControls()
        window?.makeFirstResponder(canvas)
    }

    /// 选中文字时把工具条的样式/字号同步到该文字；否则显示“新建文字”的默认值。
    private func syncTextControls() {
        let annotation = canvas.selectedIndex.flatMap {
            annotations.indices.contains($0) ? annotations[$0] : nil
        }
        let text = annotation?.tool == .text ? annotation : nil

        let style: (outline: CGFloat, background: Bool)
        if let text {
            style = (text.textOutlineRatio, text.textBackgroundFill)
            canvas.textOutlineRatio = style.outline
            canvas.textBackgroundFill = style.background
            canvas.textFontSize = text.fontSize
        } else {
            style = (canvas.textOutlineRatio, canvas.textBackgroundFill)
        }

        if let popup = textStylePopup {
            let index = textStyleValues.firstIndex {
                $0.background == style.background && abs($0.outline - style.outline) < 0.001
            } ?? 0
            popup.selectItem(at: index)
        }

        // 用户正在输入字号时不要覆盖输入框内容。
        if let field = fontSizeField, field.currentEditor() == nil {
            let size = text?.fontSize ?? canvas.textFontSize
            field.stringValue = String(Int(size.rounded()))
        }
    }

    private func updateToolButtons() {
        for (index, button) in toolButtons.enumerated() {
            let active = toolOrder[index] == canvas.tool
            // 选中态只靠背景提示，图标始终黑色，不跟着换色。
            button.contentTintColor = .labelColor
            button.selectedTool = active
        }
    }

    private func updateColorButtons() {
        let color = canvas.selectedIndex.flatMap { annotations.indices.contains($0) ? annotations[$0].color : nil } ?? canvas.color
        let preset = palette.firstIndex(of: color)
        if preset == nil {
            customSwatch.color = color
            customSwatch.isHidden = false
            customSwatch.toolTip = L("color.use")
        }
        for (index, button) in colorButtons.enumerated() {
            button.chosen = index == (preset ?? palette.count)
        }
    }

    private func updateHistoryButtons() {
        let canUndo = !undoStack.isEmpty
        let canRedo = !redoStack.isEmpty
        undoButton?.isEnabled = canUndo
        redoButton?.isEnabled = canRedo
        // 显式着色：模板图在禁用态不会自动变灰，这里手动区分黑/灰。
        undoButton?.contentTintColor = canUndo ? .labelColor : .tertiaryLabelColor
        redoButton?.contentTintColor = canRedo ? .labelColor : .tertiaryLabelColor
    }

    // MARK: - 标注

    private func pushUndoSnapshot() {
        undoStack.append(annotations)
        if undoStack.count > 100 { undoStack.removeFirst() }
        redoStack.removeAll()
        updateHistoryButtons()
    }

    private func add(_ annotation: Annotation) {
        pushUndoSnapshot()
        annotations.append(annotation)
        canvas.annotations = annotations
        // 画完立即选中刚提交的图形，直接进入可拖拽/改色的二次编辑状态。
        canvas.selectedIndex = annotations.count - 1
    }

    private func deleteSelectedAnnotation() {
        guard let index = canvas.selectedIndex, annotations.indices.contains(index) else {
            NSSound.beep()
            return
        }
        pushUndoSnapshot()
        annotations.remove(at: index)
        canvas.selectedIndex = nil
        canvas.annotations = annotations
    }

    private func copySelectedAnnotation() {
        guard let index = canvas.selectedIndex, annotations.indices.contains(index) else {
            NSSound.beep()
            return
        }
        annotationClipboard = annotations[index]
    }

    private func pasteAnnotation() {
        guard var copy = annotationClipboard else {
            NSSound.beep()
            return
        }
        pushUndoSnapshot()
        copy = copy.translated(byX: 24, y: -24)
        annotations.append(copy)
        canvas.annotations = annotations
        canvas.selectedIndex = copy.tool == canvas.tool ? annotations.count - 1 : nil
    }

    @objc private func clearAnnotations() {
        finishTextEditing(commit: true)
        guard !annotations.isEmpty else { return }
        pushUndoSnapshot()
        canvas.endEditingGesture()
        annotations.removeAll()
        canvas.annotations = annotations
        updateToolButtons()
        updateToolOptions()
        window?.makeFirstResponder(canvas)
    }

    @objc private func undoAction() {
        guard let previous = undoStack.popLast() else {
            NSSound.beep()
            return
        }
        redoStack.append(annotations)
        annotations = previous
        canvas.selectedIndex = nil
        canvas.annotations = annotations
        updateHistoryButtons()
    }

    @objc private func redoAction() {
        guard let next = redoStack.popLast() else {
            NSSound.beep()
            return
        }
        undoStack.append(annotations)
        annotations = next
        canvas.selectedIndex = nil
        canvas.annotations = annotations
        updateHistoryButtons()
    }

    /// 输入框字号和最终绘制使用同一套字体与像素尺寸，避免确认后“变大/变小”。
    private func textFieldHeight(for font: NSFont) -> CGFloat {
        ceil(font.ascender - font.descender + font.leading) + 8
    }

    /// 让 field editor 左上角与输入框完全重合，去掉系统默认的 2pt 文本内缩。
    private func configureTextFieldEditor(_ field: NSTextField) {
        guard let editor = field.currentEditor() as? NSTextView else { return }
        editor.textContainerInset = .zero
        editor.textContainer?.lineFragmentPadding = 0
    }

    private func updateTextFieldPosition() {
        guard let field = textField, let point = textFieldPoint else { return }
        let font = field.font ?? NSFont.systemFont(ofSize: 15, weight: .semibold)
        let height = textFieldHeight(for: font)
        let anchor = canvas.viewPoint(forImagePoint: point)
        var frame = field.frame
        frame.size.height = height
        // NSTextView 是 flipped 的：文字基线 = 输入框顶边 - ascent。
        var origin = CGPoint(x: anchor.x, y: anchor.y + font.ascender - height)
        origin.x = min(max(8, origin.x), canvas.bounds.width - frame.width - 8)
        origin.y = min(max(8, origin.y), canvas.bounds.height - height - 8)
        frame.origin = origin
        field.frame = frame
    }

    /// 输入框宽度跟随文字数量变化，最短 80pt，最长不超过画布。
    private func resizeTextFieldToFit() {
        guard let field = textField else { return }
        let font = field.font ?? NSFont.systemFont(ofSize: 15, weight: .semibold)
        let current = (field.currentEditor()?.string ?? field.stringValue)
        let placeholderWidth = ((field.placeholderString ?? "") as NSString)
            .size(withAttributes: [.font: font]).width
        let emptyWidth = min(max(80, ceil(placeholderWidth) + 16), 200)
        let textWidth = current.isEmpty
            ? emptyWidth
            : (current as NSString).size(withAttributes: [.font: font]).width
        let width = min(max(80, ceil(textWidth) + 16), max(80, canvas.bounds.width - 16))
        var frame = field.frame
        frame.size.width = width
        frame.size.height = textFieldHeight(for: font)
        field.frame = frame
        updateTextFieldPosition()
    }

    /// 双击已有文字：以原字号、原样式和原内容重新进入输入状态。
    private func beginTextEditing(index: Int) {
        guard annotations.indices.contains(index), annotations[index].tool == .text else { return }
        beginText(at: annotations[index].start, editing: index)
    }

    private func beginText(at point: CGPoint, editing index: Int? = nil) {
        finishTextEditing(commit: true)

        let editing = index.flatMap { annotations.indices.contains($0) ? annotations[$0] : nil }
        let editingIndex = editing == nil ? nil : index
        let startPoint = editing?.start ?? point
        let displayScale = canvas.imageRect.width / max(canvas.imageSize.width, 1)
        let fontSize = editing?.fontSize ?? canvas.textFontSize

        // 输入框与最终绘制共用 annotation.fontSize × 显示缩放，不再夹到 14...36。
        let field = NSTextField()
        field.delegate = self
        let fieldFont = NSFont.systemFont(
            ofSize: max(1, fontSize * displayScale),
            weight: .semibold
        )
        field.font = fieldFont
        field.cell?.usesSingleLineMode = true
        field.lineBreakMode = .byClipping
        let usesBackground = editing?.textBackgroundFill ?? canvas.textBackgroundFill
        let textColor = editing?.color ?? canvas.color
        field.textColor = usesBackground ? .white : textColor
        field.stringValue = editing?.text ?? ""
        field.placeholderString = L("text.placeholder")
        field.focusRingType = .none
        field.isBezeled = false
        field.isBordered = false
        field.drawsBackground = false
        field.backgroundColor = .clear
        field.isEditable = true
        field.isSelectable = true
        field.wantsLayer = true
        field.layer?.cornerRadius = usesBackground ? min(8, fieldFont.pointSize * 0.28) : 0
        field.layer?.masksToBounds = usesBackground
        field.layer?.backgroundColor = usesBackground ? textColor.cgColor : NSColor.clear.cgColor
        field.target = self
        field.action = #selector(textFieldSubmitted)

        let anchor = canvas.viewPoint(forImagePoint: startPoint)
        let height = textFieldHeight(for: fieldFont)
        field.frame = CGRect(
            x: anchor.x,
            y: anchor.y + fieldFont.ascender - height,
            width: 80,
            height: height
        )

        canvas.clearHover()
        canvas.isEditingText = true
        canvas.editingAnnotationIndex = editingIndex
        canvas.addSubview(field, positioned: .above, relativeTo: toolbar)
        textField = field
        textFieldPoint = startPoint
        editingTextIndex = editingIndex
        canvas.textFontSize = fontSize
        if let editingIndex {
            canvas.selectedIndex = editingIndex
        }
        resizeTextFieldToFit()
        window?.makeFirstResponder(field)
        configureTextFieldEditor(field)
        if let editor = field.currentEditor() {
            editor.selectedRange = NSRange(location: 0, length: (editor.string as NSString).length)
        }
        syncTextControls()
    }

    func controlTextDidBeginEditing(_ obj: Notification) {
        guard let field = obj.object as? NSTextField, field === textField else { return }
        configureTextFieldEditor(field)
    }

    func controlTextDidChange(_ obj: Notification) {
        guard let field = obj.object as? NSTextField, field === textField else { return }
        resizeTextFieldToFit()
    }

    @objc private func textFieldSubmitted() {
        finishTextEditing(commit: true)
    }

    private func finishTextEditing(commit: Bool) {
        guard !isCommittingText, let field = textField else { return }
        isCommittingText = true
        defer { isCommittingText = false }

        let rawText = field.currentEditor()?.string ?? field.stringValue
        let text = rawText.trimmingCharacters(in: .whitespacesAndNewlines)
        let point = textFieldPoint
        let editIndex = editingTextIndex
        field.removeFromSuperview()
        textField = nil
        textFieldPoint = nil
        editingTextIndex = nil
        canvas.editingAnnotationIndex = nil
        canvas.isEditingText = false

        if commit, !text.isEmpty {
            if let editIndex {
                // 重新编辑只改文字内容，保留原位置、字号、旋转和描边/底色样式。
                if annotations.indices.contains(editIndex) {
                    if annotations[editIndex].text != text {
                        pushUndoSnapshot()
                        annotations[editIndex].text = text
                        canvas.annotations = annotations
                    }
                    canvas.selectedIndex = editIndex
                    canvas.needsDisplay = true
                }
            } else if let point {
                var annotation = Annotation(tool: .text, start: point, end: point)
                annotation.text = text
                annotation.color = canvas.color
                annotation.fontSize = canvas.textFontSize
                annotation.textOutlineRatio = canvas.textOutlineRatio
                annotation.textBackgroundFill = canvas.textBackgroundFill
                add(annotation)
            }
        }
        syncTextControls()
        window?.makeFirstResponder(canvas)
    }

    func controlTextDidEndEditing(_ obj: Notification) {
        if let field = obj.object as? NSTextField, field === fontSizeField {
            applyFontSize(CGFloat(field.integerValue))
            return
        }
        finishTextEditing(commit: true)
    }

    // MARK: - 输出

    private func renderedImage() -> CGImage? {
        ImageExporter.render(image: image, annotations: annotations)
    }

    private func copySelectedText() -> Bool {
        guard let selection = canvas.liveText, !selection.isHidden,
              selection.overlay.hasActiveTextSelection else { return false }
        let text = selection.overlay.selectedText
        guard !text.isEmpty else { return false }
        let board = NSPasteboard.general
        board.clearContents()
        let copied = board.setString(text, forType: .string)
        showStatus(L(copied ? "copied" : "copy.failed"), duration: 1.2)
        return true
    }

    @objc private func copySelectionOrPin() {
        if !copySelectedText() { copyPin() }
    }

    @objc private func copyPin() {
        finishTextEditing(commit: true)
        guard let final = renderedImage(),
              ImageExporter.copyToPasteboard(final, pointSize: capturePointSize) else {
            showStatus(L("copy.failed"))
            return
        }
        showStatus(L("copied"), duration: 1.2)
    }

    @objc private func downloadPin() { saveImage(closeAfter: false) }
    @objc private func saveAction() { saveImage(closeAfter: true) }

    private func saveImage(closeAfter: Bool) {
        finishTextEditing(commit: true)
        guard let final = renderedImage() else {
            NSSound.beep()
            return
        }

        let output = ImageExporter.Output(final, targetPointSize: Prefs.retinaDownscale ? capturePointSize : nil)
        let panel = NSSavePanel()
        panel.allowedContentTypes = [output.contentType]
        panel.nameFieldStringValue = output.defaultFileName
        panel.canCreateDirectories = true
        do {
            panel.directoryURL = try Prefs.prepareSaveDirectory()
        } catch {
            let alert = NSAlert(error: error)
            alert.window.level = .modalPanel
            alert.runModal()
            return
        }

        // 先收起当前贴图，取消后恢复。
        window?.orderOut(nil)
        NSApp.activate(ignoringOtherApps: true)

        panel.level = .modalPanel
        let response = panel.runModal()
        guard response == .OK, let url = panel.url else {
            restoreWindow()
            return
        }

        do {
            try output.save(to: url)
            Prefs.saveDirectory = url.deletingLastPathComponent()
            if closeAfter { close() } else { restoreWindow(); showStatus(L("saved")) }
        } catch {
            let alert = NSAlert()
            alert.messageText = L("save.failed")
            alert.informativeText = error.localizedDescription
            alert.window.level = .modalPanel
            alert.runModal()
            restoreWindow()
        }
    }

    @objc private func toggleToolbar() {
        if isEditingPin { finishPinEditing() } else { beginPinEditing() }
    }

    @objc private func finishPinEditing() {
        guard isEditingPin, Self.sampler == nil else { return }
        finishTextEditing(commit: true)
        isEditingPin = false
        editingItem?.state = .off
        canvas.endEditingGesture()
        updateToolButtons()
        updateHistoryButtons()
        updateToolOptions()
        window?.makeFirstResponder(canvas)
        updateMousePassthrough()
    }

    private func restoreWindow() {
        window?.orderFrontRegardless()
        window?.makeKeyAndOrderFront(nil)
        window?.sharingType = .readOnly
        NSApp.activate(ignoringOtherApps: true)
        window?.orderFrontRegardless()
        window?.makeKeyAndOrderFront(nil)
        window?.makeFirstResponder(canvas)
        canvas.needsDisplay = true
        // 窗口上屏后按指针位置刷新角标。
        updateToolbarVisibilityAtCurrentMouse()
        updateMousePassthrough()
    }

    // MARK: - 键盘

    // MARK: - 文字识别

    @objc private func recognizeText() {
        guard !isRecognizing else { return }
        finishTextEditing(commit: true)
        guard let image = renderedImage() else {
            showStatus(L("ocr.retry"))
            return
        }
        isRecognizing = true
        ocrButton?.isEnabled = false
        ocrButton?.contentTintColor = .tertiaryLabelColor
        showStatus(L("ocr.busy"))

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let text = TextRecognizer.recognize(image)
            DispatchQueue.main.async {
                guard let self else { return }
                self.isRecognizing = false
                self.ocrButton?.isEnabled = true
                self.ocrButton?.contentTintColor = .labelColor

                guard !text.isEmpty else {
                    NSSound.beep()
                    self.showStatus(L("ocr.empty"))
                    return
                }

                let pasteboard = NSPasteboard.general
                pasteboard.clearContents()
                pasteboard.setString(text, forType: .string)
                let lineCount = text.split(separator: "\n").count
                self.showStatus(L("ocr.count", lineCount))
            }
        }
    }

    private func showStatus(_ text: String, duration: TimeInterval = 2.4) {
        let token = UUID()
        statusToken = token
        canvas.statusMessage = text
        DispatchQueue.main.asyncAfter(deadline: .now() + duration) { [weak self] in
            guard let self, self.statusToken == token else { return }
            self.canvas.statusMessage = nil
        }
    }

    private func handleEscape() {
        guard Self.sampler == nil else { return }
        if canvas.liveText?.deselect() == true { return }
        if isEditingPin { finishPinEditing() } else { close() }
    }

    private func handleKey(_ event: NSEvent) -> Bool {
        if Self.sampler != nil { return event.keyCode == 53 }
        if event.keyCode == 53 {
            handleEscape()
            return true
        }

        if event.modifierFlags.intersection([.command, .control, .option, .shift]) == .command,
           event.charactersIgnoringModifiers?.lowercased() == "c",
           copySelectedText() { return true }

        if !isEditingPin {
            if event.keyCode == 97 { beginPinEditing(); return true }
            if event.modifierFlags.contains(.command) {
                switch event.charactersIgnoringModifiers?.lowercased() {
                case "c": copyPin(); return true
                case "s": downloadPin(); return true
                default: break
                }
            }
            if event.keyCode == 36 || event.keyCode == 76 { copyPin(); return true }
            return false
        }

        // 正在输入文字时，把按键留给文本编辑器（包括 Tab 切换焦点）。
        if let responder = window?.firstResponder, responder is NSTextView {
            return false
        }

        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        // F6 进入工具条，方向键切换焦点；保留画布 Tab 和回车的既有语义。
        let focused = window?.firstResponder as? GlassToolButton
        let plain = flags.intersection([.command, .control, .option, .shift]).isEmpty
        if plain && (event.keyCode == 97 || (focused != nil && [123, 124].contains(event.keyCode))) {
            if event.keyCode == 97, focused != nil {
                window?.makeFirstResponder(canvas)
                updateToolbarVisibilityAtCurrentMouse()
                return true
            }
            let buttons = stack.arrangedSubviews.compactMap { $0 as? GlassToolButton }.filter(\.isEnabled)
            let current = buttons.firstIndex { $0 === focused }
            let next = current.map { ($0 + (event.keyCode == 123 ? -1 : 1) + buttons.count) % buttons.count }
            window?.makeFirstResponder(buttons[next ?? buttons.firstIndex(where: \.selectedTool) ?? 0])
            return true
        }
        if plain, let focused, [36, 76, 49].contains(event.keyCode) {
            focused.performClick(nil)
            return true
        }
        if event.keyCode == 48,
           !flags.contains(.command),
           !flags.contains(.control),
           !flags.contains(.option),
           !flags.contains(.shift) {
            toggleLineArrow()
            return true
        }

        if event.keyCode == 36 || event.keyCode == 76 {
            copyPin()
            return true
        }

        if event.keyCode == 51 || event.keyCode == 117 {
            if canvas.selectedIndex != nil {
                deleteSelectedAnnotation()
                return true
            }
            return false
        }

        if flags.contains(.control), flags.contains(.shift) {
            switch event.charactersIgnoringModifiers?.lowercased() {
            case "c":
                copySelectedAnnotation()
                return true
            case "v":
                pasteAnnotation()
                return true
            default:
                break
            }
        }

        guard flags.contains(.command) else { return false }

        switch event.charactersIgnoringModifiers?.lowercased() {
        case "c":
            copyPin()
            return true
        case "s":
            saveAction()
            return true
        case "z":
            if flags.contains(.shift) { redoAction() } else { undoAction() }
            return true
        default:
            return false
        }
    }

    /// Tab 在当前工具和选中的线/箭头之间切换直线与箭头。
    private func toggleLineArrow() {
        let selected = canvas.selectedIndex.flatMap { annotations.indices.contains($0) ? $0 : nil }

        if let selected, annotations[selected].tool == .line || annotations[selected].tool == .arrow {
            pushUndoSnapshot()
            let next: AnnotationTool = annotations[selected].tool == .line ? .arrow : .line
            annotations[selected].tool = next
            canvas.annotations = annotations
            canvas.tool = next
            updateToolButtons()
            return
        }

        if canvas.tool == .line || canvas.tool == .arrow {
            canvas.tool = canvas.tool == .line ? .arrow : .line
            updateToolButtons()
            return
        }

        NSSound.beep()
    }

    override func close() {
        window?.close()
    }

    func windowWillClose(_ notification: Notification) {
        canvas.stopLiveText()
        if let keyMonitor {
            NSEvent.removeMonitor(keyMonitor)
            self.keyMonitor = nil
        }
        // NotificationCenter.default.removeObserver(self, name: ToolbarTuning.changed, object: nil)
        stopPassthroughTimer()
        onClose?()
        onClose = nil
    }

    @objc private func refreshFocus() { canvas.needsDisplay = true }

    func windowDidBecomeKey(_ notification: Notification) { refreshFocus() }
    func windowDidResignKey(_ notification: Notification) { refreshFocus() }

    func windowDidResize(_ notification: Notification) {
        layoutToolbar()
    }
}
