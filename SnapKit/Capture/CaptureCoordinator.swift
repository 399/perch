import AppKit

@MainActor
final class CaptureCoordinator {
    private weak var trackingMenu: NSMenu?
    private var selection: SelectionSession?

    init() {
        NotificationCenter.default.addObserver(self, selector: #selector(menuTracking(_:)),
            name: NSMenu.didBeginTrackingNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(menuTracking(_:)),
            name: NSMenu.didEndTrackingNotification, object: nil)
    }

    @objc private func menuTracking(_ note: Notification) {
        guard let menu = note.object as? NSMenu else { return }
        if note.name == NSMenu.didBeginTrackingNotification {
            if trackingMenu == nil { trackingMenu = menu }
        } else if trackingMenu === menu {
            trackingMenu = nil
        }
    }
    private var isPreparingSelection = false
    private let editors = EditorCoordinator()
    private let ocrHUD = OCRResultHUD()

    // MARK: - 入口

    func captureRegion() {
        startSelection(mode: .region)
    }

    func captureWindow() {
        startSelection(mode: .window)
    }

    func captureOCR() {
        startSelection(mode: .ocr)
    }

    /// 把剪贴板里的图片（或文字渲染成的图片）直接钉在指针附近。
    func pinClipboard() {
        guard let pin = ClipboardPin.read() else {
            if let screen = NSScreen.screenUnderMouse ?? NSScreen.main {
                let point = NSEvent.mouseLocation
                ocrHUD.show(
                    "剪贴板里没有图片或文字",
                    success: false,
                    near: CGRect(x: point.x - 1, y: point.y - 1, width: 2, height: 2),
                    on: screen
                )
            }
            return
        }

        guard let screen = NSScreen.screenUnderMouse ?? NSScreen.main else { return }
        let visible = screen.visibleFrame
        let image = pin.image
        let size = pin.displaySize(on: screen)

        let mouse = NSEvent.mouseLocation
        var origin = CGPoint(x: mouse.x - size.width / 2, y: mouse.y - size.height / 2)
        origin.x = min(max(visible.minX + 12, origin.x), visible.maxX - size.width - 12)
        origin.y = min(max(visible.minY + 12, origin.y), visible.maxY - size.height - 12)
        let rect = CGRect(origin: origin, size: size)
        editors.show(image: image, screen: screen, captureRect: rect)
    }

    func captureFullScreen() {
        guard ensurePermission() else { return }
        guard let screen = NSScreen.screenUnderMouse else { return }

        Task { @MainActor in
            do {
                let image = try await ScreenCapturer.captureScreen(screen)
                self.trackingMenu?.cancelTrackingWithoutAnimation()
                self.deliverCapture(image, screen: screen, captureRect: screen.frame)
            } catch {
                present(error)
            }
        }
    }

    // MARK: - 选区

    private func startSelection(mode: SelectionMode) {
        guard ensurePermission() else { return }
        guard selection == nil, !isPreparingSelection else { return }
        isPreparingSelection = true

        // 先冻结屏幕再铺遮罩：取色和最终裁剪都基于同一张图，也不会把蒙层截进去。
        Task { @MainActor in
            let images = await ScreenCapturer.captureScreens(NSScreen.screens)
            self.isPreparingSelection = false
            guard self.selection == nil else { return }
            // 先保留菜单和悬停状态，再结束本应用菜单的鼠标跟踪。
            self.trackingMenu?.cancelTrackingWithoutAnimation()
            self.beginSelection(mode: mode, images: images)
        }
    }

    private func beginSelection(mode: SelectionMode, images: [CGDirectDisplayID: CGImage]) {
        let session = SelectionSession(mode: mode)
        selection = session

        session.onRegion = { [weak self] rect, screen, frozen in
            guard let self else { return }
            self.selection = nil
            Task { @MainActor in
                if mode == .ocr {
                    await self.presentOCR(rect, screen: screen, frozen: frozen)
                } else {
                    await self.presentRegion(rect, screen: screen, frozen: frozen)
                }
            }
        }

        session.onWindow = { [weak self] hit, screen in
            guard let self else { return }
            self.selection = nil
            Task { @MainActor in
                if mode == .ocr {
                    await self.presentWindowOCR(hit, screen: screen)
                } else {
                    await self.presentWindow(hit, screen: screen)
                }
            }
        }

        session.onCancel = { [weak self] in
            self?.selection = nil
        }

        session.begin(images: images)
    }

