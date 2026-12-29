import AppKit

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var statusItem: NSStatusItem?
    private let coordinator = CaptureCoordinator()
    private var settingsController: SettingsWindowController?
    private var onboardingController: OnboardingWindowController?
    private let shortcuts = ShortcutController()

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

        NotificationCenter.default.addObserver(self, selector: #selector(languageChanged),
                                               name: Localization.didChange, object: nil)
        setupStatusItem()
        shortcuts.onUpdate = { [weak self] in
            guard let self else { return }
            self.settingsController?.updateHotKeyStates(self.shortcuts.states)
            self.onboardingController?.updateStatus()
        }
        if Prefs.didOnboard {
            startApp()
        } else {
            setupMainMenu()
            showOnboarding(.firstRun)
        }
    }

    private func showOnboarding(_ mode: OnboardingWindowController.Mode) {
        if let existing = onboardingController {
            existing.window?.makeKeyAndOrderFront(nil)
            return
        }
        let previousFrame = settingsController?.window?.frame
        settingsController?.close()
        let controller = OnboardingWindowController(shortcuts: shortcuts, mode: mode)
        onboardingController = controller
        controller.onClose = { [weak self] in
            guard let self else { return }
            self.onboardingController = nil
            switch mode {
            case .firstRun:
                if Prefs.didOnboard { self.startApp() }
                else { NSApp.terminate(nil) }
            case .replay:
                self.showSettings(about: true)
                if let frame = previousFrame {
                    self.settingsController?.window?.setFrameTopLeftPoint(NSPoint(x: frame.minX, y: frame.maxY))
                }
            }
        }
        controller.showWindow(nil)
        controller.window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    private func startApp() {
        setupMainMenu()
        shortcuts.onPress = { [weak self] slot in
            guard let self, self.onboardingController?.isTesting(slot) != true else { return }
            switch slot {
            case .region: self.coordinator.captureRegion()
            case .window: self.coordinator.captureWindow()
            case .fullscreen: self.coordinator.captureFullScreen()
            case .ocr: self.coordinator.captureOCR()
            case .pin: self.coordinator.pinClipboard()
            }
        }
        shortcuts.activate()
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        if onboardingController == nil { PermissionGuide.dismiss() }
        refreshLoginState()
        guard Prefs.didOnboard else { return }
        shortcuts.updateMonitoring()
        settingsController?.refreshPermissions()
    }

    @objc private func languageChanged() {
        setupMainMenu()
        setupStatusItem()
        guard Prefs.didOnboard else { return }
        if let old = settingsController, let frame = old.window?.frame {
            old.close()
            showSettings()
            settingsController?.window?.setFrameTopLeftPoint(NSPoint(x: frame.minX, y: frame.maxY))
        }
    }

    // MARK: - 主菜单

    private func setupMainMenu() {
        let mainMenu = NSMenu()

        let appItem = NSMenuItem()
        mainMenu.addItem(appItem)
        let appMenu = NSMenu()
        appItem.submenu = appMenu

        appMenu.addItem(menuItem(Product.displayName, #selector(showAbout)))
        if Prefs.didOnboard {
            appMenu.addItem(.separator())
            appMenu.addItem(menuItem(L("settings.open"), #selector(openSettings)))
        }
        appMenu.addItem(.separator())
        let quitItem = menuItem(L("quit"), #selector(quit))
        quitItem.keyEquivalent = "q"
        appMenu.addItem(quitItem)

        if Prefs.didOnboard {
            let capture = NSMenuItem()
            let menu = NSMenu(title: L("capture"))
            menu.addItem(menuItem(L("region"), #selector(menuCaptureRegion)))
            menu.addItem(menuItem(L("window.capture"), #selector(menuCaptureWindow)))
            menu.addItem(menuItem(L("fullscreen"), #selector(menuCaptureFullScreen)))
            menu.addItem(menuItem(L("menu.ocr"), #selector(menuCaptureOCR)))
            menu.addItem(menuItem(L("pin"), #selector(menuPinClipboard)))
            capture.submenu = menu
            mainMenu.addItem(capture)
        }

        let windowItem = NSMenuItem()
        mainMenu.addItem(windowItem)
        let windowMenu = NSMenu(title: L("window"))
        windowItem.submenu = windowMenu
        windowMenu.addItem(NSMenuItem(
            title: L("minimize"),
            action: #selector(NSWindow.performMiniaturize(_:)),
            keyEquivalent: "m"
        ))
        windowMenu.addItem(NSMenuItem(
            title: L("close"),
            action: #selector(NSWindow.performClose(_:)),
            keyEquivalent: "w"
        ))
        NSApp.windowsMenu = windowMenu

        NSApp.mainMenu = mainMenu
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if let onboardingController {
            onboardingController.window?.makeKeyAndOrderFront(nil)
        } else if !flag && Prefs.didOnboard {
            showSettings()
        }
        return true
    }

    // MARK: - 菜单栏

    private func setupStatusItem() {
        let item = statusItem ?? NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.button?.image = Product.statusIcon
        item.button?.toolTip = Product.name
        item.button?.setAccessibilityLabel(Product.name)
        item.menu = makeStatusMenu()
        statusItem = item
    }

    func makeStatusMenu() -> NSMenu {
        let menu = NSMenu()
        menu.delegate = self
        menu.addItem(menuItem(L("status.login"), #selector(toggleLogin(_:))))
        menu.addItem(menuItem(L("settings"), #selector(openSettings)))
        menu.addItem(.separator())
        menu.addItem(menuItem(L("status.quit"), #selector(quit)))
        menuNeedsUpdate(menu)
        return menu
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.items.first { $0.action == #selector(toggleLogin(_:)) }?.state = Prefs.launchAtLogin ? .on : .off
    }

    @objc private func toggleLogin(_ sender: NSMenuItem) {
        SettingsActions.setLaunchAtLogin(!Prefs.launchAtLogin)
        sender.state = Prefs.launchAtLogin ? .on : .off
        refreshLoginState()
    }

    private func refreshLoginState() {
        settingsController?.refreshLoginState()
        onboardingController?.refreshLoginState()
    }

    private func menuItem(_ title: String, _ action: Selector) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
        item.target = self
        return item
    }


    @objc private func menuCaptureRegion() { coordinator.captureRegion() }
    @objc private func menuCaptureWindow() { coordinator.captureWindow() }
    @objc private func menuCaptureFullScreen() { coordinator.captureFullScreen() }
    @objc private func menuCaptureOCR() { coordinator.captureOCR() }
    @objc private func menuPinClipboard() { coordinator.pinClipboard() }
    @objc private func quit() {
        NSApp.terminate(nil)
    }

    @objc private func showAbout() {
        if Prefs.didOnboard {
            showSettings(about: true)
            return
        }
        let alert = NSAlert()
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0.5"
        alert.messageText = "\(Product.displayName) \(version)"
        alert.informativeText = L("about.detail")
        alert.addButton(withTitle: L("ok"))
        NSApp.activate(ignoringOtherApps: true)
        alert.runModal()
    }

    // MARK: - 设置

    @objc private func openSettings() {
        showSettings()
    }

    func showSettings(about: Bool = false) {
        if let onboardingController {
            onboardingController.window?.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }
        if settingsController == nil {
            NSApp.setActivationPolicy(.regular)
            let controller = SettingsWindowController(shortcuts: shortcuts)
            controller.onShowOnboarding = { [weak self] in self?.showOnboarding(.replay) }
            controller.onClose = { [weak self] in
                self?.settingsController = nil
                NSApp.setActivationPolicy(.accessory)
            }
            controller.updateHotKeyStates(shortcuts.states)
            settingsController = controller
        }
        if about { settingsController?.selectAbout() }
        settingsController?.showWindow(nil)
        settingsController?.window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }
}
