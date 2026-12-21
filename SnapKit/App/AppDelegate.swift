import AppKit

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
        private var statusItem: NSStatusItem?
    private let coordinator = CaptureCoordinator()
    private var settingsController: SettingsWindowController?
    private var onboardingController: OnboardingWindowController?
    private var fastCaptureItem: NSMenuItem?
    private var isRecordingHotKey = false
    private var hotKeyStates: [HotKeySlot: HotKeyState] = [:]
    private var lastHotKeyFire: [HotKeySlot: Date] = [:]
    private var hotKeyVerificationDeadline: [HotKeySlot: Date] = [:]

    func applicationDidFinishLaunching(_ notification: Notification) {
        if DoctorTool.isEnabled {
            DoctorTool.run()
            return
        }

        if FlowTest.isEnabled {
            FlowTest.run()
            return
        }

        if WindowTest.isEnabled {
            WindowTest.run()
            return
        }

        if HotKeyTest.isEnabled {
            HotKeyTest.run()
            return
        }

        if SnapshotTool.isEnabled {
            SnapshotTool.run()
            return
        }

        setupMainMenu()
        applyDockPreference()
        setupStatusItem()
        registerHotKeys(showErrors: false)
        startConflictMonitorIfNeeded()
        beginHotKeyVerification()

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { [weak self] in
            guard let self else { return }
            // 首次启动权限由 onboarding 第 2 步引导，不在应用启动时自动弹系统授权。
            // 开发阶段每次启动展示 onboarding，流程定稿后再恢复为 Prefs.didOnboard 判断。
            self.showOnboarding()
            // ToolbarTuning.shared.show()
        }
    }

    private func showOnboarding() {
        if onboardingController == nil { onboardingController = OnboardingWindowController() }
        onboardingController?.onHotKeyRefresh = { [weak self] in
            guard let self, InputPermission.isGranted else { return }
            self.registerHotKeys(showErrors: false)
            self.beginHotKeyVerification()
        }
        onboardingController?.showWindow(nil)
        onboardingController?.window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    // MARK: - 主菜单与 Dock

    private func applyDockPreference() {
        NSApp.setActivationPolicy(Prefs.showDockIcon ? .regular : .accessory)
    }

    private func setupMainMenu() {
        let mainMenu = NSMenu()

        let appItem = NSMenuItem()
        mainMenu.addItem(appItem)
        let appMenu = NSMenu()
        appItem.submenu = appMenu

        appMenu.addItem(menuItem(Product.displayName, #selector(showAbout)))
        appMenu.addItem(.separator())
        appMenu.addItem(menuItem("设置…", #selector(openSettings)))
        // appMenu.addItem(menuItem("工具条调试…", #selector(openToolbarTuning)))
        appMenu.addItem(.separator())
        let quitItem = menuItem("退出 Perch", #selector(quit))
        quitItem.keyEquivalent = "q"
        appMenu.addItem(quitItem)

        let windowItem = NSMenuItem()
        mainMenu.addItem(windowItem)
        let windowMenu = NSMenu(title: "窗口")
        windowItem.submenu = windowMenu
        windowMenu.addItem(NSMenuItem(
            title: "最小化",
            action: #selector(NSWindow.performMiniaturize(_:)),
            keyEquivalent: "m"
        ))
        windowMenu.addItem(NSMenuItem(
            title: "关闭",
            action: #selector(NSWindow.performClose(_:)),
            keyEquivalent: "w"
        ))
        NSApp.windowsMenu = windowMenu

        NSApp.mainMenu = mainMenu
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag { showSettings() }
        return true
    }

    // MARK: - 菜单栏

    private func setupStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = item.button {
            // 菜单栏图标同样取自 Tabler（screenshot），作为模板图自动适配深浅色。
            let image = TablerIcon.appIcon.image(pointSize: 18)
                ?? NSImage(systemSymbolName: "camera.viewfinder", accessibilityDescription: "Perch")
            image?.isTemplate = true
            button.image = image
            button.toolTip = "Perch 截图"
        }

        let menu = NSMenu()
        menu.addItem(menuItem("区域截图", #selector(menuCaptureRegion)))
        menu.addItem(menuItem("窗口截图", #selector(menuCaptureWindow)))
        menu.addItem(menuItem("全屏截图", #selector(menuCaptureFullScreen)))
        menu.addItem(menuItem("文字识别 OCR", #selector(menuCaptureOCR)))
        menu.addItem(menuItem("快捷贴图", #selector(menuPinClipboard)))
        let fastItem = menuItem("快速截图（直接复制）", #selector(toggleFastCapture))
        fastItem.state = Prefs.fastCapture ? .on : .off
        menu.addItem(fastItem)
        fastCaptureItem = fastItem
        menu.addItem(.separator())
        menu.addItem(menuItem("设置…", #selector(openSettings)))
        // menu.addItem(menuItem("工具条调试…", #selector(openToolbarTuning)))
        menu.addItem(menuItem("打开屏幕录制设置", #selector(openPermissionSettings)))
        menu.addItem(menuItem("打开输入监控设置", #selector(openInputPermissionSettings)))
        menu.addItem(.separator())
        menu.addItem(menuItem(Product.displayName, #selector(showAbout)))
        menu.addItem(menuItem("退出 Perch", #selector(quit)))

        item.menu = menu
        statusItem = item
    }

    private func menuItem(_ title: String, _ action: Selector) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
        item.target = self
        return item
    }


    // @objc private func openToolbarTuning() { ToolbarTuning.shared.show() }
    @objc private func menuCaptureRegion() { coordinator.captureRegion() }
    @objc private func menuCaptureWindow() { coordinator.captureWindow() }
    @objc private func menuCaptureFullScreen() { coordinator.captureFullScreen() }
    @objc private func menuCaptureOCR() { coordinator.captureOCR() }
    @objc private func menuPinClipboard() { coordinator.pinClipboard() }
    @objc private func openPermissionSettings() { ScreenPermission.openSystemSettings() }

    @objc private func openInputPermissionSettings() {
        InputPermission.openSystemSettings()
    }

    @objc private func toggleFastCapture(_ sender: NSMenuItem) {
        Prefs.fastCapture.toggle()
        if Prefs.fastCapture { Prefs.copyAfterCapture = true }
        syncFastCaptureMenu()
        settingsController?.updateFastCapture(Prefs.fastCapture)
    }

    private func syncFastCaptureMenu() {
        fastCaptureItem?.state = Prefs.fastCapture ? .on : .off
    }

    @objc private func quit() {
        NSApp.terminate(nil)
    }

    @objc private func showAbout() {
        let alert = NSAlert()
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0"
        alert.messageText = "\(Product.displayName) \(version)"
        alert.informativeText = Localization.text("原生 macOS 截图与标注工具。\nScreenCaptureKit + AppKit，无第三方依赖。", "Native macOS capture and annotation tool.\nScreenCaptureKit + AppKit, no third-party runtime dependencies.")
        alert.addButton(withTitle: "好")
        NSApp.activate(ignoringOtherApps: true)
        alert.runModal()
    }

    // MARK: - 设置

    @objc private func openSettings() {
        showSettings()
    }

    private func showSettings() {
        if settingsController == nil {
            let controller = SettingsWindowController()
            controller.onHotKeysChanged = { [weak self] in
                guard let self, !self.isRecordingHotKey else { return }
                self.startConflictMonitorIfNeeded()
                self.registerHotKeys(showErrors: false)
                self.beginHotKeyVerification()
            }
            controller.onRecordingChanged = { [weak self] recording in
                guard let self else { return }
                self.isRecordingHotKey = recording
                if recording {
                    // 录制时先注销全局热键，否则按到旧组合会被 Carbon 截走。
                    HotKeyCenter.shared.unregisterAll()
                } else {
                    self.registerHotKeys(showErrors: false)
                }
            }
            controller.onFastCaptureChanged = { [weak self] in
                self?.syncFastCaptureMenu()
            }
            controller.onClose = { [weak self] in
                self?.settingsController = nil
            }
            NotificationCenter.default.addObserver(forName: Localization.didChange, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    self.settingsController?.close()
                    self.settingsController = SettingsWindowController()
                    self.settingsController?.showWindow(nil)
                }
            }
            controller.updateHotKeyStates(hotKeyStates)
            settingsController = controller
        }
        startConflictMonitorIfNeeded()
        settingsController?.showWindow(nil)
        settingsController?.window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    // MARK: - 快捷键

    private func startConflictMonitorIfNeeded() {
        guard InputPermission.isGranted else { return }
        HotKeyConflictMonitor.shared.onKeyObserved = { [weak self] combo, timestamp in
            self?.handleObservedKey(combo, timestamp: timestamp)
        }
        _ = HotKeyConflictMonitor.shared.start()
    }

    private func slot(for combo: KeyCombo) -> HotKeySlot? {
        if combo == Prefs.regionHotKey { return .region }
        if combo == Prefs.windowHotKey { return .window }
        if combo == Prefs.fullscreenHotKey { return .fullscreen }
        if combo == Prefs.ocrHotKey { return .ocr }
        if combo == Prefs.pinHotKey { return .pin }
        return nil
    }

    private func noteHotKeyFired(_ slot: HotKeySlot, combo: KeyCombo) {
        lastHotKeyFire[slot] = Date()
        if hotKeyStates[slot] == .awaitingVerification || hotKeyStates[slot] == .permissionRequired || hotKeyStates[slot] == .noResponse {
            hotKeyVerificationDeadline.removeValue(forKey: slot)
            hotKeyStates[slot] = SystemHotKeys.isTaken(combo) ? .systemConflict : .verified
            settingsController?.updateHotKeyStates(hotKeyStates)
        }
    }

    private func handleObservedKey(_ combo: KeyCombo, timestamp: TimeInterval) {
        guard !isRecordingHotKey, let slot = slot(for: combo) else { return }
        if slot != .pin, hotKeyStates[slot] == .registered || hotKeyStates[slot] == .verified || hotKeyStates[slot] == .awaitingVerification || hotKeyStates[slot] == .noResponse {
            HotKeyCenter.shared.dispatchObserved(combo, timestamp: timestamp)
        }

        // 只有处于真实验证窗口时，才把“看到按键但未收到 Carbon 事件”标记为无响应。
        guard hotKeyStates[slot] == .awaitingVerification else { return }
        let observedAt = Date()
        hotKeyVerificationDeadline[slot] = observedAt.addingTimeInterval(0.8)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { [weak self] in
            guard let self, self.hotKeyStates[slot] == .awaitingVerification else { return }
            guard self.hotKeyVerificationDeadline[slot].map({ $0 <= Date() }) == true else { return }
            if let fired = self.lastHotKeyFire[slot], abs(fired.timeIntervalSince(observedAt)) < 0.6 {
                return
            }
            self.hotKeyStates[slot] = .noResponse
            self.settingsController?.updateHotKeyStates(self.hotKeyStates)
        }
    }

    private func registerHotKeys(showErrors: Bool) {
        HotKeyCenter.shared.unregisterAll()
        var failures: [String] = []
        var states: [HotKeySlot: HotKeyState] = [:]

        func record(_ slot: HotKeySlot, _ combo: KeyCombo, _ token: UInt32?, _ name: String) {
            guard combo.isValid else { return }
            if token == nil {
                states[slot] = .failed
                failures.append("\(name) · \(combo.display)")
            } else if SystemHotKeys.isTaken(combo) {
                states[slot] = .systemConflict
                failures.append("\(name) · \(combo.display)（与系统快捷键冲突）")
            } else {
                states[slot] = .registered
            }
        }

        let regionCombo = Prefs.regionHotKey
        let region = HotKeyCenter.shared.register(regionCombo, handler: { [weak self] in
            self?.noteHotKeyFired(.region, combo: regionCombo)
            self?.coordinator.captureRegion()
        })
        record(.region, regionCombo, region, "区域截图")

        let windowCombo = Prefs.windowHotKey
        let window = HotKeyCenter.shared.register(windowCombo, handler: { [weak self] in
            self?.noteHotKeyFired(.window, combo: windowCombo)
            self?.coordinator.captureWindow()
        })
        record(.window, windowCombo, window, "窗口截图")

        let fullscreenCombo = Prefs.fullscreenHotKey
        let fullscreen = HotKeyCenter.shared.register(fullscreenCombo, handler: { [weak self] in
            self?.noteHotKeyFired(.fullscreen, combo: fullscreenCombo)
            self?.coordinator.captureFullScreen()
        })
        record(.fullscreen, fullscreenCombo, fullscreen, "全屏截图")

        let ocrCombo = Prefs.ocrHotKey
        let ocr = HotKeyCenter.shared.register(ocrCombo, handler: { [weak self] in
            self?.noteHotKeyFired(.ocr, combo: ocrCombo)
            self?.coordinator.captureOCR()
        })
        record(.ocr, ocrCombo, ocr, "文字识别")

        let pinCombo = Prefs.pinHotKey
        let pin = HotKeyCenter.shared.register(pinCombo, handler: { [weak self] in
            self?.noteHotKeyFired(.pin, combo: pinCombo)
            self?.coordinator.pinClipboard()
        })
        record(.pin, pinCombo, pin, "快捷贴图")

        // Carbon 注册成功不等于用户实际可用；先显示待验证，直到该组合真正触发本应用回调。
        for slot in HotKeySlot.allCases where states[slot] == .registered {
            states[slot] = .awaitingVerification
        }
        hotKeyStates = states
        settingsController?.updateHotKeyStates(states)

        guard showErrors, !failures.isEmpty else { return }

        let alert = NSAlert()
        alert.messageText = "快捷键不可用"
        alert.informativeText = "以下组合注册失败或与系统快捷键冲突：\n\n" + failures.joined(separator: "\n") + "\n\n请换一个组合。"
        alert.addButton(withTitle: "好")
        NSApp.activate(ignoringOtherApps: true)
        alert.runModal()
    }

    private func beginHotKeyVerification() {
        guard InputPermission.isGranted else {
            for slot in HotKeySlot.allCases where hotKeyStates[slot] == .awaitingVerification {
                hotKeyStates[slot] = .permissionRequired
            }
            settingsController?.updateHotKeyStates(hotKeyStates)
            return
        }
        hotKeyVerificationDeadline.removeAll()
        for slot in HotKeySlot.allCases where hotKeyStates[slot] == .awaitingVerification {
            hotKeyVerificationDeadline[slot] = Date().addingTimeInterval(30)
        }
        settingsController?.updateHotKeyStates(hotKeyStates)
    }

    // MARK: - 权限引导

    private func requestPermissionIfNeeded() {
        guard !ScreenPermission.isGranted else { return }
        ScreenPermission.request()
        if !ScreenPermission.isGranted {
            showSettings()
        }
    }
}
