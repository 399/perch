import AppKit
import UniformTypeIdentifiers

/// 截图后的原位编辑：截图留在桌面原位并带阴影，可拖动/滚轮缩放，保存/复制时才合成标注。
@MainActor
final class InlineEditorController: NSWindowController, NSWindowDelegate, NSTextFieldDelegate {
    var onClose: (() -> Void)?

    private let image: CGImage
    private let capturePointSize: CGSize
    private let canvas: InlineCanvasView
    private let toolbar = NSView()
    private let stack = NSStackView()
    private let toolbarStack = NSStackView()
    private let optionsRow = NSStackView()
    private let widthGroup = NSStackView()
    private let colorGroup = NSStackView()
    private let fontGroup = NSStackView()
    private let mosaicGroup = NSStackView()

    private let toolOrder: [AnnotationTool] = [
        .select, .rectangle, .ellipse, .line, .arrow, .pen, .highlighter, .text, .mosaic
    ]
    private var toolButtons: [NSButton] = []

    private let palette: [NSColor] = [
        .systemRed, .systemOrange, .systemYellow, .systemGreen, .systemBlue, .white, .black
    ]
    private var colorButtons: [NSButton] = []
    private var selectedColorIndex = 0

    private let textStyleTitles = ["常规：阴影", "描边：细描边", "填充：底色"]
    private let textStyleValues: [(outline: CGFloat, background: Bool)] = [
        (0, false), (0.05, false), (0, true)
    ]
    private var textStylePopup: NSPopUpButton?
    private var fontSizeField: NSTextField?

    private var annotations: [Annotation] = []
    private var annotationClipboard: Annotation?
    private var undoStack: [[Annotation]] = []
    private var redoStack: [[Annotation]] = []

    private var undoButton: NSButton?
    private var redoButton: NSButton?
    private var widthSlider: NSSlider?
    private var mosaicModeControl: NSSegmentedControl?
    private var mosaicDensitySlider: NSSlider?
    private var ocrButton: NSButton?
    private var closeButtonRef: NSButton?
    private var mouseMonitor: Any?
    private var keyMonitor: Any?
    private var rightClickMonitor: Any?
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
        window.level = .screenSaver
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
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
            self?.widthSlider?.doubleValue = width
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

