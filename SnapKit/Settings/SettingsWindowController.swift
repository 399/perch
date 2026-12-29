import AppKit
import ServiceManagement

/// 设置页配色：参考 BoardUI——顶栏 #F7F7F7，内容区纯白，分组卡片 #F7F7F7。
/// 颜色统一以 NSApp.effectiveAppearance 取值，深浅色切换时由各视图自己刷新 layer。
enum SettingsTheme {
    /// 统一以应用当前外观取值，避免离屏渲染时动态提供器解析到不一致的外观。
    static var isDark: Bool {
        NSApp.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
    }

    static var headerBackground: NSColor {
        isDark
            ? NSColor(srgbRed: 0.16, green: 0.16, blue: 0.16, alpha: 1)
            : NSColor(srgbRed: 247.0 / 255.0, green: 247.0 / 255.0, blue: 247.0 / 255.0, alpha: 1)
    }

    static var contentBackground: NSColor {
        isDark
            ? NSColor(srgbRed: 28.0 / 255.0, green: 28.0 / 255.0, blue: 28.0 / 255.0, alpha: 1)
            : NSColor(srgbRed: 1, green: 1, blue: 1, alpha: 1)
    }

    static var cardBackground: NSColor {
        isDark
            ? NSColor.white.withAlphaComponent(0.06)
            : NSColor(srgbRed: 247.0 / 255.0, green: 247.0 / 255.0, blue: 247.0 / 255.0, alpha: 1)
    }

    /// demo --separator: #EBEBEB（浅色）/ rgba(255,255,255,0.12)（深色）。
    static var separator: NSColor {
        isDark
            ? NSColor.white.withAlphaComponent(0.12)
            : NSColor(srgbRed: 235.0 / 255.0, green: 235.0 / 255.0, blue: 235.0 / 255.0, alpha: 1)
    }

    /// 快捷键键帽框：demo --rec-bg。
    static var recorderBackground: NSColor {
        isDark
            ? NSColor(srgbRed: 54.0 / 255.0, green: 54.0 / 255.0, blue: 54.0 / 255.0, alpha: 0.55)
            : NSColor(srgbRed: 1, green: 1, blue: 1, alpha: 1)
    }

    /// demo --keycap-bg。
    static var keycapBackground: NSColor {
        isDark
            ? NSColor.white.withAlphaComponent(0.16)
            : NSColor(srgbRed: 222.0 / 255.0, green: 222.0 / 255.0, blue: 222.0 / 255.0, alpha: 0.6)
    }

    /// demo --label-3，用作清除按钮底色。
    static var tertiaryLabel: NSColor {
        isDark
            ? NSColor.white.withAlphaComponent(0.30)
            : NSColor.black.withAlphaComponent(0.30)
    }

    static let primaryText = NSColor(name: nil) { appearance in
        let dark = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
        return (dark ? NSColor.white : .black).withAlphaComponent(0.85)
    }

    static let link = NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            ? NSColor(srgbRed: 111/255, green: 177/255, blue: 1, alpha: 1)
            : NSColor(srgbRed: 6/255, green: 104/255, blue: 217/255, alpha: 1)
    }

    /// demo --label-2：说明文字、分组标题、关于页副标题统一使用 0.55 透明度。
    static var secondaryText: NSColor {
        NSColor(name: nil) { appearance in
            let dark = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            return dark
                ? NSColor.white.withAlphaComponent(0.55)
                : NSColor.black.withAlphaComponent(0.55)
        }
    }

    /// demo --label-3：关于页 footer。
    static var tertiaryText: NSColor {
        NSColor(name: nil) { appearance in
            let dark = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            return dark
                ? NSColor.white.withAlphaComponent(0.30)
                : NSColor.black.withAlphaComponent(0.30)
        }
    }

    /// demo --tab-idle：未选中 tab 的图标和文字。
    static var tabIdleText: NSColor {
        NSColor(name: nil) { appearance in
            let dark = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            return dark
                ? NSColor.white.withAlphaComponent(0.48)
                : NSColor.black.withAlphaComponent(0.42)
        }
    }

    /// demo .popup select 的底色/描边。
    static var popupBackground: NSColor {
        isDark
            ? NSColor(srgbRed: 91.0 / 255.0, green: 91.0 / 255.0, blue: 91.0 / 255.0, alpha: 1)
            : .white
    }

    static var popupBorder: NSColor {
        isDark
            ? NSColor.white.withAlphaComponent(0.14)
            : NSColor(srgbRed: 235.0 / 255.0, green: 235.0 / 255.0, blue: 235.0 / 255.0, alpha: 1)
    }
}

/// 用 layer 背景代替自定义 drawRect：本窗口内 drawRect 输出不达屏（离屏快照与真机都复现），
/// 而 layer 颜色在真机与离屏快照里都渲染正常（参考 SettingsTabButton）。
private final class SettingsLayerView: NSView {
    var refreshColors: ((SettingsLayerView) -> Void)?

    override var wantsUpdateLayer: Bool { true }

    override func viewDidChangeEffectiveAppearance() {
        wantsLayer = true
        refreshColors?(self)
    }

    func applyLayerBackground(_ color: NSColor, cornerRadius: CGFloat = 0) {
        wantsLayer = true
        layer?.backgroundColor = color.cgColor
        layer?.cornerRadius = cornerRadius
        layer?.masksToBounds = cornerRadius > 0
    }
}

/// 顶部标签参考 CleanShot/系统设置：图标在上、文字在下；选中态是中性浅灰圆角块。
private final class SettingsTabButton: NSButton {
    var isActive = false {
        didSet { updateAppearance() }
    }

    private let icon: TablerIcon
    private let tabTitle: String
    private let iconView = NSImageView()
    private let label = NSTextField(labelWithString: "")
    private let content = NSStackView()

