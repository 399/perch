import AppKit
import CoreGraphics
import ScreenCaptureKit

enum CaptureError: LocalizedError {
    case permissionDenied
    case displayNotFound
    case windowNotFound
    case imageUnavailable
    case underlying(String)

    static func from(_ error: Error) -> CaptureError {
        if let stream = error as? SCStreamError, stream.code == .userDeclined { return .permissionDenied }
        return .underlying(error.localizedDescription)
    }

    var errorDescription: String? {
        switch self {
        case .permissionDenied:
            return L("capture.denied")
        case .displayNotFound:
            return L("capture.display")
        case .windowNotFound:
            return L("capture.window")
        case .imageUnavailable:
            return L("capture.image")
        case .underlying(let message):
            return L("capture.failure", message)
        }
    }
}

extension NSScreen {
    var displayID: CGDirectDisplayID {
        (deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value ?? 0
    }

    var pixelScale: CGFloat {
        backingScaleFactor
    }

    static var screenUnderMouse: NSScreen? {
        let point = NSEvent.mouseLocation
        return screens.first { $0.frame.contains(point) } ?? main
    }

    static func screen(containing rect: CGRect) -> NSScreen? {
        let center = CGPoint(x: rect.midX, y: rect.midY)
        return screens.first { $0.frame.contains(center) } ?? screens.first { $0.frame.intersects(rect) }
    }
}

enum ScreenCapturer {
    private static func shareableContent() async throws -> SCShareableContent {
        guard ScreenPermission.isGranted else { throw CaptureError.permissionDenied }
        do {
            return try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
        } catch {
            throw CaptureError.from(error)
        }
    }

    /// 只在一次选区冻结期间共享列表。查询失败时，下一块屏仍可重新查询。
    @MainActor
    static func captureScreens(_ screens: [NSScreen]) async throws -> [CGDirectDisplayID: CGImage] {
        var images: [CGDirectDisplayID: CGImage] = [:]
        var content: SCShareableContent?
        for screen in screens {
            do {
                if content == nil { content = try await shareableContent() }
                guard let content else { continue }
                images[screen.displayID] = try await captureScreen(screen, content: content)
            } catch CaptureError.permissionDenied {
                throw CaptureError.permissionDenied
            } catch {
                // 单屏失败时仍允许选择，确认选区后重新采集该屏。
                continue
            }
        }
        return images
    }

    /// 采集整块显示器，输出 Retina 原生像素尺寸。
    static func captureScreen(_ screen: NSScreen) async throws -> CGImage {
        let content = try await shareableContent()
        return try await captureScreen(screen, content: content)
    }

    private static func captureScreen(_ screen: NSScreen, content: SCShareableContent) async throws -> CGImage {
        guard let display = content.displays.first(where: { $0.displayID == screen.displayID }) else {
            throw CaptureError.displayNotFound
        }

        // 恢复调试面板时排除它，避免截进画面。
        /*
        let excluded = content.windows.filter {
            $0.owningApplication?.processID == ProcessInfo.processInfo.processIdentifier && $0.title == "工具条调试"
        }
        let filter = SCContentFilter(display: display, excludingWindows: excluded)
        */
        let filter = SCContentFilter(display: display, excludingWindows: [])
        if #available(macOS 14.2, *) { filter.includeMenuBar = true }
        let config = SCStreamConfiguration()
        // CGDisplayPixelsWide 在缩放模式下会返回 point 尺寸；用 display mode 才是真正的像素尺寸。
        let mode = CGDisplayCopyDisplayMode(screen.displayID)
        config.width = mode?.pixelWidth ?? Int((screen.frame.width * screen.backingScaleFactor).rounded())
        config.height = mode?.pixelHeight ?? Int((screen.frame.height * screen.backingScaleFactor).rounded())
        config.showsCursor = false
        config.captureResolution = .best
        config.scalesToFit = false

        do {
            return try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: config)
        } catch {
            throw CaptureError.from(error)
        }
    }

    /// 采集单个窗口（不含本应用窗口）。
    static func captureWindow(id: CGWindowID, scale: CGFloat) async throws -> CGImage {
        let content = try await shareableContent()

        guard let window = content.windows.first(where: { $0.windowID == id }) else {
            throw CaptureError.windowNotFound
        }

        let filter = SCContentFilter(desktopIndependentWindow: window)
        let config = SCStreamConfiguration()
        config.width = max(1, Int((window.frame.width * scale).rounded()))
        config.height = max(1, Int((window.frame.height * scale).rounded()))
        config.showsCursor = false
        config.captureResolution = .best
        config.scalesToFit = true
        config.ignoreShadowsSingleWindow = true

        do {
            return try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: config)
        } catch {
            throw CaptureError.from(error)
        }
    }

    /// 按屏幕 point 坐标裁剪，自动处理 Retina 缩放与 y 轴翻转。
    static func crop(_ image: CGImage, selection: CGRect, screenFrame: CGRect) -> CGImage? {
        guard screenFrame.width > 0, screenFrame.height > 0 else { return nil }
        let sx = CGFloat(image.width) / screenFrame.width
        let sy = CGFloat(image.height) / screenFrame.height

        let raw = CGRect(
            x: (selection.minX - screenFrame.minX) * sx,
            y: (screenFrame.maxY - selection.maxY) * sy,
            width: selection.width * sx,
            height: selection.height * sy
        ).integral

        let bounds = CGRect(x: 0, y: 0, width: image.width, height: image.height)
        let clipped = raw.intersection(bounds)
        guard clipped.width >= 1, clipped.height >= 1 else { return nil }
        return image.cropping(to: clipped)
    }
}