    private func presentOCR(_ rect: CGRect, screen: NSScreen, frozen: CGImage?) async {
        let full: CGImage
        if let frozen {
            full = frozen
        } else {
            // 等透明选区窗口真正消失，再抓屏幕，避免把选框画进 OCR 图。
            try? await Task.sleep(nanoseconds: 120_000_000)
            do {
                full = try await ScreenCapturer.captureScreen(screen)
            } catch {
                ocrHUD.show("识别失败，请重试", success: false, near: rect, on: screen)
                return
            }
        }

        guard let cropped = ScreenCapturer.crop(full, selection: rect, screenFrame: screen.frame) else {
            ocrHUD.show("识别失败，请重试", success: false, near: rect, on: screen)
            return
        }
        await recognizeAndCopy(cropped, near: rect, on: screen)
    }

    private func presentWindowOCR(_ hit: WindowHit, screen: NSScreen) async {
        try? await Task.sleep(nanoseconds: 120_000_000)
        do {
            let image = try await ScreenCapturer.captureWindow(
                id: hit.windowID,
                scale: screen.backingScaleFactor
            )
            await recognizeAndCopy(image, near: hit.frame, on: screen)
        } catch {
            ocrHUD.show("识别失败，请重试", success: false, near: hit.frame, on: screen)
        }
    }

    private func recognizeAndCopy(_ image: CGImage, near rect: CGRect, on screen: NSScreen) async {
        let text = await Task.detached(priority: .userInitiated) {
            TextRecognizer.recognize(image)
        }.value

        guard !text.isEmpty else {
            NSSound.beep()
            ocrHUD.show("未识别到文字", success: false, near: rect, on: screen)
            return
        }

        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)
        let lineCount = text.split(separator: "\n").count
        ocrHUD.show("已识别 \(lineCount) 行，已复制", success: true, near: rect, on: screen)
    }

    private func presentRegion(_ rect: CGRect, screen: NSScreen, frozen: CGImage?) async {
        if let frozen {
            guard let cropped = ScreenCapturer.crop(frozen, selection: rect, screenFrame: screen.frame) else {
                present(CaptureError.imageUnavailable)
                return
            }
            deliverCapture(cropped, screen: screen, captureRect: rect)
            return
        }

        // 没有冻结图时退回实时采集；等遮罩窗口真正消失，避免把暗色蒙层截进图里。
        try? await Task.sleep(nanoseconds: 120_000_000)

        do {
            let full = try await ScreenCapturer.captureScreen(screen)
            guard let cropped = ScreenCapturer.crop(full, selection: rect, screenFrame: screen.frame) else {
                throw CaptureError.imageUnavailable
            }
            deliverCapture(cropped, screen: screen, captureRect: rect)
        } catch {
            present(error)
        }
    }

    private func presentWindow(_ hit: WindowHit, screen: NSScreen) async {
        try? await Task.sleep(nanoseconds: 120_000_000)

        do {
            let image = try await ScreenCapturer.captureWindow(id: hit.windowID, scale: screen.backingScaleFactor)
            deliverCapture(image, screen: screen, captureRect: hit.frame)
        } catch {
            present(error)
        }
    }

    /// 当前编辑浮层数量；供诊断/测试使用。
    var editorCount: Int { editors.count }

    /// 按快捷截图/复制/保存偏好执行：显示浮层、复制到剪贴板、自动保存，可同时发生。
    func deliverCapture(_ image: CGImage, screen: NSScreen, captureRect: CGRect) {
        if Prefs.copyAfterCapture {
            ImageExporter.copyToPasteboard(image, pointSize: captureRect.size)
        }
        if Prefs.saveAfterCapture {
            autoSave(image, screen: screen, captureRect: captureRect)
        }
        if Prefs.showAfterCapture {
            editors.show(image: image, screen: screen, captureRect: captureRect)
        }
    }

    private func autoSave(_ image: CGImage, screen: NSScreen, captureRect: CGRect) {
        let directory = Prefs.effectiveSaveDirectory
        do {
            try FileManager.default.createDirectory(
                at: directory,
                withIntermediateDirectories: true
            )
            let url = directory.appendingPathComponent(ImageExporter.defaultFileName())
            try ImageExporter.save(
                image,
                to: url,
                format: Prefs.saveFormat,
                targetPointSize: Prefs.retinaDownscale ? captureRect.size : nil
            )
        } catch {
            ocrHUD.show(
                "自动保存失败：\(error.localizedDescription)",
                success: false,
                near: captureRect,
                on: screen
            )
        }
    }

    // MARK: - 权限与错误

    private func ensurePermission() -> Bool {
        if ScreenPermission.isGranted { return true }
        if ScreenPermission.request() { return true }
        ScreenPermission.explainAndOpenSettings()
        return false
    }

    private func present(_ error: Error) {
        if let captureError = error as? CaptureError, case .permissionDenied = captureError {
            ScreenPermission.explainAndOpenSettings()
            return
        }

        let alert = NSAlert()
        alert.messageText = "截图失败"
        alert.informativeText = error.localizedDescription
        alert.addButton(withTitle: "好")
        NSApp.activate(ignoringOtherApps: true)
        alert.runModal()
    }
}