    init(title: String, icon: TablerIcon, tag: Int, target: AnyObject?, action: Selector) {
        self.icon = icon
        self.tabTitle = title
        super.init(frame: .zero)
        self.title = ""
        self.tag = tag
        self.target = target
        self.action = action
        imagePosition = .noImage
        isBordered = false
        bezelStyle = .regularSquare
        wantsLayer = true
        layer?.cornerRadius = 10
        translatesAutoresizingMaskIntoConstraints = false
        widthAnchor.constraint(equalToConstant: 88).isActive = true
        heightAnchor.constraint(equalToConstant: 58).isActive = true
        toolTip = title
        setAccessibilityLabel(title)

        iconView.imageScaling = .scaleProportionallyDown
        iconView.translatesAutoresizingMaskIntoConstraints = false
        iconView.widthAnchor.constraint(equalToConstant: 24).isActive = true
        iconView.heightAnchor.constraint(equalToConstant: 24).isActive = true

        label.alignment = .center
        label.isEditable = false
        label.isSelectable = false
        label.isBordered = false
        label.drawsBackground = false

        content.orientation = .vertical
        content.alignment = .centerX
        content.spacing = 4
        content.translatesAutoresizingMaskIntoConstraints = false
        content.addArrangedSubview(iconView)
        content.addArrangedSubview(label)
        addSubview(content)
        NSLayoutConstraint.activate([
            content.centerXAnchor.constraint(equalTo: centerXAnchor),
            content.centerYAnchor.constraint(equalTo: centerYAnchor)
        ])
        updateAppearance()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        updateAppearance()
    }

    /// 子视图只负责显示，点击一律转给 NSButton 自己，保证 target/action 正常触发。
    override func hitTest(_ point: NSPoint) -> NSView? {
        guard super.hitTest(point) != nil else { return nil }
        return self
    }

    private func updateAppearance() {
        let tint: NSColor = isActive ? SettingsTheme.primaryText : SettingsTheme.tabIdleText
        iconView.image = isActive
            ? (icon.filledImage(pointSize: 24) ?? icon.image(pointSize: 24))
            : icon.image(pointSize: 24)
        iconView.contentTintColor = tint
        label.stringValue = tabTitle
        label.font = .systemFont(ofSize: 12, weight: isActive ? .medium : .regular)
        label.textColor = tint
        updateTabBackground()
    }

    override func updateLayer() {
        super.updateLayer()
        updateTabBackground()
    }

    private func updateTabBackground() {
        let opacity: CGFloat = isHighlighted ? 0.13 : (isActive ? 0.07 : 0)
        layer?.backgroundColor = SettingsTheme.primaryText.withAlphaComponent(opacity).cgColor
    }
}


@MainActor
final class SettingsWindowController: NSWindowController, NSWindowDelegate {
    private let shortcuts: ShortcutController
    var onShowOnboarding: (() -> Void)?
    var onClose: (() -> Void)?

    private lazy var regionRecorder = shortcuts.recorder(for: .region)
    private lazy var windowRecorder = shortcuts.recorder(for: .window)
    private lazy var fullscreenRecorder = shortcuts.recorder(for: .fullscreen)
    private lazy var ocrRecorder = shortcuts.recorder(for: .ocr)
    private lazy var pinRecorder = shortcuts.recorder(for: .pin)

    private var tabButtons: [SettingsTabButton] = []
    private var selectedTab = 0
    private let pageContainer = SettingsLayerView()
    private let generalPage = NSView()
    private let shortcutPage = NSView()
    private let aboutPage = NSView()

    private let pathLabel = NSTextField(labelWithString: "")
    private let formatPopup = SettingsPopUpButton()
    private let retinaSwitch = SettingsSwitch()
    private let launchSwitch = SettingsSwitch()
    private let fastCaptureSwitch = SettingsSwitch()
    private let languagePopup = SettingsPopUpButton(width: 110)

    private let permissionLabel = NSTextField(labelWithString: "")
    private let permissionButton = SettingsButton(title: L("open.settings"), target: nil, action: nil)
    private let hotKeyPermissionHint = NSTextField(wrappingLabelWithString: "")
    private let hotKeyPermissionStatus = NSTextField(labelWithString: "")
    private let hotKeyPermissionButton = SettingsButton(title: L("open.settings"), target: nil, action: nil)
    private let hotKeyCheckButton = SettingsButton(title: L("key.check"), target: nil, action: nil)
    private var chooseButton: SettingsButton?
    private var openSystemSettingsHandlerForDiagnostics: (() -> Void)?
    private let cancelOnSwitch = SettingsSwitch()

    private lazy var regionStatus = NSTextField(labelWithString: "")
    private lazy var windowStatus = NSTextField(labelWithString: "")
    private lazy var fullscreenStatus = NSTextField(labelWithString: "")
    private lazy var ocrStatus = NSTextField(labelWithString: "")
    private lazy var pinStatus = NSTextField(labelWithString: "")
    private var states: [HotKeySlot: HotKeyState] = [:]
    private var generalStack: NSStackView?
    private var shortcutStack: NSStackView?
    private var aboutStack: NSStackView?
    private var feedbackPanel: NSPanel?

    /// 各页内容 fitting 后由 showTab 调整窗口高度，避免固定高度留白。
    private var isAdjustingWindowHeight = false

