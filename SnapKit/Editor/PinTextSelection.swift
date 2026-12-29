import AppKit
import VisionKit

/// 只在已识别文字上接管鼠标；背景、滚轮和贴图菜单仍由画布处理。
@MainActor
final class PinTextSelection: NSView {
    private static let analyzer = ImageAnalyzer()
    let overlay = ImageAnalysisOverlayView(frame: .zero)
    private(set) var analysisTask: Task<Void, Never>?

    init?(canvas: InlineCanvasView) {
        guard ImageAnalyzer.isSupported else { return nil }
        super.init(frame: canvas.imageRect)
        overlay.frame = bounds
        overlay.autoresizingMask = [.width, .height]
        overlay.preferredInteractionTypes = .textSelection
        overlay.setSupplementaryInterfaceHidden(true, animated: false)
        addSubview(overlay)
        canvas.addSubview(self, positioned: .below, relativeTo: nil)
        update(canvas)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    func update(_ canvas: InlineCanvasView, changed: Bool = false) {
        if changed {
            analysisTask?.cancel()
            analysisTask = nil
            overlay.resetSelection()
            overlay.analysis = nil
        }
        isHidden = canvas.tool != .select || canvas.isEditingText
        if isHidden {
            overlay.resetSelection()
            return
        }
        guard analysisTask == nil else { return }
        analysisTask = Task { [weak self, weak canvas] in
            // 只分析最终可见内容，绝不把被马赛克遮住的原文交给选区。
            guard let canvas, !Task.isCancelled,
                  let image = ImageExporter.render(image: canvas.sourceImage, annotations: canvas.annotations) else { return }
            let config = ImageAnalyzer.Configuration([.text])
            let result = try? await Self.analyzer.analyze(image, orientation: .up, configuration: config)
            guard let self, !Task.isCancelled else { return }
            if let result, result.hasResults(for: .text) {
                self.overlay.analysis = result
                self.overlay.setSupplementaryInterfaceHidden(true, animated: false)
                self.window?.invalidateCursorRects(for: self.overlay)
            }
        }
    }

    func stop() {
        analysisTask?.cancel()
        analysisTask = nil
        overlay.analysis = nil
        removeFromSuperview()
    }

    func containsText(at point: CGPoint) -> Bool {
        !isHidden && frame.contains(point) && overlay.hasText(at: overlay.convert(point, from: superview))
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        guard containsText(at: point) else { return nil }
        // 满屏文字时也可以按住 Option 从文字上拖动贴图。
        if NSApp.currentEvent?.modifierFlags.contains(.option) == true { return nil }
        switch NSApp.currentEvent?.type {
        case .scrollWheel, .rightMouseDown, .rightMouseUp: return nil
        default: return super.hitTest(point)
        }
    }

    @discardableResult
    func deselect() -> Bool {
        guard overlay.hasActiveTextSelection else { return false }
        overlay.resetSelection()
        return true
    }
}
