import AppKit

private final class OnboardingWindow: NSWindow {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
    var onLocalShortcut: ((NSEvent) -> Bool)?

    override func keyDown(with event: NSEvent) {
        if onLocalShortcut?(event) != true { super.keyDown(with: event) }
    }
}

@MainActor
final class OnboardingWindowController: NSWindowController, NSWindowDelegate {
    enum Mode { case firstRun, replay }
    private let mode: Mode

    private enum Step: Int, CaseIterable {
        case welcome, screen, shortcuts, preferences, finished
    }

    private var step = Step.welcome
    private let celebrationCanvas = NSView()
    private let content = NSView()
    private let back = OnboardingActionButton(title: "", role: .secondary)
    private let next = OnboardingActionButton(title: "", role: .primary)
    private let language = NSPopUpButton()
    private let languageLabel = NSTextField(labelWithString: "")
    private let closeButton = OnboardingIconButton(frame: .zero)
    private var dots: [(NSView, NSLayoutConstraint)] = []
    private var permissionTimer: Timer?
    private var waitingForScreen = false
    private var screenGranted = ScreenPermission.isGranted
    private var inputGranted = InputPermission.isGranted
    private let shortcuts: ShortcutController
    private var recorder: HotKeyRecorderView?
    private var shortcutStatus: NSTextField?
    private weak var loginSwitch: SettingsSwitch?
    private var pathLabel: NSTextField?
    private var confetti: CALayer?
    var onClose: (() -> Void)?