    init(shortcuts: ShortcutController? = nil) {
        self.shortcuts = shortcuts ?? ShortcutController()
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 530, height: 540),
            styleMask: [.titled, .closable, .miniaturizable],
            backing: .buffered,
            defer: false
        )
        super.init(window: window)
        window.title = "Perch · \(L("settings"))"
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.backgroundColor = SettingsTheme.contentBackground
        window.center()
        buildUI(in: window)
        refresh()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func showWindow(_ sender: Any?) {
        super.showWindow(sender)
        refresh()
        NSApp.activate(ignoringOtherApps: true)
        adjustWindowHeightForCurrentTab()
    }

    // MARK: - 界面

    private func buildUI(in window: NSWindow) {
        guard let content = window.contentView else { return }

        let root = NSStackView()
        root.orientation = .vertical
        root.alignment = .centerX
        root.spacing = 0
        root.translatesAutoresizingMaskIntoConstraints = false
        content.addSubview(root)

        // 顶栏：#F7F7F7，高 72，图标 + 文字的标签居中（对齐 demo）。
        let header = SettingsLayerView()
        header.applyLayerBackground(SettingsTheme.headerBackground)
        header.refreshColors = { $0.applyLayerBackground(SettingsTheme.headerBackground) }
        header.translatesAutoresizingMaskIntoConstraints = false
        header.heightAnchor.constraint(equalToConstant: 72).isActive = true

        let tabs = NSStackView()
        tabs.orientation = .horizontal
        tabs.alignment = .top
        tabs.spacing = 10
        tabs.translatesAutoresizingMaskIntoConstraints = false
        header.addSubview(tabs)
        let tabSpecs: [(String, TablerIcon)] = [
            (L("general"), .settingsTab),
            (L("shortcuts"), .keyboardTab),
            (L("about"), .aboutTab)
        ]
        for (index, spec) in tabSpecs.enumerated() {
            let button = SettingsTabButton(
                title: spec.0,
                icon: spec.1,
                tag: index,
                target: self,
                action: #selector(switchTab(_:))
            )
            tabButtons.append(button)
            tabs.addArrangedSubview(button)
        }
        NSLayoutConstraint.activate([
            tabs.centerXAnchor.constraint(equalTo: header.centerXAnchor),
            tabs.centerYAnchor.constraint(equalTo: header.centerYAnchor)
        ])
        root.addArrangedSubview(header)
        header.widthAnchor.constraint(equalTo: root.widthAnchor).isActive = true

        // 顶栏与内容区之间的细分隔线。
        let divider = SettingsLayerView()
        divider.applyLayerBackground(SettingsTheme.separator)
        divider.refreshColors = { $0.applyLayerBackground(SettingsTheme.separator) }
        divider.translatesAutoresizingMaskIntoConstraints = false
        divider.heightAnchor.constraint(equalToConstant: 1).isActive = true
        root.addArrangedSubview(divider)
        divider.widthAnchor.constraint(equalTo: root.widthAnchor).isActive = true

        pageContainer.applyLayerBackground(SettingsTheme.contentBackground)
        pageContainer.refreshColors = { $0.applyLayerBackground(SettingsTheme.contentBackground) }
        pageContainer.translatesAutoresizingMaskIntoConstraints = false
        root.addArrangedSubview(pageContainer)
        pageContainer.widthAnchor.constraint(equalTo: root.widthAnchor).isActive = true

        buildGeneralPage()
        for page in [generalPage, shortcutPage, aboutPage] {
            page.translatesAutoresizingMaskIntoConstraints = false
            pageContainer.addSubview(page)
            NSLayoutConstraint.activate([
                page.topAnchor.constraint(equalTo: pageContainer.topAnchor),
                page.leadingAnchor.constraint(equalTo: pageContainer.leadingAnchor),
                page.trailingAnchor.constraint(equalTo: pageContainer.trailingAnchor),
                page.bottomAnchor.constraint(equalTo: pageContainer.bottomAnchor)
            ])
        }
        showTab(0)

        NSLayoutConstraint.activate([
            root.topAnchor.constraint(equalTo: content.topAnchor),
            root.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            root.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            root.bottomAnchor.constraint(equalTo: content.bottomAnchor)
        ])
    }

    /// 根据当前页内容自适应窗口高度（宽度固定，只调高度）。
    private func adjustWindowHeightForCurrentTab() {
        guard let window, !isAdjustingWindowHeight else { return }
        isAdjustingWindowHeight = true
        defer { isAdjustingWindowHeight = false }

        window.layoutIfNeeded()
        guard let stack = [generalStack, shortcutStack, aboutStack][selectedTab] ?? nil else { return }
        stack.layoutSubtreeIfNeeded()
        let stackHeight = stack.fittingSize.height
        let headerHeight: CGFloat = 72
        let dividerHeight: CGFloat = 1
        // pageStack 自身已经包含 demo 的 22/20 内边距；不能再加额外留白，
        // 否则窗口会比 demo 高 10pt。
        let breathing: CGFloat = 0
        let targetContentHeight = max(320, ceil(stackHeight + headerHeight + dividerHeight + breathing))
        let currentContent = window.contentRect(forFrameRect: window.frame)
        var contentRect = currentContent
        contentRect.size.height = targetContentHeight
        contentRect.origin.y = currentContent.maxY - targetContentHeight
        window.setFrame(window.frameRect(forContentRect: contentRect), display: true, animate: false)
    }

    private func buildGeneralPage() {
        let stack = pageStack(in: generalPage)
        generalStack = stack

        pathLabel.font = .systemFont(ofSize: 13)
        pathLabel.textColor = SettingsTheme.secondaryText
        pathLabel.lineBreakMode = .byTruncatingMiddle
        pathLabel.maximumNumberOfLines = 1
        pathLabel.translatesAutoresizingMaskIntoConstraints = false
        pathLabel.widthAnchor.constraint(lessThanOrEqualToConstant: 180).isActive = true
        pathLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        pathLabel.setContentHuggingPriority(.defaultLow, for: .horizontal)

        let chooseButton = SettingsButton(
            title: L("choose"),
            target: self,
            action: #selector(chooseDirectory)
        )
        self.chooseButton = chooseButton
        let pathRow = NSStackView(views: [pathLabel, chooseButton])
        pathRow.orientation = .horizontal
        pathRow.alignment = .centerY
        pathRow.spacing = 8

        formatPopup.addItems(withTitles: SaveFormat.allCases.map(\.title))
        formatPopup.target = self
        formatPopup.action = #selector(changeFormat(_:))
        formatPopup.setAccessibilityLabel(L("save.format"))
        formatPopup.toolTip = L("format.hint")
        formatPopup.translatesAutoresizingMaskIntoConstraints = false

        retinaSwitch.target = self
        retinaSwitch.action = #selector(toggleRetina)
        retinaSwitch.setAccessibilityLabel(L("save.1x"))

        languagePopup.addItems(withTitles: AppLanguage.allCases.map(\.title))
        languagePopup.translatesAutoresizingMaskIntoConstraints = false
        languagePopup.target = self
        languagePopup.action = #selector(changeLanguage(_:))
        languagePopup.setAccessibilityLabel(L("language"))

        let languageCard = settingsCard(
            title: L("language"),
            rows: [settingsRow(L("interface.language"), control: languagePopup)]
        )
        stack.addArrangedSubview(languageCard)

        let saveCard = settingsCard(
            title: L("save"),
            rows: [
                settingsRow(L("save.location"), control: pathRow),
                settingsRow(L("save.format"), control: formatPopup),
                settingsRow(
                    L("save.1x"),
                    description: L("save.1x.detail"),
                    control: retinaSwitch
                )
            ]
        )
        stack.addArrangedSubview(saveCard)

        launchSwitch.target = self
        launchSwitch.action = #selector(toggleLaunchAtLogin(_:))
        launchSwitch.setAccessibilityLabel(L("login.a11y"))

        fastCaptureSwitch.target = self
        fastCaptureSwitch.action = #selector(toggleFastCapture(_:))
        fastCaptureSwitch.setAccessibilityLabel(L("quick"))

        let captureCard = settingsCard(
            title: L("capture"),
            rows: [
                settingsRow(
                    L("quick"),
                    description: L("quick.detail"),
                    control: fastCaptureSwitch
                ),
                settingsRow(
                    L("login"),
                    description: L("login.detail"),
                    control: launchSwitch
                )
            ]
        )
        stack.addArrangedSubview(captureCard)

        cancelOnSwitch.target = self
        cancelOnSwitch.action = #selector(toggleCancelOnSwitch(_:))
        cancelOnSwitch.setAccessibilityLabel(L("switch.a11y"))

        permissionLabel.font = .systemFont(ofSize: 12)
        permissionButton.target = self
        permissionButton.action = #selector(openPermissionSettings)
        let permissionRow = NSStackView(views: [permissionLabel, permissionButton])
        permissionRow.orientation = .horizontal
        permissionRow.alignment = .centerY
        permissionRow.spacing = 8

        let appCard = settingsCard(
            title: L("app"),
            rows: [
                settingsRow(
                    L("switch"),
                    description: L("switch.detail"),
                    control: cancelOnSwitch
                ),
                settingsRow(
                    L("screen"),
                    description: L("screen.detail"),
                    control: permissionRow
                )
            ]
        )
        stack.addArrangedSubview(appCard)
        for view in stack.arrangedSubviews {
            view.widthAnchor.constraint(equalTo: stack.widthAnchor, constant: -52).isActive = true
        }
    }

    private func buildShortcutPage() {
        let stack = pageStack(in: shortcutPage)
        shortcutStack = stack

        hotKeyPermissionHint.stringValue = L("input.explain")
        hotKeyPermissionHint.font = .systemFont(ofSize: 12)
        hotKeyPermissionHint.textColor = SettingsTheme.secondaryText
        hotKeyPermissionHint.maximumNumberOfLines = 0
        hotKeyPermissionHint.preferredMaxLayoutWidth = 460
        hotKeyPermissionHint.translatesAutoresizingMaskIntoConstraints = false
        hotKeyPermissionStatus.font = .systemFont(ofSize: 12, weight: .medium)
        hotKeyPermissionStatus.setContentHuggingPriority(.required, for: .horizontal)
        hotKeyPermissionStatus.setContentCompressionResistancePriority(.required, for: .horizontal)
        hotKeyPermissionButton.target = self
        hotKeyPermissionButton.action = #selector(openInputPermissionSettings)
        hotKeyCheckButton.target = self
        hotKeyCheckButton.action = #selector(checkAllHotKeys)
        let permissionInfo = NSStackView(views: [hotKeyPermissionStatus, hotKeyPermissionButton])
        permissionInfo.orientation = .horizontal
        permissionInfo.alignment = .centerY
        permissionInfo.spacing = 10
        let actionInfo = NSStackView(views: [permissionInfo, hotKeyCheckButton])
        actionInfo.orientation = .horizontal
        actionInfo.alignment = .centerY
        actionInfo.spacing = 12
        let actionSpacer = NSView()
        actionSpacer.setContentHuggingPriority(.defaultLow, for: .horizontal)
        actionSpacer.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        actionInfo.insertArrangedSubview(actionSpacer, at: 1)
        let hotKeyInfo = NSStackView(views: [hotKeyPermissionHint, actionInfo])
        hotKeyInfo.orientation = .vertical
        hotKeyInfo.alignment = .leading
        hotKeyInfo.spacing = 8
        hotKeyInfo.translatesAutoresizingMaskIntoConstraints = false

        let hotkeyRows: [NSView] = [
            settingsRow(L("region"), description: L("region.detail"), control: recorderRow(regionRecorder, regionStatus)),
            settingsRow(L("window.capture"), description: L("window.detail"), control: recorderRow(windowRecorder, windowStatus)),
            settingsRow(L("fullscreen"), description: L("fullscreen.detail"), control: recorderRow(fullscreenRecorder, fullscreenStatus)),
            settingsRow(L("ocr"), description: L("ocr.detail"), control: recorderRow(ocrRecorder, ocrStatus)),
            settingsRow(L("pin"), description: L("pin.detail"), control: recorderRow(pinRecorder, pinStatus))
        ]
        let hotkeyCard = settingsCard(title: nil, rows: hotkeyRows)
        stack.addArrangedSubview(hotKeyInfo)
        stack.addArrangedSubview(hotkeyCard)

        for view in stack.arrangedSubviews {
            view.widthAnchor.constraint(equalTo: stack.widthAnchor, constant: -52).isActive = true
        }
    }

    @objc private func checkAllHotKeys() {
        shortcuts.refresh(retest: true)
        refreshHotKeyStatus()
        showHotKeyFeedback()
    }

    @objc private func openInputPermissionSettings() {
        PermissionGuide.present(.input)
    }

    private func showHotKeyFeedback() {
        feedbackPanel?.close()
        let panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 220, height: 34),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        panel.isFloatingPanel = true
        panel.hidesOnDeactivate = false
        panel.backgroundColor = SettingsTheme.cardBackground
        panel.hasShadow = true
        panel.level = .floating
        panel.isOpaque = false
        panel.contentView?.wantsLayer = true
        panel.contentView?.layer?.cornerRadius = 9
        panel.contentView?.layer?.backgroundColor = SettingsTheme.cardBackground.cgColor
        panel.contentView?.layer?.borderWidth = 1
        panel.contentView?.layer?.borderColor = SettingsTheme.separator.cgColor
        let label = NSTextField(labelWithString: L("key.updated"))
        label.font = .systemFont(ofSize: 12, weight: .medium)
        label.textColor = SettingsTheme.primaryText
        label.alignment = .center
        label.frame = panel.contentView?.bounds.insetBy(dx: 8, dy: 0) ?? .zero
        label.autoresizingMask = [.width, .height]
        panel.contentView?.addSubview(label)
        if let window {
            let origin = NSPoint(x: window.frame.maxX - panel.frame.width - 18, y: window.frame.minY - panel.frame.height - 10)
            panel.setFrameOrigin(origin)
        }
        feedbackPanel = panel
        panel.orderFront(nil)
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.4) { [weak self, weak panel] in
            panel?.orderOut(nil)
            panel?.close()
            if self?.feedbackPanel === panel { self?.feedbackPanel = nil }
        }
    }

    private lazy var guideButton = SettingsButton(title: L("about.guide"), target: self, action: #selector(openGuide))

    @objc private func openGuide() { onShowOnboarding?() }

    func selectAbout() { showTab(2) }

    private func buildAboutPage() {
        let stack = pageStack(in: aboutPage)
        aboutStack = stack
        stack.alignment = .centerX
        stack.spacing = 12

        let icon = NSImageView()
        icon.image = NSApp.applicationIconImage
            ?? NSImage(named: NSImage.applicationIconName)
            ?? TablerIcon.appIcon.image(pointSize: 56)
        icon.imageScaling = .scaleProportionallyUpOrDown
        icon.translatesAutoresizingMaskIntoConstraints = false
        icon.widthAnchor.constraint(equalToConstant: 64).isActive = true
        icon.heightAnchor.constraint(equalToConstant: 64).isActive = true
        stack.addArrangedSubview(icon)

        let name = NSTextField(labelWithString: Product.name)
        name.font = .systemFont(ofSize: 22, weight: .semibold)
        name.textColor = SettingsTheme.primaryText
        name.heightAnchor.constraint(equalToConstant: 26).isActive = true
        stack.addArrangedSubview(name)

        let version = NSTextField(labelWithString: L("settings.version", appVersion))
        version.font = .systemFont(ofSize: 12)
        version.textColor = SettingsTheme.secondaryText
        version.heightAnchor.constraint(equalToConstant: 17).isActive = true
        stack.addArrangedSubview(version)

        let subtitle = NSTextField(labelWithString: L("about.subtitle"))
        subtitle.font = .systemFont(ofSize: 12)
        subtitle.textColor = SettingsTheme.secondaryText
        subtitle.heightAnchor.constraint(equalToConstant: 17).isActive = true
        stack.addArrangedSubview(subtitle)

        let grid = NSStackView()
        grid.orientation = .vertical
        grid.alignment = .leading
        grid.spacing = 12
        grid.translatesAutoresizingMaskIntoConstraints = false

        let project = NSButton(
            title: "github.com/399/perch",
            target: self,
            action: #selector(openProject)
        )
        project.isBordered = false
        project.attributedTitle = NSAttributedString(string: project.title, attributes: [
            .font: NSFont.systemFont(ofSize: 12), .foregroundColor: SettingsTheme.link
        ])
        project.toolTip = L("project.open")

        grid.addArrangedSubview(aboutRow(L("project"), project))
        grid.addArrangedSubview(aboutRow(L("author"), valueLabel("山久久")))
        grid.addArrangedSubview(aboutRow(L("license"), valueLabel("MIT")))

        stack.addArrangedSubview(grid)
        // demo: .grid { margin-top:4px }，间距在页面 gap 12 之外再多 4。
        stack.setCustomSpacing(16, after: subtitle)

        stack.addArrangedSubview(guideButton)
        for label in grid.arrangedSubviews.flatMap({ $0.subviews }).compactMap({ $0 as? NSTextField }) {
            label.isSelectable = true
        }
        stack.setCustomSpacing(16, after: grid)
    }

    /// 页面根栈：标题 + 卡片从上往下排；高度由内容决定，窗口随 fitting 自适应。
    private func pageStack(in page: NSView) -> NSStackView {
        let stack = NSStackView()
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 22
        stack.edgeInsets = NSEdgeInsets(top: 22, left: 26, bottom: 20, right: 26)
        stack.translatesAutoresizingMaskIntoConstraints = false
        page.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: page.topAnchor),
            stack.leadingAnchor.constraint(equalTo: page.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: page.trailingAnchor)
        ])
        return stack
    }

    /// BoardUI 风格分组：外面是分组标题，里面是 #F7F7F7 圆角卡片包住具体设置项。
    private func settingsCard(title: String?, rows: [NSView]) -> NSView {
        let container = NSStackView()
        container.orientation = .vertical
        container.alignment = .leading
        container.spacing = 8
        container.translatesAutoresizingMaskIntoConstraints = false

        if let title, !title.isEmpty {
            let label = NSTextField(labelWithString: title)
            label.font = .systemFont(ofSize: 13, weight: .medium)
            label.textColor = SettingsTheme.secondaryText
            let spacer = NSView()
            spacer.translatesAutoresizingMaskIntoConstraints = false
            spacer.widthAnchor.constraint(equalToConstant: 12).isActive = true
            let labelRow = NSStackView(views: [spacer, label])
            labelRow.orientation = .horizontal
            labelRow.alignment = .centerY
            labelRow.spacing = 0
            labelRow.heightAnchor.constraint(equalToConstant: 18).isActive = true
            container.addArrangedSubview(labelRow)
        }

        let card = SettingsLayerView()
        card.applyLayerBackground(SettingsTheme.cardBackground, cornerRadius: 16)
        card.refreshColors = { $0.applyLayerBackground(SettingsTheme.cardBackground, cornerRadius: 16) }
        card.translatesAutoresizingMaskIntoConstraints = false
        let cardStack = NSStackView()
        cardStack.orientation = .vertical
        cardStack.alignment = .leading
        cardStack.spacing = 0
        cardStack.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(cardStack)
        NSLayoutConstraint.activate([
            cardStack.topAnchor.constraint(equalTo: card.topAnchor, constant: 2),
            cardStack.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -2),
            cardStack.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 12),
            cardStack.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -10)
        ])

        for (index, row) in rows.enumerated() {
            if index > 0 {
                let line = SettingsLayerView()
                line.applyLayerBackground(SettingsTheme.separator)
                line.refreshColors = { $0.applyLayerBackground(SettingsTheme.separator) }
                line.translatesAutoresizingMaskIntoConstraints = false
                line.heightAnchor.constraint(equalToConstant: 1).isActive = true
                cardStack.addArrangedSubview(line)
                line.widthAnchor.constraint(equalTo: cardStack.widthAnchor).isActive = true
            }
            row.translatesAutoresizingMaskIntoConstraints = false
            cardStack.addArrangedSubview(row)
            row.widthAnchor.constraint(equalTo: cardStack.widthAnchor).isActive = true
        }

        container.addArrangedSubview(card)
        card.widthAnchor.constraint(equalTo: container.widthAnchor).isActive = true
        return container
    }

    private func indentedHint(_ text: String) -> NSView {
        let label = NSTextField(wrappingLabelWithString: text)
        label.font = .systemFont(ofSize: 11)
        label.textColor = .secondaryLabelColor
        label.maximumNumberOfLines = 0
        label.preferredMaxLayoutWidth = 460
        label.translatesAutoresizingMaskIntoConstraints = false
        return label
    }

    private func aboutRow(_ title: String, _ content: NSView) -> NSStackView {
        let label = NSTextField(labelWithString: title)
        label.font = .systemFont(ofSize: 12)
        label.textColor = SettingsTheme.secondaryText
        label.alignment = .right
        label.translatesAutoresizingMaskIntoConstraints = false
        label.widthAnchor.constraint(equalToConstant: 72).isActive = true
        let row = NSStackView(views: [label, content])
        row.orientation = .horizontal
        row.alignment = .centerY
        row.spacing = 12
        row.heightAnchor.constraint(equalToConstant: 17).isActive = true
        return row
    }

    private func valueLabel(_ text: String) -> NSTextField {
        let label = NSTextField(labelWithString: text)
        label.font = .systemFont(ofSize: 12)
        label.textColor = SettingsTheme.primaryText
        return label
    }

    func updateHotKeyStates(_ map: [HotKeySlot: HotKeyState]) {
        states = map
        refreshHotKeyStatus()
    }

    private func recorderRow(_ recorder: NSView, _ status: NSTextField) -> NSStackView {
        status.font = .systemFont(ofSize: 11, weight: .medium)
        status.setContentHuggingPriority(.required, for: .horizontal)
        status.toolTip = L("key.tip")
        let stack = NSStackView(views: [recorder, status])
        stack.orientation = .horizontal
        stack.alignment = .centerY
        stack.spacing = 12
        return stack
    }

    private func refresh() {
        if shortcutStack != nil {
            regionRecorder.combo = Prefs.regionHotKey
            windowRecorder.combo = Prefs.windowHotKey
            fullscreenRecorder.combo = Prefs.fullscreenHotKey
            ocrRecorder.combo = Prefs.ocrHotKey
            pinRecorder.combo = Prefs.pinHotKey
        }

        pathLabel.stringValue = Prefs.saveLocationTitle
        pathLabel.toolTip = Prefs.effectiveSaveDirectory.path
        formatPopup.selectItem(at: SaveFormat.allCases.firstIndex(of: Prefs.saveFormat) ?? 0)
        retinaSwitch.setOn(Prefs.retinaDownscale, animated: false)
        launchSwitch.setOn(Prefs.launchAtLogin, animated: false)
        fastCaptureSwitch.setOn(Prefs.fastCapture, animated: false)

        cancelOnSwitch.setOn(Prefs.cancelOnAppSwitch, animated: false)

        languagePopup.selectItem(at: AppLanguage.allCases.firstIndex(of: Prefs.language) ?? 0)
        refreshPermissions()
    }

    func refreshPermissions() {
        let granted = ScreenPermission.isGranted
        permissionLabel.stringValue = granted ? L("granted") : L("notgranted")
        permissionLabel.textColor = granted ? .systemGreen : .systemOrange
        refreshHotKeyStatus()
    }

    private func refreshHotKeyStatus() {
        guard shortcutStack != nil else { return }
        regionRecorder.setStatus(states[.region])
        windowRecorder.setStatus(states[.window])
        fullscreenRecorder.setStatus(states[.fullscreen])
        ocrRecorder.setStatus(states[.ocr])
        pinRecorder.setStatus(states[.pin])

        applyStatus(regionStatus, states[.region])
        applyStatus(windowStatus, states[.window])
        applyStatus(fullscreenStatus, states[.fullscreen])
        applyStatus(ocrStatus, states[.ocr])
        applyStatus(pinStatus, states[.pin])

        let inputGranted = InputPermission.isGranted
        hotKeyPermissionStatus.stringValue = inputGranted
            ? L("input.granted")
            : L("input.optional")
        hotKeyPermissionStatus.textColor = inputGranted ? .systemGreen : .secondaryLabelColor
        hotKeyPermissionButton.isHidden = inputGranted
    }

    private func applyStatus(_ label: NSTextField, _ state: HotKeyState?) {
        label.stringValue = state.flatMap { $0.isConflict ? $0.title : nil } ?? ""
        label.textColor = state?.color ?? .secondaryLabelColor
        label.isHidden = label.stringValue.isEmpty
    }

    /// demo 行：左侧标题+说明，右侧控件；最小高度 52，上下各 10pt。
    private func settingsRow(_ title: String, description: String? = nil, control: NSView) -> NSStackView {
        let titleLabel = NSTextField(labelWithString: title)
        titleLabel.font = .systemFont(ofSize: 14, weight: .regular)
        titleLabel.textColor = SettingsTheme.primaryText
        titleLabel.lineBreakMode = .byTruncatingTail
        titleLabel.maximumNumberOfLines = 1

        let info = NSStackView()
        info.orientation = .vertical
        info.alignment = .leading
        info.spacing = 2
        // demo: .hk-title 14px / line-height 20，.hk-desc 13px / line-height 18；
        // 行 min-height 52 + 上下 10。带说明的行因此固定为 60（20+2+18+20）。
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        titleLabel.heightAnchor.constraint(equalToConstant: 20).isActive = true
        info.addArrangedSubview(titleLabel)
        if let description, !description.isEmpty {
            let descLabel = NSTextField(labelWithString: description)
            descLabel.font = .systemFont(ofSize: 13)
            descLabel.textColor = SettingsTheme.secondaryText
            descLabel.lineBreakMode = .byTruncatingTail
            descLabel.maximumNumberOfLines = 1
            descLabel.allowsDefaultTighteningForTruncation = true
            descLabel.translatesAutoresizingMaskIntoConstraints = false
            descLabel.heightAnchor.constraint(equalToConstant: 18).isActive = true
            info.addArrangedSubview(descLabel)
        }
        // 标题/说明保持自然宽度，剩余空间交给 spacer，右侧控件才能贴右。
        info.setContentHuggingPriority(.defaultHigh, for: .horizontal)
        info.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        titleLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        if let descriptionLabel = info.arrangedSubviews.last as? NSTextField, descriptionLabel !== titleLabel {
            descriptionLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        }
        control.setContentHuggingPriority(.required, for: .horizontal)
        control.setContentCompressionResistancePriority(.required, for: .horizontal)

        // 零宽 spacer 负责吃掉剩余宽度，把右侧控件顶到卡片右边；
        // 左右各 8pt 合起来正好是 demo 的 16pt 行内 gap。
        let spacer = NSView()
        spacer.translatesAutoresizingMaskIntoConstraints = false
        spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)
        spacer.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        let row = NSStackView(views: [info, spacer, control])
        row.orientation = .horizontal
        row.alignment = .centerY
        row.spacing = 8
        row.edgeInsets = NSEdgeInsets(top: 10, left: 0, bottom: 10, right: 0)
        row.setContentHuggingPriority(.required, for: .vertical)
        row.setContentCompressionResistancePriority(.required, for: .vertical)
        row.translatesAutoresizingMaskIntoConstraints = false
        row.heightAnchor.constraint(equalToConstant: description?.isEmpty == false ? 60 : 52).isActive = true
        return row
    }

    /// 卡片内一行设置：左标题 + 右内容；行高最小 34，上下各留 9pt。
    private func formRow(_ title: String, _ content: NSView) -> NSStackView {
        let label = NSTextField(labelWithString: title)
        label.font = .systemFont(ofSize: 12)
        label.textColor = SettingsTheme.secondaryText
        label.alignment = .right
        label.translatesAutoresizingMaskIntoConstraints = false
        label.widthAnchor.constraint(equalToConstant: 132).isActive = true

        let stack = NSStackView(views: [label, content])
        stack.orientation = .horizontal
        stack.alignment = .centerY
        stack.spacing = 12
        stack.translatesAutoresizingMaskIntoConstraints = false
        stack.heightAnchor.constraint(greaterThanOrEqualToConstant: 34).isActive = true
        return stack
    }

    private var appVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0.5"
    }

    // MARK: - 页面切换

    @objc private func switchTab(_ sender: NSButton) {
        showTab(sender.tag)
    }

    private func showTab(_ index: Int) {
        let selected = min(max(index, 0), 2)
        if selected != 0 { formatPopup.closeList() }
        if selected != 1, shortcutStack != nil { cancelRecordings() }
        if selected == 1, shortcutStack == nil {
            buildShortcutPage()
            refreshHotKeyStatus()
        } else if selected == 2, aboutStack == nil {
            buildAboutPage()
        }
        selectedTab = selected
        for (index, button) in tabButtons.enumerated() {
            button.isActive = index == selected
        }
        generalPage.isHidden = selected != 0
        shortcutPage.isHidden = selected != 1
        aboutPage.isHidden = selected != 2
        window?.contentView?.layoutSubtreeIfNeeded()
        // 窗口已上屏时立即调整；刚 showWindow 的那一帧还没进 runloop 时，等下一帧再调，
        // 避免隐藏状态下 setFrame(display:) 把视图标记为已绘制，导致 orderFront 后黑屏。
        if window?.isVisible == true {
            adjustWindowHeightForCurrentTab()
        } else {
            DispatchQueue.main.async { [weak self] in
                self?.adjustWindowHeightForCurrentTab()
            }
        }
    }

    /// 开发期快照入口：切到指定页并立即排版。
    func selectTabForSnapshot(_ index: Int) {
        showTab(index)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { [weak self] in
            self?.adjustWindowHeightForCurrentTab()
        }
    }

    /// 快照/诊断：进入快捷键录制态，检查绿色呼吸提示条。
    func beginShortcutRecordingForSnapshot() {
        showTab(1)
        regionRecorder.beginRecordingForDiagnostics()
        window?.contentView?.layoutSubtreeIfNeeded()
    }

    func currentTabForDiagnostics() -> Int {
        selectedTab
    }

    /// 开发期诊断：读取页面状态与控件值，验证设置页不是只有壳。
    func stateForDiagnostics() -> [String: Any] {
        [
            "tab": selectedTab,
            "format": formatPopup.indexOfSelectedItem,
            "retina": retinaSwitch.isOn,
            "launch": launchSwitch.isOn,
            "launchWidth": launchSwitch.frame.width,
            "launchHeight": launchSwitch.frame.height,
            "show": Prefs.showAfterCapture,
            "copy": Prefs.copyAfterCapture,
            "save": Prefs.saveAfterCapture,
            "fast": fastCaptureSwitch.isOn,
            "cancelOnSwitch": cancelOnSwitch.isOn,
            "switchWidth": cancelOnSwitch.frame.width,
            "switchHeight": cancelOnSwitch.frame.height,
            "windowWidth": window?.contentRect(forFrameRect: window?.frame ?? .zero).width ?? 0,
            "path": pathLabel.stringValue,
            "generalHidden": generalPage.isHidden,
            "shortcutHidden": shortcutPage.isHidden,
            "aboutHidden": aboutPage.isHidden
        ]
    }

    /// 开发期诊断：重新读取偏好并刷新控件。
    func refreshForDiagnostics() {
        refresh()
    }

    /// 开发期诊断：页面内容是否超出可视区域（返回空数组表示没有挤压/裁切）。
    func layoutIssuesForDiagnostics() -> [String] {
        let pages: [(String, NSView, NSStackView?)] = [
            ("general", generalPage, generalStack),
            ("shortcut", shortcutPage, shortcutStack),
            ("about", aboutPage, aboutStack)
        ]
        var issues: [String] = []
        for (name, page, stack) in pages {
            page.layoutSubtreeIfNeeded()
            guard let stack else {
                issues.append("\(name): missing stack")
                continue
            }
            stack.layoutSubtreeIfNeeded()
            if stack.frame.minX < -0.5 || stack.frame.maxX > page.bounds.width + 0.5 {
                issues.append("\(name): horizontal overflow \(stack.frame) in \(page.bounds)")
            }
            if stack.frame.maxY > page.bounds.height + 0.5 {
                issues.append("\(name): vertical overflow \(stack.frame.maxY) > \(page.bounds.height)")
            }
        }
        return issues
    }

    /// 开发期诊断：页面的高度信息。
    func pageMetricsForDiagnostics() -> [String: CGFloat] {
        [
            "pageHeight": pageContainer.bounds.height,
            "generalHeight": generalStack?.fittingSize.height ?? 0,
            "shortcutHeight": shortcutStack?.fittingSize.height ?? 0,
            "aboutHeight": aboutStack?.fittingSize.height ?? 0
        ]
    }

    // MARK: - 动作

    @objc private func chooseDirectory() {
        if SettingsActions.chooseSaveDirectory() { refresh() }
    }

    @objc private func changeLanguage(_ sender: SettingsPopUpButton) {
        guard AppLanguage.allCases.indices.contains(sender.indexOfSelectedItem) else { return }
        Localization.select(AppLanguage.allCases[sender.indexOfSelectedItem])
    }

    @objc private func changeFormat(_ sender: SettingsPopUpButton) {
        guard SaveFormat.allCases.indices.contains(sender.indexOfSelectedItem) else { return }
        Prefs.saveFormat = SaveFormat.allCases[sender.indexOfSelectedItem]
    }

    @objc private func toggleRetina() {
        Prefs.retinaDownscale = retinaSwitch.isOn
    }

    @objc private func toggleLaunchAtLogin(_ sender: SettingsSwitch) {
        SettingsActions.setLaunchAtLogin(sender.isOn)
        sender.setOn(Prefs.launchAtLogin, animated: true)
    }

    @objc private func toggleFastCapture(_ sender: SettingsSwitch) {
        Prefs.fastCapture = sender.isOn
    }

    @objc private func toggleCancelOnSwitch(_ sender: SettingsSwitch) {
        Prefs.cancelOnAppSwitch = sender.isOn
    }

    @objc private func openPermissionSettings() {
        // 不论当前是否已授权都要能跳到系统设置；之前已授权时只 refresh()，
        // 按钮看起来完全没反应。
        if let openSystemSettingsHandlerForDiagnostics {
            openSystemSettingsHandlerForDiagnostics()
        } else {
            PermissionGuide.present(.screen)
        }
    }

    @objc private func openProject() {
        guard let url = URL(string: "https://github.com/399/perch") else { return }
        NSWorkspace.shared.open(url)
    }

    func refreshLoginState() {
        launchSwitch.setOn(Prefs.launchAtLogin, animated: true)
    }

    // MARK: - 功能诊断（不改变生产路径，只用于 --settings-test）

    /// 返回控件是否真的能被当前窗口命中，以及 action 是否接好。
    func interactionDiagnostics() -> [String: Bool] {
        guard let content = window?.contentView else { return [:] }
        content.layoutSubtreeIfNeeded()
        func hit(_ view: NSView) -> Bool {
            let point = view.convert(
                NSPoint(x: view.bounds.midX, y: view.bounds.midY),
                to: content
            )
            return content.hitTest(point) === view
        }
        let choose = chooseButton
        return [
            "formatHit": hit(formatPopup),
            "chooseHit": choose.map(hit) ?? false,
            "permissionHit": hit(permissionButton),
            "retinaHit": hit(retinaSwitch),
            "fastHit": hit(fastCaptureSwitch),
            "launchHit": hit(launchSwitch),
            "cancelHit": hit(cancelOnSwitch),
            "formatWired": formatPopup.target != nil && formatPopup.action != nil,
            "chooseWired": choose?.target != nil && choose?.action != nil,
            "permissionWired": permissionButton.target != nil && permissionButton.action != nil,
            "formatItemCount": formatPopup.numberOfItems == SaveFormat.allCases.count
        ]
    }

    func selectFormatForDiagnostics(_ index: Int) {
        guard SaveFormat.allCases.indices.contains(index) else { return }
        formatPopup.selectItem(at: index)
        changeFormat(formatPopup)
    }

    func pressRetinaForDiagnostics() {
        _ = retinaSwitch.accessibilityPerformPress()
    }

    func pressFastCaptureForDiagnostics() {
        _ = fastCaptureSwitch.accessibilityPerformPress()
    }

    func pressCancelOnSwitchForDiagnostics() {
        _ = cancelOnSwitch.accessibilityPerformPress()
    }

    func setOpenSystemSettingsHandlerForDiagnostics(_ handler: (() -> Void)?) {
        openSystemSettingsHandlerForDiagnostics = handler
    }

    func pressGuideForDiagnostics() -> Bool {
        guard let content = window?.contentView, selectedTab == 2 else { return false }
        content.layoutSubtreeIfNeeded()
        let center = NSPoint(x: guideButton.bounds.midX, y: guideButton.bounds.midY)
        guard content.hitTest(guideButton.convert(center, to: content)) === guideButton else { return false }
        guideButton.performClick(nil)
        return true
    }

    func pressPermissionForDiagnostics() {
        permissionButton.performClick(nil)
    }

    func validateHotKeyForDiagnostics(_ combo: KeyCombo, slot: HotKeySlot) -> String? {
        shortcuts.validate(combo, for: slot)
    }

    private func cancelRecordings() {
        for recorder in [regionRecorder, windowRecorder, fullscreenRecorder, ocrRecorder, pinRecorder] {
            recorder.cancelRecording()
        }
    }

    func windowWillClose(_ notification: Notification) {
        formatPopup.closeList()
        if shortcutStack != nil { cancelRecordings() }
        onClose?()
        onClose = nil
    }
}
