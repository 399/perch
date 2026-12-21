import AppKit
import QuartzCore

@MainActor
final class OnboardingWindowController: NSWindowController {
    private let pageCount = 5
    private var pageIndex = 0
    private var contentStack = NSView()
    private var progressDots: [NSView] = []
    private var languagePopup = NSPopUpButton()
    private var screenStatus = NSTextField(labelWithString: "")
    private var inputStatus = NSTextField(labelWithString: "")
    private var screenButton = NSButton(title: "前往授权", target: nil, action: nil)
    private var inputButton = NSButton(title: "去授权", target: nil, action: nil)
    private var nextButton = NSButton(title: "下一步", target: nil, action: nil)
    private var previousButton = NSButton(title: "上一步", target: nil, action: nil)
    private var timer: Timer?
    private var regionRecorder: HotKeyRecorderView?
    private var pinRecorder: HotKeyRecorderView?
    private var loginSwitch = NSSwitch()
    private var saveLocationLabel = NSTextField(labelWithString: "桌面（默认）")

    init() {
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 760, height: 520), styleMask: [.titled, .closable], backing: .buffered, defer: false)
        super.init(window: window)
        window.title = "Perch"
        window.isReleasedWhenClosed = false
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.backgroundColor = .clear
        window.isOpaque = false
        window.center()
        buildShell()
        showPage(0)
        startPermissionRefresh()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    deinit { timer?.invalidate() }

    private func buildShell() {
        guard let content = window?.contentView else { return }
        let effect = NSVisualEffectView()
        effect.material = .popover
        effect.blendingMode = .behindWindow
        effect.state = .active
        effect.wantsLayer = true
        effect.layer?.cornerRadius = 28
        effect.layer?.borderWidth = 1
        effect.layer?.borderColor = NSColor.white.withAlphaComponent(0.22).cgColor
        effect.translatesAutoresizingMaskIntoConstraints = false
        content.addSubview(effect)
        NSLayoutConstraint.activate([
            effect.topAnchor.constraint(equalTo: content.topAnchor), effect.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            effect.trailingAnchor.constraint(equalTo: content.trailingAnchor), effect.bottomAnchor.constraint(equalTo: content.bottomAnchor)
        ])

        let root = NSStackView()
        root.orientation = .vertical
        root.alignment = .centerX
        root.spacing = 0
        root.translatesAutoresizingMaskIntoConstraints = false
        effect.addSubview(root)
        NSLayoutConstraint.activate([
            root.topAnchor.constraint(equalTo: effect.topAnchor, constant: 48),
            root.leadingAnchor.constraint(equalTo: effect.leadingAnchor, constant: 58),
            root.trailingAnchor.constraint(equalTo: effect.trailingAnchor, constant: -58),
            root.bottomAnchor.constraint(equalTo: effect.bottomAnchor, constant: -26)
        ])

        let languageRow = NSStackView()
        languageRow.orientation = .horizontal
        languageRow.spacing = 8
        languageRow.alignment = .centerY
        languagePopup = NSPopUpButton()
        languagePopup.addItems(withTitles: AppLanguage.allCases.map(\.title))
        languagePopup.selectItem(at: AppLanguage.allCases.firstIndex(of: Prefs.language) ?? 0)
        languagePopup.target = self
        languagePopup.action = #selector(changeLanguage(_:))
        languageRow.addArrangedSubview(NSView())
        languageRow.addArrangedSubview(languagePopup)
        languageRow.arrangedSubviews[0].setContentHuggingPriority(.defaultLow, for: .horizontal)
        languageRow.widthAnchor.constraint(equalToConstant: 644).isActive = true
        root.addArrangedSubview(languageRow)
        root.setCustomSpacing(22, after: languageRow)

        contentStack.translatesAutoresizingMaskIntoConstraints = false
        contentStack.widthAnchor.constraint(equalToConstant: 644).isActive = true
        contentStack.heightAnchor.constraint(equalToConstant: 330).isActive = true
        root.addArrangedSubview(contentStack)
        root.setCustomSpacing(18, after: contentStack)

        let footer = NSView()
        footer.translatesAutoresizingMaskIntoConstraints = false
        footer.widthAnchor.constraint(equalToConstant: 644).isActive = true
        footer.heightAnchor.constraint(equalToConstant: 52).isActive = true
        root.addArrangedSubview(footer)

        previousButton.bezelStyle = .rounded
        previousButton.target = self
        previousButton.action = #selector(previous)
        previousButton.isHidden = true
        footer.addSubview(previousButton)
        previousButton.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([previousButton.leadingAnchor.constraint(equalTo: footer.leadingAnchor), previousButton.centerYAnchor.constraint(equalTo: footer.centerYAnchor)])

        let dots = NSStackView()
        dots.orientation = .horizontal
        dots.spacing = 9
        dots.translatesAutoresizingMaskIntoConstraints = false
        footer.addSubview(dots)
        NSLayoutConstraint.activate([dots.centerXAnchor.constraint(equalTo: footer.centerXAnchor), dots.centerYAnchor.constraint(equalTo: footer.centerYAnchor)])
        for _ in 0..<pageCount {
            let dot = NSView()
            dot.wantsLayer = true
            dot.layer?.cornerRadius = 4
            dot.layer?.backgroundColor = NSColor.systemGray.withAlphaComponent(0.25).cgColor
            dot.translatesAutoresizingMaskIntoConstraints = false
            dot.widthAnchor.constraint(equalToConstant: 8).isActive = true
            dot.heightAnchor.constraint(equalToConstant: 8).isActive = true
            dots.addArrangedSubview(dot)
            progressDots.append(dot)
        }

        nextButton.bezelStyle = .rounded
        nextButton.keyEquivalent = "\r"
        nextButton.target = self
        nextButton.action = #selector(nextPage)
        footer.addSubview(nextButton)
        nextButton.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([nextButton.trailingAnchor.constraint(equalTo: footer.trailingAnchor), nextButton.centerYAnchor.constraint(equalTo: footer.centerYAnchor), nextButton.widthAnchor.constraint(greaterThanOrEqualToConstant: 112), nextButton.heightAnchor.constraint(equalToConstant: 34)])
    }

    private func clearContent() {
        contentStack.subviews.forEach { $0.removeFromSuperview() }
    }

    private func showPage(_ index: Int) {
        pageIndex = index
        clearContent()
        switch index {
        case 0: buildWelcome()
        case 1: buildScreenPermission()
        case 2: buildShortcuts()
        case 3: buildPersonalization()
        default: buildFinished()
        }
        previousButton.isHidden = index == 0
        nextButton.title = index == pageCount - 1 ? "开始使用" : "下一步"
        nextButton.image = index == pageCount - 1 ? nil : NSImage(systemSymbolName: "arrow.right", accessibilityDescription: nil)
        nextButton.imagePosition = .imageRight
        for (i, dot) in progressDots.enumerated() {
            dot.layer?.backgroundColor = (i == index ? NSColor.systemBlue : NSColor.systemGray.withAlphaComponent(0.25)).cgColor
            dot.widthAnchor.constraint(equalToConstant: i == index ? 28 : 8).isActive = true
        }
        refreshPermissionState()
    }

    private func title(_ text: String, subtitle: String) -> NSStackView {
        let stack = NSStackView()
        stack.orientation = .vertical
        stack.alignment = .centerX
        stack.spacing = 10
        let heading = NSTextField(labelWithString: text)
        heading.font = .systemFont(ofSize: 28, weight: .semibold)
        heading.textColor = .labelColor
        let sub = NSTextField(wrappingLabelWithString: subtitle)
        sub.font = .systemFont(ofSize: 14)
        sub.textColor = .secondaryLabelColor
        sub.alignment = .center
        sub.maximumNumberOfLines = 2
        stack.addArrangedSubview(heading)
        stack.addArrangedSubview(sub)
        return stack
    }

    private func buildWelcome() {
        let stack = NSStackView()
        stack.orientation = .vertical
        stack.alignment = .centerX
        stack.spacing = 12
        let icon = NSImageView(image: NSApp.applicationIconImage ?? NSImage(named: NSImage.applicationIconName)!)
        icon.imageScaling = .scaleProportionallyUpOrDown
        icon.translatesAutoresizingMaskIntoConstraints = false
        icon.widthAnchor.constraint(equalToConstant: 68).isActive = true
        icon.heightAnchor.constraint(equalToConstant: 68).isActive = true
        stack.addArrangedSubview(icon)
        stack.addArrangedSubview(title("欢迎使用 PERCH", subtitle: "轻量化的原生 macOS 截图软件"))
        let features = [
            ("轻量", "原生 macOS 开发，极低内存占用"),
            ("截图", "快捷截图、快捷贴图以及快捷 OCR 识别"),
            ("标注", "十余种标注功能，支持二次编辑"),
            ("贴图", "任意图片或文本，随心贴放")
        ]
        let row = NSStackView()
        row.orientation = .horizontal
        row.distribution = .fillEqually
        row.spacing = 18
        for item in features {
            let name = NSTextField(labelWithString: item.0)
            name.font = .systemFont(ofSize: 15, weight: .semibold)
            let detail = NSTextField(wrappingLabelWithString: item.1)
            detail.font = .systemFont(ofSize: 12)
            detail.textColor = .secondaryLabelColor
            let cell = NSStackView(views: [name, detail])
            cell.orientation = .vertical
            cell.spacing = 5
            cell.alignment = .leading
            row.addArrangedSubview(cell)
        }
        row.translatesAutoresizingMaskIntoConstraints = false
        row.widthAnchor.constraint(equalToConstant: 620).isActive = true
        stack.addArrangedSubview(row)
        stack.frame = contentStack.bounds
        stack.autoresizingMask = [.width, .height]
        contentStack.addSubview(stack)
    }

    private func buildScreenPermission() {
        let stack = centeredStack(title("macOS 系统权限", subtitle: "Perch 的截图功能，需要“屏幕录制”权限"))
        screenStatus.font = .systemFont(ofSize: 14, weight: .medium)
        screenButton.target = self
        screenButton.action = #selector(openScreenPermission)
        let row = NSStackView(views: [screenStatus, screenButton])
        row.orientation = .horizontal
        row.spacing = 16
        stack.addArrangedSubview(row)
        contentStack.addSubview(stack)
        stack.frame = contentStack.bounds
        stack.autoresizingMask = [.width, .height]
    }

    private func buildShortcuts() {
        let stack = centeredStack(title("快捷键设置", subtitle: "先确认基础快捷键，Perch 才能随时响应截图、贴图和 OCR。"))
        let row = NSStackView()
        row.orientation = .horizontal
        row.alignment = .centerY
        row.spacing = 14
        let label = NSTextField(labelWithString: "区域截图")
        label.font = .systemFont(ofSize: 15, weight: .medium)
        regionRecorder = HotKeyRecorderView(combo: Prefs.regionHotKey)
        regionRecorder?.onChange = { combo in Prefs.regionHotKey = combo }
        regionRecorder?.onRecordingChanged = { _ in }
        row.addArrangedSubview(label)
        if let regionRecorder { row.addArrangedSubview(regionRecorder) }
        stack.addArrangedSubview(row)
        let inputRow = NSStackView(views: [inputStatus, inputButton])
        inputRow.orientation = .horizontal
        inputRow.spacing = 12
        inputButton.target = self
        inputButton.action = #selector(openInputPermission)
        stack.addArrangedSubview(inputRow)
        let hint = NSTextField(wrappingLabelWithString: "输入监控用于确认快捷键是否真正生效；未授权时仍可以先使用默认快捷键。")
        hint.font = .systemFont(ofSize: 12)
        hint.textColor = .secondaryLabelColor
        hint.alignment = .center
        stack.addArrangedSubview(hint)
        contentStack.addSubview(stack)
        stack.frame = contentStack.bounds
        stack.autoresizingMask = [.width, .height]
    }

    private func buildPersonalization() {
        let stack = centeredStack(title("个性化设置", subtitle: "让 Perch 更好用，后续也可以在设置中调整。"))
        loginSwitch = NSSwitch()
        loginSwitch.state = Prefs.launchAtLogin ? .on : .off
        loginSwitch.target = self
        loginSwitch.action = #selector(toggleLogin(_:))
        stack.addArrangedSubview(formRow("登录启动", loginSwitch))
        saveLocationLabel.font = .systemFont(ofSize: 13)
        let choose = NSButton(title: "选择位置", target: self, action: #selector(chooseSaveLocation))
        stack.addArrangedSubview(formRow("保存位置", NSStackView(views: [saveLocationLabel, choose])))
        let pinRow = formRow("快捷贴图", HotKeyRecorderView(combo: Prefs.pinHotKey))
        stack.addArrangedSubview(pinRow)
        contentStack.addSubview(stack)
        stack.frame = contentStack.bounds
        stack.autoresizingMask = [.width, .height]
    }

    private func buildFinished() {
        let stack = centeredStack(title("初始化完成", subtitle: "Perch 已准备好，开始把截图变成你的工作素材。"))
        let icon = NSImageView(image: NSApp.applicationIconImage ?? NSImage(named: NSImage.applicationIconName)!)
        icon.imageScaling = .scaleProportionallyUpOrDown
        icon.translatesAutoresizingMaskIntoConstraints = false
        icon.widthAnchor.constraint(equalToConstant: 84).isActive = true
        icon.heightAnchor.constraint(equalToConstant: 84).isActive = true
        stack.insertArrangedSubview(icon, at: 0)
        let emitter = CAEmitterLayer()
        emitter.emitterShape = .line
        emitter.emitterPosition = CGPoint(x: 322, y: 72)
        emitter.emitterSize = CGSize(width: 560, height: 2)
        emitter.birthRate = 1
        emitter.lifetime = 1.8
        emitter.emitterCells = [confettiCell(color: .systemBlue), confettiCell(color: .systemOrange), confettiCell(color: .systemGreen)]
        contentStack.wantsLayer = true
        contentStack.layer?.addSublayer(emitter)
        emitter.beginTime = CACurrentMediaTime()
        emitter.birthRate = 0
        emitter.setValue(14.0, forKeyPath: "emitterCells.birthRate")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { emitter.birthRate = 0 }
        contentStack.addSubview(stack)
        stack.frame = contentStack.bounds
        stack.autoresizingMask = [.width, .height]
    }

    private func confettiCell(color: NSColor) -> CAEmitterCell {
        let cell = CAEmitterCell()
        let image = NSImage(size: NSSize(width: 5, height: 9), flipped: false) { rect in color.setFill(); NSBezierPath(rect: rect).fill(); return true }
        cell.contents = image.cgImage(forProposedRect: nil, context: nil, hints: nil)
        cell.birthRate = 18
        cell.lifetime = 1.4
        cell.velocity = 90
        cell.velocityRange = 60
        cell.emissionLongitude = .pi / 2
        cell.emissionRange = .pi / 2
        cell.spin = 2
        cell.spinRange = 4
        cell.scale = 0.8
        return cell
    }

    private func centeredStack(_ header: NSStackView) -> NSStackView {
        let stack = NSStackView()
        stack.orientation = .vertical
        stack.alignment = .centerX
        stack.spacing = 24
        stack.addArrangedSubview(header)
        return stack
    }

    private func formRow(_ title: String, _ control: NSView) -> NSStackView {
        let label = NSTextField(labelWithString: title)
        label.font = .systemFont(ofSize: 14, weight: .medium)
        let row = NSStackView(views: [label, NSView(), control])
        row.orientation = .horizontal
        row.alignment = .centerY
        row.spacing = 12
        row.widthAnchor.constraint(equalToConstant: 420).isActive = true
        row.heightAnchor.constraint(equalToConstant: 42).isActive = true
        return row
    }

    private func startPermissionRefresh() {
        timer = Timer.scheduledTimer(withTimeInterval: 0.7, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.refreshPermissionState() }
        }
    }

    private func refreshPermissionState() {
        let screenGranted = ScreenPermission.isGranted
        let inputGranted = InputPermission.isGranted
        screenStatus.stringValue = screenGranted ? "屏幕录制：已授权" : "屏幕录制：未授权"
        screenStatus.textColor = screenGranted ? .systemGreen : .systemRed
        screenButton.isHidden = screenGranted
        inputStatus.stringValue = inputGranted ? "输入监控：已授权" : "输入监控：未授权"
        inputStatus.textColor = inputGranted ? .systemGreen : .systemRed
        inputButton.isHidden = inputGranted
        if pageIndex == 1 { nextButton.isEnabled = screenGranted }
    }

    @objc private func changeLanguage(_ sender: NSPopUpButton) {
        guard AppLanguage.allCases.indices.contains(sender.indexOfSelectedItem) else { return }
        Prefs.language = AppLanguage.allCases[sender.indexOfSelectedItem]
        Localization.notifyChanged()
        showPage(pageIndex)
    }

    @objc private func openScreenPermission() { ScreenPermission.openSystemSettings() }
    @objc private func openInputPermission() { InputPermission.openSystemSettings() }

    @objc private func previous() { showPage(max(0, pageIndex - 1)) }

    @objc private func nextPage() {
        if pageIndex == 1 && !ScreenPermission.isGranted { return }
        if pageIndex == 2 && !InputPermission.isGranted {
            let alert = NSAlert()
            alert.messageText = "输入监控尚未授权"
            alert.informativeText = "您未授权输入监控权限，无法确认按键生效。"
            alert.addButton(withTitle: "去授权")
            alert.addButton(withTitle: "没事，先跳过")
            alert.alertStyle = .informational
            let result = alert.runModal()
            if result == .alertFirstButtonReturn { InputPermission.openSystemSettings(); return }
        }
        if pageIndex < pageCount - 1 { showPage(pageIndex + 1) } else { finish() }
    }

    @objc private func toggleLogin(_ sender: NSSwitch) {
        do { try Prefs.setLaunchAtLogin(sender.state == .on) } catch { sender.state = Prefs.launchAtLogin ? .on : .off }
    }

    @objc private func chooseSaveLocation() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        if panel.runModal() == .OK, let url = panel.url {
            Prefs.saveDirectory = url
            saveLocationLabel.stringValue = (url.path as NSString).abbreviatingWithTildeInPath
        }
    }

    private func finish() {
        Prefs.didOnboard = true
        timer?.invalidate()
        timer = nil
        close()
    }
}