    init(shortcuts: ShortcutController, mode: Mode) {
        self.mode = mode
        self.shortcuts = shortcuts
        let frame = NSRect(x: 0, y: 0, width: 760, height: 520)
        let window = OnboardingWindow(contentRect: frame, styleMask: [.borderless, .closable], backing: .buffered, defer: false)
        super.init(window: window)
        window.title = Product.name
        window.isReleasedWhenClosed = false
        window.isMovableByWindowBackground = true
        window.backgroundColor = .clear
        window.isOpaque = false
        window.hasShadow = true
        window.center()
        window.delegate = self
        window.onLocalShortcut = { [weak self] event in
            guard let self, !self.shortcuts.isRecording, let recorder = self.recorder,
                  KeyCombo.from(event: event) == recorder.combo else { return false }
            // 本窗口收到普通按键不能证明全局注册生效。
            self.shortcutStatus?.stringValue = L("key.local", recorder.combo.display)
            return true
        }
        buildShell(in: window)
        NotificationCenter.default.addObserver(self, selector: #selector(reloadLanguage), name: Localization.didChange, object: nil)
        if mode == .firstRun {
            step = Step(rawValue: Prefs.onboardingStep) ?? .welcome
            if step.rawValue > Step.shortcuts.rawValue && !Prefs.regionHotKey.isValid { step = .shortcuts }
            if step.rawValue > Step.screen.rawValue && !screenGranted { step = .screen }
        }
        reloadLanguage()
        permissionTimer = Timer.scheduledTimer(withTimeInterval: 0.65, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.refreshPermissions() }
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    private func buildShell(in window: NSWindow) {
        let effect = NSVisualEffectView()
        effect.material = .popover
        effect.blendingMode = .behindWindow
        effect.state = .active
        effect.wantsLayer = true
        effect.layer?.cornerRadius = 26
        effect.layer?.masksToBounds = true
        window.contentView = effect

        // 独立画布在磨砂层之上、文字和按钮之下，覆盖整个窗口而非中间内容区。
        celebrationCanvas.frame = effect.bounds
        celebrationCanvas.autoresizingMask = [.width, .height]
        celebrationCanvas.wantsLayer = true
        effect.addSubview(celebrationCanvas)

        closeButton.image = TablerIcon.close.image(pointSize: 15)
        closeButton.contentTintColor = .systemRed
        closeButton.target = self
        closeButton.action = #selector(dismiss)
        languageLabel.textColor = .secondaryLabelColor
        language.target = self
        language.action = #selector(changeLanguage)
        let languages = NSStackView(views: [languageLabel, language])
        languages.alignment = .centerY
        back.target = self
        back.action = #selector(previous)
        next.target = self
        next.action = #selector(advance)
        next.keyEquivalent = "\r"
        let progress = NSStackView()
        progress.spacing = 8
        progress.alignment = .centerY
        for _ in Step.allCases {
            let dot = NSView()
            dot.wantsLayer = true
            dot.layer?.cornerRadius = 4
            let width = dot.widthAnchor.constraint(equalToConstant: 8)
            NSLayoutConstraint.activate([width, dot.heightAnchor.constraint(equalToConstant: 8)])
            progress.addArrangedSubview(dot)
            dots.append((dot, width))
        }
        for view in [closeButton, languages, content, back, next, progress] {
            view.translatesAutoresizingMaskIntoConstraints = false
            effect.addSubview(view)
        }
        NSLayoutConstraint.activate([
            closeButton.leadingAnchor.constraint(equalTo: effect.leadingAnchor, constant: 18),
            closeButton.topAnchor.constraint(equalTo: effect.topAnchor, constant: 16),
            closeButton.widthAnchor.constraint(equalToConstant: 26),
            closeButton.heightAnchor.constraint(equalToConstant: 26),
            languages.trailingAnchor.constraint(equalTo: effect.trailingAnchor, constant: -26),
            languages.centerYAnchor.constraint(equalTo: closeButton.centerYAnchor),
            content.leadingAnchor.constraint(equalTo: effect.leadingAnchor, constant: 44),
            content.trailingAnchor.constraint(equalTo: effect.trailingAnchor, constant: -44),
            content.topAnchor.constraint(equalTo: effect.topAnchor, constant: 58),
            content.bottomAnchor.constraint(equalTo: effect.bottomAnchor, constant: -90),
            back.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            back.bottomAnchor.constraint(equalTo: effect.bottomAnchor, constant: -32),
            next.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            next.centerYAnchor.constraint(equalTo: back.centerYAnchor),
            progress.centerXAnchor.constraint(equalTo: content.centerXAnchor),
            progress.centerYAnchor.constraint(equalTo: next.centerYAnchor)
        ])
    }

    @objc private func reloadLanguage() {
        language.removeAllItems()
        language.addItems(withTitles: AppLanguage.allCases.map(\.title))
        language.selectItem(at: AppLanguage.allCases.firstIndex(of: Prefs.language)!)
        languageLabel.stringValue = L("language")
        closeButton.toolTip = L("intro.close")
        back.title = L("intro.back")
        show(step)
    }

    @objc private func changeLanguage() {
        Localization.select(AppLanguage.allCases[language.indexOfSelectedItem])
    }

    private func show(_ destination: Step) {
        PermissionGuide.dismiss()
        recorder?.cancelRecording()
        recorder = nil
        shortcutStatus = nil
        confetti?.removeFromSuperlayer()
        confetti = nil
        content.subviews.forEach { $0.removeFromSuperview() }
        step = destination
        if mode == .firstRun, Prefs.onboardingStep != step.rawValue { Prefs.onboardingStep = step.rawValue }
        language.isHidden = step != .welcome
        languageLabel.isHidden = step != .welcome
        back.isHidden = step == .welcome
        next.isEnabled = true
        next.title = step == .finished ? L(mode == .replay ? "intro.done" : "intro.start") : L("intro.next")
        for (index, dot) in dots.enumerated() {
            let active = index == step.rawValue
            dot.1.constant = active ? 26 : 8
            dot.0.layer?.backgroundColor = (active ? NSColor.systemBlue : NSColor.quaternaryLabelColor).cgColor
        }
        if mode == .firstRun {
            if let slot = testSlot { shortcuts.activate(only: slot) }
            else { shortcuts.suspend() }
        }
        switch step {
        case .welcome: welcome()
        case .screen: permission()
        case .shortcuts: shortcutPage()
        case .preferences: preferences()
        case .finished: finished()
        }
        window?.contentView?.layoutSubtreeIfNeeded()
        if step == .finished { confetti = Celebration.play(in: celebrationCanvas) }
    }

    private func label(_ text: String, size: CGFloat = 13, weight: NSFont.Weight = .regular,
                       color: NSColor = .labelColor) -> NSTextField {
        let view = NSTextField(labelWithString: text)
        view.font = .systemFont(ofSize: size, weight: weight)
        view.textColor = color
        view.alignment = .center
        return view
    }

    // 固定每一组的顶部基线，避免把窗口多余的高度分给多行文本。
    private func place(_ view: NSView, top: CGFloat) {
        view.translatesAutoresizingMaskIntoConstraints = false
        content.addSubview(view)
        NSLayoutConstraint.activate([
            view.centerXAnchor.constraint(equalTo: content.centerXAnchor),
            view.topAnchor.constraint(equalTo: content.topAnchor, constant: top),
            view.widthAnchor.constraint(lessThanOrEqualTo: content.widthAnchor)
        ])
    }

    private func heading(_ title: String, _ subtitle: String, top: CGFloat = 28) {
        place(label(title, size: 28, weight: .semibold), top: top)
        place(label(subtitle, size: 14, color: .secondaryLabelColor), top: top + 46)
    }

    private func logo(top: CGFloat) {
        let icon = NSImageView(image: NSApp.applicationIconImage)
        icon.imageScaling = .scaleProportionallyUpOrDown
        icon.widthAnchor.constraint(equalToConstant: 82).isActive = true
        icon.heightAnchor.constraint(equalToConstant: 82).isActive = true
        place(icon, top: top)
    }

    private func welcome() {
        logo(top: 5)
        heading(L("intro.welcome"), L("intro.subtitle"), top: 97)
        let features: [(TablerIcon, String, String)] = [
            (.appIcon, L("intro.capture"), L("intro.capture.detail")),
            (.pen, L("intro.annotate"), L("intro.annotate.detail")),
            (.pin, L("intro.pin"), L("intro.pin.detail")),
            (.ocr, L("intro.ocr"), L("intro.ocr.detail"))
        ]
        let row = NSStackView()
        row.spacing = 12
        row.alignment = .top
        for (icon, title, detail) in features {
            let image = NSImageView(image: icon.image(pointSize: 27)!)
            image.contentTintColor = .labelColor
            let description = label(detail, size: 12, color: .secondaryLabelColor)
            description.cell?.wraps = true
            description.maximumNumberOfLines = 3
            description.preferredMaxLayoutWidth = 150
            description.widthAnchor.constraint(equalToConstant: 150).isActive = true
            let cell = NSStackView(views: [image, label(title, size: 15, weight: .semibold), description])
            cell.orientation = .vertical
            cell.alignment = .centerX
            cell.spacing = 7
            cell.setCustomSpacing(12, after: image)
            row.addArrangedSubview(cell)
        }
        place(row, top: 227)
    }

    private func button(_ title: String, _ action: Selector) -> NSButton {
        let button = OnboardingActionButton(title: title, role: .secondary)
        button.target = self
        button.action = action
        return button
    }

    private func permission() {
        heading(L("intro.permissions"), L("intro.screen.detail"))
        let status = label(screenGranted ? L("intro.granted") : L("intro.required"), size: 16, weight: .medium)
        status.textColor = screenGranted ? .systemGreen : .labelColor
        place(status, top: 163)
        if !screenGranted {
            place(label(L("intro.screen.instructions"), color: .secondaryLabelColor), top: 201)
            if mode == .replay {
                place(button(L("open.settings"), #selector(openScreen)), top: 249)
            } else {
                next.title = L("open.settings")
            }
            if waitingForScreen && mode == .firstRun {
                place(button(L("intro.restart"), #selector(restart)), top: 249)
            }
        }
    }

    private func shortcutPage() {
        heading(L("intro.shortcuts"), L("intro.try"))
        place(formRow(L("region"), makeRecorder(.region)), top: 126)
        let status = label("", color: .secondaryLabelColor)
        shortcutStatus = status
        place(status, top: 185)
        let hint = label(inputGranted ? L("input.granted") : L("input.optional"), size: 14, weight: .medium)
        place(hint, top: 244)
        place(label(L("input.explain"), size: 12, color: .secondaryLabelColor), top: 270)
        if !inputGranted { place(button(L("open.settings"), #selector(openInput)), top: 302) }
        updateStatus()
    }

    private func makeRecorder(_ slot: HotKeySlot) -> HotKeyRecorderView {
        let view = shortcuts.recorder(for: slot)
        recorder = view
        return view
    }

    private var testSlot: HotKeySlot? {
        switch step {
        case .shortcuts: return .region
        case .preferences: return .pin
        default: return nil
        }
    }

    func isTesting(_ slot: HotKeySlot) -> Bool {
        window?.isKeyWindow == true && testSlot == slot
    }

    func updateStatus() {
        guard let slot = testSlot else { return }
        let state = shortcuts.states[slot]
        recorder?.setStatus(state)
        let required = mode == .firstRun && slot == .region && !slot.combo.isValid
        let blocked = required || state?.isConflict == true
        next.isEnabled = (mode == .replay || !blocked) && !shortcuts.isRecording
        shortcutStatus?.stringValue = required ? L("intro.setKey") : state?.title ?? ""
        shortcutStatus?.textColor = blocked ? .systemRed : state == .verified ? .systemGreen : .secondaryLabelColor
        if shortcuts.isRecording {
            shortcutStatus?.stringValue = L("key.cancel")
            shortcutStatus?.textColor = .secondaryLabelColor
        } else if slot == .region, state == .verified {
            shortcutStatus?.stringValue = L("intro.detected", slot.combo.display)
        }
    }

    private func preferences() {
        heading(L("intro.preferences"), L("intro.preferences.detail"))
        let login = SettingsSwitch()
        loginSwitch = login
        login.setOn(Prefs.launchAtLogin, animated: false)
        login.setAccessibilityLabel(L("login.a11y"))
        login.target = self
        login.action = #selector(toggleLogin)
        place(formRow(L("login"), login), top: 121)
        let path = label(Prefs.saveLocationTitle, color: .secondaryLabelColor)
        path.lineBreakMode = .byTruncatingMiddle
        path.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        path.widthAnchor.constraint(lessThanOrEqualToConstant: 214).isActive = true
        path.toolTip = Prefs.effectiveSaveDirectory.path
        pathLabel = path
        let choose = button(L("intro.choose"), #selector(chooseSaveLocation))
        choose.setContentCompressionResistancePriority(.required, for: .horizontal)
        let controls = NSStackView(views: [path, choose])
        controls.alignment = .centerY
        controls.spacing = 12
        place(formRow(L("location"), controls), top: 187)
        place(formRow(L("pin"), makeRecorder(.pin)), top: 253)
        let status = label("", size: 12, color: .secondaryLabelColor)
        shortcutStatus = status
        place(status, top: 309)
        updateStatus()
    }

    private func formRow(_ title: String, _ control: NSView) -> NSStackView {
        let spacer = NSView()
        spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)
        let row = NSStackView(views: [label(title, size: 14, weight: .medium), spacer, control])
        row.alignment = .centerY
        row.spacing = 12
        row.widthAnchor.constraint(equalToConstant: 464).isActive = true
        row.heightAnchor.constraint(equalToConstant: 44).isActive = true
        return row
    }

    private func finished() {
        logo(top: 73)
        let combo = Prefs.regionHotKey
        let usable = combo.isValid && shortcuts.states[.region]?.isConflict != true && screenGranted
        let detail = usable ? L(mode == .replay ? "intro.again" : "intro.first", combo.display) : L("intro.review")
        heading(L("intro.ready"), detail, top: 179)
    }

    private func refreshPermissions() {
        let screen = ScreenPermission.isGranted
        let input = InputPermission.isGranted
        let changed = screen != screenGranted || input != inputGranted
        guard changed else { return }
        screenGranted = screen
        inputGranted = input
        if step == .screen || (mode == .firstRun && !screen && step.rawValue > Step.screen.rawValue) {
            waitingForScreen = false
            show(.screen)
        } else if step == .shortcuts {
            show(.shortcuts)
        } else if step == .preferences {
            shortcuts.updateMonitoring()
        }
    }

    func windowDidResignKey(_ notification: Notification) {
        if mode == .firstRun && step == .screen && waitingForScreen {
            next.title = L("intro.wait")
            next.isEnabled = false
        }
    }

    func windowDidBecomeKey(_ notification: Notification) {
        refreshPermissions()
        if mode == .firstRun && step == .screen && !screenGranted {
            next.title = L("open.settings")
            next.isEnabled = true
        }
    }

    @objc private func openInput() { PermissionGuide.present(.input) }
    @objc private func openScreen() { PermissionGuide.present(.screen) }

    @objc private func restart() {
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.createsNewApplicationInstance = true
        NSWorkspace.shared.openApplication(at: Bundle.main.bundleURL, configuration: configuration) { _, error in
            DispatchQueue.main.async {
                if let error { NSAlert(error: error).runModal() }
                else { NSApp.terminate(nil) }
            }
        }
    }

    @objc private func previous() {
        if let previous = Step(rawValue: step.rawValue - 1) { show(previous) }
    }

    @objc private func advance() {
        guard next.isEnabled, !shortcuts.isRecording else { return }
        if mode == .firstRun && step == .screen && !ScreenPermission.isGranted {
            waitingForScreen = true
            show(.screen)
            openScreen()
            return
        }
        if let following = Step(rawValue: step.rawValue + 1) {
            show(following)
        } else {
            if mode == .firstRun {
                Prefs.didOnboard = true
                Prefs.onboardingStep = 0
            }
            close()
        }
    }

    func refreshLoginState() {
        loginSwitch?.setOn(Prefs.launchAtLogin, animated: true)
    }

    @objc private func toggleLogin(_ sender: SettingsSwitch) {
        SettingsActions.setLaunchAtLogin(sender.isOn)
        sender.setOn(Prefs.launchAtLogin, animated: true)
    }

    @objc private func chooseSaveLocation() {
        if SettingsActions.chooseSaveDirectory() {
            pathLabel?.stringValue = Prefs.saveLocationTitle
            pathLabel?.toolTip = Prefs.effectiveSaveDirectory.path
        }
    }

    func exerciseReplayForDiagnostics(finish: Bool) -> Bool {
        guard mode == .replay, step == .welcome, !language.isHidden else { return false }
        next.performClick(nil)
        guard step == .screen else { return false }
        if finish {
            for expected in [Step.shortcuts, .preferences, .finished] {
                next.performClick(nil)
                guard step == expected else { return false }
            }
            guard next.title == L("intro.done") else { return false }
            next.performClick(nil)
        } else {
            closeButton.performClick(nil)
        }
        return true
    }

    @objc private func dismiss() { close() }

    func windowWillClose(_ notification: Notification) {
        permissionTimer?.invalidate()
        PermissionGuide.dismiss()
        recorder?.cancelRecording()
        confetti?.removeFromSuperlayer()
        onClose?()
        onClose = nil
    }
}