        buildToolbar()
        toolbar.isHidden = true
        mouseMonitor = NSEvent.addLocalMonitorForEvents(matching: [.mouseMoved, .leftMouseDragged]) { [weak self] event in
            self?.updateToolbarVisibility(for: event)
            return event
        }
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown]) { [weak self] event in
            guard let self,
                  self.window?.isVisible == true,
                  event.keyCode == 53,
                  NSApp.modalWindow == nil else { return event }
            // Esc 在任何时候都取消整个截图，包括文字输入中和正在识别时。
            self.close()
            return nil
        }
        rightClickMonitor = NSEvent.addLocalMonitorForEvents(matching: [.rightMouseDown]) { [weak self] event in
            guard let self,
                  let window = self.window,
                  window.isVisible,
                  event.window === window,
                  self.textField == nil else { return event }
            // 非编辑状态右键取消；文字输入中把右键留给文本编辑器。
            self.close()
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
        // 窗口真正上屏后再按鼠标位置更新一次，避免启动时指针已在截图内但工具栏仍隐藏。
        updateToolbarVisibilityAtCurrentMouse()
        startPassthroughTimer()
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
            || canvas.imageRect.contains(point)
            || (!toolbar.isHidden && toolbar.frame.contains(point))
            || (textFieldZone?.contains(point) ?? false)
        let shouldIgnore = !interactive
        if window.ignoresMouseEvents != shouldIgnore {
            window.ignoresMouseEvents = shouldIgnore
            if shouldIgnore {
                canvas.clearHover()
            }
        }
    }

    // MARK: - 工具条

    private func buildToolbar() {
        toolbar.wantsLayer = true
        toolbar.layer?.backgroundColor = NSColor.controlBackgroundColor.cgColor
        toolbar.layer?.cornerRadius = 13
        toolbar.layer?.masksToBounds = false
        toolbar.layer?.borderWidth = 1
        toolbar.layer?.borderColor = NSColor.separatorColor.withAlphaComponent(0.7).cgColor
        toolbar.layer?.shadowColor = NSColor.black.cgColor
        toolbar.layer?.shadowOpacity = 0.28
        toolbar.layer?.shadowRadius = 14
        toolbar.layer?.shadowOffset = CGSize(width: 0, height: -4)

        func smallLabel(_ text: String) -> NSTextField {
            let label = NSTextField(labelWithString: text)
            label.font = .systemFont(ofSize: 10)
            label.textColor = .secondaryLabelColor
            label.translatesAutoresizingMaskIntoConstraints = false
            return label
        }

        // 第一行：只放工具与全局动作。
        stack.orientation = .horizontal
        stack.alignment = .centerY
        stack.spacing = 4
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
            tooltip: "识别文字并复制",
            action: #selector(recognizeText)
        )
        ocrButton = ocr
        stack.addArrangedSubview(ocr)

        stack.addArrangedSubview(separator())

        let undo = iconButton(icon: .undo, tooltip: "撤销 ⌘Z", action: #selector(undoAction))
        let redo = iconButton(icon: .redo, tooltip: "重做 ⇧⌘Z", action: #selector(redoAction))
        undoButton = undo
        redoButton = redo
        stack.addArrangedSubview(undo)
        stack.addArrangedSubview(redo)

        stack.addArrangedSubview(separator())

        stack.addArrangedSubview(iconButton(
            icon: .save,
            tooltip: "保存 PNG（⌘S）",
            action: #selector(saveAction)
        ))
        stack.addArrangedSubview(iconButton(
            icon: .copy,
            tooltip: "复制并关闭（↩ / ⌘C）",
            action: #selector(copyAndClose)
        ))
        let closeButton = iconButton(icon: .close, tooltip: "取消（Esc）", action: #selector(cancelAction))
        closeButton.contentTintColor = .systemRed
        closeButtonRef = closeButton
        stack.addArrangedSubview(closeButton)

        // 第二行：当前工具/选中标注对应的参数，没用到时整行收起。
        optionsRow.orientation = .horizontal
        optionsRow.alignment = .centerY
        optionsRow.spacing = 8
        optionsRow.edgeInsets = NSEdgeInsets(top: 0, left: 10, bottom: 6, right: 10)
        optionsRow.isHidden = true
        // 固定参数行高度：不同控件（滑杆/段控/下拉）内在高度略有差异，
        // 不固定的话切换工具会让工具条在 68–71pt 之间轻微跳动。
        optionsRow.heightAnchor.constraint(equalToConstant: 22).isActive = true

        widthGroup.orientation = .horizontal
        widthGroup.alignment = .centerY
        widthGroup.spacing = 5
        widthGroup.addArrangedSubview(smallLabel("粗细"))
        let slider = NSSlider(value: 4, minValue: 1, maxValue: 16, target: self, action: #selector(changeWidth(_:)))
        slider.controlSize = .small
        slider.toolTip = "线条粗细（选中标注后滚轮也可调节）"
        slider.translatesAutoresizingMaskIntoConstraints = false
        slider.widthAnchor.constraint(equalToConstant: 64).isActive = true
        widthSlider = slider
        widthGroup.addArrangedSubview(slider)
        optionsRow.addArrangedSubview(widthGroup)

        colorGroup.orientation = .horizontal
        colorGroup.alignment = .centerY
        colorGroup.spacing = 4
        for (index, color) in palette.enumerated() {
            let button = colorButton(color: color, tag: index)
            colorButtons.append(button)
            colorGroup.addArrangedSubview(button)
        }
        optionsRow.addArrangedSubview(colorGroup)

        let stylePopup = NSPopUpButton()
        stylePopup.controlSize = .small
        stylePopup.font = .systemFont(ofSize: 11)
        stylePopup.addItems(withTitles: textStyleTitles)
        stylePopup.target = self
        stylePopup.action = #selector(changeTextStyle(_:))
        stylePopup.toolTip = "文字效果：常规带阴影、描边为细黑边、填充带圆角底色（选中文字时修改当前文字）"
        stylePopup.setAccessibilityLabel("文字样式")
        stylePopup.translatesAutoresizingMaskIntoConstraints = false
        stylePopup.widthAnchor.constraint(equalToConstant: 104).isActive = true
        textStylePopup = stylePopup
        optionsRow.addArrangedSubview(stylePopup)

        fontGroup.orientation = .horizontal
        fontGroup.alignment = .centerY
        fontGroup.spacing = 4
        fontGroup.addArrangedSubview(smallLabel("字号"))
        let sizeField = NSTextField()
        sizeField.controlSize = .small
        sizeField.font = .monospacedDigitSystemFont(ofSize: 11, weight: .regular)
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
        sizeField.toolTip = "文字字号（图像像素 px），可直接输入，回车生效"
        sizeField.setAccessibilityLabel("文字字号（像素）")
        sizeField.translatesAutoresizingMaskIntoConstraints = false
        sizeField.widthAnchor.constraint(equalToConstant: 44).isActive = true
        fontSizeField = sizeField
        fontGroup.addArrangedSubview(sizeField)
        fontGroup.addArrangedSubview(smallLabel("px"))
        optionsRow.addArrangedSubview(fontGroup)

        mosaicGroup.orientation = .horizontal
        mosaicGroup.alignment = .centerY
        mosaicGroup.spacing = 6
        let mosaicMode = NSSegmentedControl(
            labels: ["马赛克", "高斯模糊"],
            trackingMode: .selectOne,
            target: self,
            action: #selector(changeMosaicStyle(_:))
        )
        mosaicMode.controlSize = .small
        mosaicMode.selectedSegment = 0
        mosaicMode.toolTip = "马赛克或高斯模糊"
        mosaicMode.translatesAutoresizingMaskIntoConstraints = false
        mosaicMode.widthAnchor.constraint(equalToConstant: 112).isActive = true
        mosaicModeControl = mosaicMode
        mosaicGroup.addArrangedSubview(mosaicMode)
        mosaicGroup.addArrangedSubview(smallLabel("密度"))
        let density = NSSlider(value: 0.4, minValue: 0.05, maxValue: 1, target: self, action: #selector(changeMosaicDensity(_:)))
        density.controlSize = .small
        density.toolTip = "马赛克密度/模糊强度（选中后滚轮也可调节）"
        density.translatesAutoresizingMaskIntoConstraints = false
        density.widthAnchor.constraint(equalToConstant: 78).isActive = true
        mosaicDensitySlider = density
        mosaicGroup.addArrangedSubview(density)
        optionsRow.addArrangedSubview(mosaicGroup)

        toolbarStack.orientation = .vertical
        toolbarStack.alignment = .leading
        toolbarStack.spacing = 0
        toolbarStack.translatesAutoresizingMaskIntoConstraints = false
        toolbarStack.addArrangedSubview(stack)
        toolbarStack.addArrangedSubview(optionsRow)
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
            !optionsRow.isHidden,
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
        (stack.fittingSize.height, optionsRow.fittingSize.height, optionsRow.isHidden)
    }

    /// 开发期诊断：撤销/重做是否可用，用于核对图标黑/灰。
    func historyAvailability() -> (undo: Bool, redo: Bool) {
        (!undoStack.isEmpty, !redoStack.isEmpty)
    }

    /// 开发期诊断：触发一次撤销，等价于点按钮。
    func undoForDiagnostics() { undoAction() }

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
        result["close"] = name(closeButtonRef?.contentTintColor)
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
        finishTextEditing(commit: true)
        canvas.tool = tool
        canvas.selectedIndex = nil
        updateToolButtons()
        updateToolOptions()
    }

    private func iconButton(
        icon: TablerIcon,
        tooltip: String,
        tag: Int = 0,
        action: Selector
    ) -> NSButton {
        let button = NSButton()
        if let image = icon.image() {
            button.image = image
            button.imagePosition = .imageOnly
        } else {
            // 矢量解析失败时退回文字，避免出现空按钮。
            button.title = tooltip
        }
        // 图标配色规则：默认一律黑色；只有关闭是红色，撤销/重做按可用性黑/灰。
        button.contentTintColor = .labelColor
        button.isBordered = false
        button.bezelStyle = .regularSquare
        button.target = self
        button.action = action
        button.tag = tag
        button.toolTip = tooltip
        button.wantsLayer = true
        button.layer?.cornerRadius = 6
        button.translatesAutoresizingMaskIntoConstraints = false
        button.widthAnchor.constraint(equalToConstant: 30).isActive = true
        button.heightAnchor.constraint(equalToConstant: 30).isActive = true
        return button
    }

    private func colorButton(color: NSColor, tag: Int) -> NSButton {
        let button = NSButton()
        button.title = ""
        button.isBordered = false
        button.target = self
        button.action = #selector(selectColor(_:))
        button.tag = tag
        button.toolTip = "颜色"
        button.wantsLayer = true
        button.layer?.backgroundColor = color.cgColor
        button.layer?.cornerRadius = 8
        button.layer?.borderWidth = 1
        button.layer?.borderColor = NSColor.separatorColor.withAlphaComponent(0.5).cgColor
        button.translatesAutoresizingMaskIntoConstraints = false
        button.widthAnchor.constraint(equalToConstant: 16).isActive = true
        button.heightAnchor.constraint(equalToConstant: 16).isActive = true
        return button
    }

    private func separator() -> NSView {
        let view = NSView()
        view.wantsLayer = true
        view.layer?.backgroundColor = NSColor.separatorColor.withAlphaComponent(0.7).cgColor
        view.translatesAutoresizingMaskIntoConstraints = false
        view.widthAnchor.constraint(equalToConstant: 1).isActive = true
        view.heightAnchor.constraint(equalToConstant: 22).isActive = true
        return view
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
        optionsRow.isHidden = !(showStroke || showText || showMosaic)

        widthSlider?.doubleValue = Double(selected?.lineWidth ?? canvas.lineWidth)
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
    }

    private func resizeToolbar() {
        toolbarStack.layoutSubtreeIfNeeded()
        let width = max(320, ceil(stack.fittingSize.width))
        let height = max(52, ceil(toolbarStack.fittingSize.height))
        let size = CGSize(width: width, height: height)
        guard toolbar.frame.size != size else { return }
        toolbar.frame.size = size
        layoutToolbar()
    }

    private func layoutToolbar() {
        canvas.layoutSubtreeIfNeeded()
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

    private func updateToolbarVisibility(for event: NSEvent) {
        guard let window, event.window === window else { return }
        let point = canvas.convert(event.locationInWindow, from: nil)
        updateToolbarVisibility(at: point)
    }

    private func updateToolbarVisibilityAtCurrentMouse() {
        guard let window else { return }
        let windowPoint = window.convertPoint(fromScreen: NSEvent.mouseLocation)
        updateToolbarVisibility(at: canvas.convert(windowPoint, from: nil))
    }

    private func updateToolbarVisibility(at point: CGPoint) {
        // 只有图片能唤出工具条。显示后允许穿过 12pt 间隙，但不拦截间隙里的点击。
        let image = canvas.imageRect
        let bar = toolbar.frame
        let bridge = image.insetBy(dx: 0, dy: -12).intersection(bar.insetBy(dx: 0, dy: -12))
        let keepVisible = !toolbar.isHidden && (bar.contains(point) || bridge.contains(point))
        setToolbarVisible(image.contains(point) || keepVisible)
    }

    var toolbarForDiagnostics: NSView { toolbar }

    private func setToolbarVisible(_ visible: Bool) {
        let shouldShow = visible || textField != nil
        if toolbar.isHidden == shouldShow {
            toolbar.isHidden = !shouldShow
        }
    }

    // MARK: - 工具栏动作

    @objc private func selectTool(_ sender: NSButton) {
        guard sender.tag >= 0, sender.tag < toolOrder.count else { return }
        finishTextEditing(commit: true)
        canvas.tool = toolOrder[sender.tag]
        canvas.selectedIndex = nil
        updateToolButtons()
        updateToolOptions()
        window?.makeFirstResponder(canvas)
    }

    @objc private func selectColor(_ sender: NSButton) {
        guard sender.tag >= 0, sender.tag < palette.count else { return }
        selectedColorIndex = sender.tag
        canvas.color = palette[sender.tag]
        if let index = canvas.selectedIndex, annotations.indices.contains(index) {
            pushUndoSnapshot()
            annotations[index].color = palette[sender.tag]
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
            button.layer?.backgroundColor = active
                ? NSColor.controlAccentColor.withAlphaComponent(0.16).cgColor
                : NSColor.clear.cgColor
        }
    }

    private func updateColorButtons() {
        for (index, button) in colorButtons.enumerated() {
            button.layer?.borderWidth = index == selectedColorIndex ? 2 : 1
            button.layer?.borderColor = index == selectedColorIndex
                ? NSColor.controlAccentColor.cgColor
                : NSColor.separatorColor.withAlphaComponent(0.5).cgColor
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
        canvas.selectedIndex = annotations.count - 1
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
        field.placeholderString = "输入文字"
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

    @objc private func copyAndClose() {
        finishTextEditing(commit: true)
        guard let final = renderedImage() else {
            NSSound.beep()
            return
        }
        ImageExporter.copyToPasteboard(final, pointSize: capturePointSize)
        close()
    }

    @objc private func saveAction() {
        finishTextEditing(commit: true)
        guard let final = renderedImage() else {
            NSSound.beep()
            return
        }

        let format = Prefs.saveFormat
        let panel = NSSavePanel()
        panel.allowedContentTypes = [format.contentType]
        panel.nameFieldStringValue = ImageExporter.defaultFileName(format: format)
        panel.canCreateDirectories = true
        panel.directoryURL = Prefs.effectiveSaveDirectory

        // 浮层是 screenSaver 级别，会盖住保存面板；先收起，取消后再恢复。
        window?.orderOut(nil)
        NSApp.activate(ignoringOtherApps: true)

        let response = panel.runModal()
        guard response == .OK, let url = panel.url else {
            restoreWindow()
            return
        }

        do {
            try ImageExporter.save(
                final,
                to: url,
                format: format,
                targetPointSize: Prefs.retinaDownscale ? capturePointSize : nil
            )
            Prefs.saveDirectory = url.deletingLastPathComponent()
            close()
        } catch {
            let alert = NSAlert()
            alert.messageText = "保存失败"
            alert.informativeText = error.localizedDescription
            alert.runModal()
            restoreWindow()
        }
    }

    @objc private func cancelAction() {
        close()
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
        // 窗口真正上屏后再按鼠标位置更新一次，避免启动时指针已在截图内但工具栏仍隐藏。
        updateToolbarVisibilityAtCurrentMouse()
        updateMousePassthrough()
    }

    // MARK: - 键盘

    // MARK: - 文字识别

    @objc private func recognizeText() {
        guard !isRecognizing else { return }
        isRecognizing = true
        ocrButton?.isEnabled = false
        ocrButton?.contentTintColor = .tertiaryLabelColor
        showStatus("正在识别文字…")

        let image = self.image
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let text = TextRecognizer.recognize(image)
            DispatchQueue.main.async {
                guard let self else { return }
                self.isRecognizing = false
                self.ocrButton?.isEnabled = true
                self.ocrButton?.contentTintColor = .labelColor

                guard !text.isEmpty else {
                    NSSound.beep()
                    self.showStatus("未识别到文字")
                    return
                }

                let pasteboard = NSPasteboard.general
                pasteboard.clearContents()
                pasteboard.setString(text, forType: .string)
                let lineCount = text.split(separator: "\n").count
                self.showStatus("已识别 \(lineCount) 行，文字已复制")
            }
        }
    }

    private func showStatus(_ text: String) {
        let token = UUID()
        statusToken = token
        canvas.statusMessage = text
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.4) { [weak self] in
            guard let self, self.statusToken == token else { return }
            self.canvas.statusMessage = nil
        }
    }

    private func handleEscape() {
        // Esc 永远取消当前截图；如果正在输入文字，先丢弃未提交文字。
        if textField != nil {
            finishTextEditing(commit: false)
        }
        close()
    }

    private func handleKey(_ event: NSEvent) -> Bool {
        if event.keyCode == 53 {
            handleEscape()
            return true
        }

        // 正在输入文字时，把按键留给文本编辑器（包括 Tab 切换焦点）。
        if let responder = window?.firstResponder, responder is NSTextView {
            return false
        }

        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        if event.keyCode == 48,
           !flags.contains(.command),
           !flags.contains(.control),
           !flags.contains(.option),
           !flags.contains(.shift) {
            toggleLineArrow()
            return true
        }

        if event.keyCode == 36 || event.keyCode == 76 {
            copyAndClose()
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
            copyAndClose()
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
        if let mouseMonitor {
            NSEvent.removeMonitor(mouseMonitor)
            self.mouseMonitor = nil
        }
        if let keyMonitor {
            NSEvent.removeMonitor(keyMonitor)
            self.keyMonitor = nil
        }
        if let rightClickMonitor {
            NSEvent.removeMonitor(rightClickMonitor)
            self.rightClickMonitor = nil
        }
        stopPassthroughTimer()
        onClose?()
        onClose = nil
    }

    func windowDidResize(_ notification: Notification) {
        layoutToolbar()
    }
}
