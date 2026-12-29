import AppKit
import Carbon.HIToolbox
import UniformTypeIdentifiers
import VisionKit

/// 开发期 UI 快照：不依赖屏幕录制权限，直接把窗口内容渲染成 PNG。
@MainActor
enum SnapshotTool {
    static var isEnabled: Bool {
        CommandLine.arguments.contains("--snapshot-ui") ||
        CommandLine.arguments.contains("--snapshot-ocr-hud") ||
        CommandLine.arguments.contains("--snapshot-pin") ||
        CommandLine.arguments.contains("--snapshot-annotation") ||
        CommandLine.arguments.contains("--snapshot-text-style") ||
        CommandLine.arguments.contains("--snapshot-text-input") ||
        CommandLine.arguments.contains("--snapshot-toolbar") ||
        CommandLine.arguments.contains("--snapshot-mosaic") ||
        CommandLine.arguments.contains("--icon-test") ||
        CommandLine.arguments.contains("--snapshot-inline") ||
        CommandLine.arguments.contains("--shortcut-recorder-test") ||
        CommandLine.arguments.contains("--snapshot-shortcuts-recording") ||
        CommandLine.arguments.contains("--snapshot-shortcuts-status") ||
        CommandLine.arguments.contains("--snapshot-settings") ||
        CommandLine.arguments.contains("--settings-test") ||
        CommandLine.arguments.contains("--editor-persistence-test") ||
        CommandLine.arguments.contains("--annotation-test") ||
        CommandLine.arguments.contains("--pin-window-test") ||
        CommandLine.arguments.contains("--fast-capture-test") ||
        CommandLine.arguments.contains("--selection-screen-test") ||
        CommandLine.arguments.contains("--pin-clipboard-test") ||
        CommandLine.arguments.contains("--snapshot-zoom")
    }

    static func run() {
        if CommandLine.arguments.contains("--snapshot-pin") {
            snapshotPin()
            return
        }
        if CommandLine.arguments.contains("--snapshot-annotation") {
            snapshotAnnotationSelection()
            return
        }
        if CommandLine.arguments.contains("--snapshot-text-style") {
            snapshotTextStyles()
            return
        }
        if CommandLine.arguments.contains("--icon-test") {
            iconTest()
            return
        }
        if CommandLine.arguments.contains("--snapshot-mosaic") {
            snapshotMosaicStyles()
            return
        }
        if CommandLine.arguments.contains("--settings-test") {
            settingsTest()
            return
        }
        if CommandLine.arguments.contains("--shortcut-recorder-test") {
            shortcutRecorderTest()
            return
        }
        if CommandLine.arguments.contains("--snapshot-shortcuts-recording") {
            snapshotShortcutRecording()
            return
        }
        if CommandLine.arguments.contains("--snapshot-shortcuts-status") {
            snapshotShortcutStatus()
            return
        }
        if CommandLine.arguments.contains("--snapshot-settings") {
            snapshotSettings()
            return
        }
        if CommandLine.arguments.contains("--snapshot-toolbar") {
            snapshotToolbarStates()
            return
        }
        if CommandLine.arguments.contains("--snapshot-text-input") {
            snapshotTextInput()
            return
        }
        if CommandLine.arguments.contains("--editor-persistence-test") {
            editorPersistenceTest()
            return
        }
        if CommandLine.arguments.contains("--annotation-test") {
            annotationEditingTest()
            return
        }
        if CommandLine.arguments.contains("--pin-window-test") {
            pinWindowTest()
            return
        }
        if CommandLine.arguments.contains("--fast-capture-test") {
            fastCaptureTest()
            return
        }
        if CommandLine.arguments.contains("--selection-screen-test") {
            selectionScreenTest()
            return
        }
        if CommandLine.arguments.contains("--pin-clipboard-test") {
            clipboardPinTest()
            return
        }
        if CommandLine.arguments.contains("--snapshot-zoom") {
            snapshotZoomStatus()
            return
        }
        if CommandLine.arguments.contains("--snapshot-ocr-hud") {
            snapshotOCRHUD()
            return
        }
        if CommandLine.arguments.contains("--snapshot-inline") {
            snapshotInline()
            return
        }
        if CommandLine.arguments.contains("--snapshot-selection") {
            snapshotSelection()
            return
        }

        let screen = NSScreen.main ?? NSScreen.screens[0]
        let image = demoImage()
        let rect = CGRect(
            x: screen.frame.midX - CGFloat(image.width) / 2,
            y: screen.frame.midY - CGFloat(image.height) / 2,
            width: CGFloat(image.width),
            height: CGFloat(image.height)
        )
        let editor = InlineEditorController(image: image, screen: screen, captureRect: rect)
        editor.showWindow(nil)

        let settings = SettingsWindowController()
        if CommandLine.arguments.contains("--snapshot-conflict") {
            settings.updateHotKeyStates([
                .region: .registered,
                .window: .systemConflict,
                .fullscreen: .noResponse
            ])
        }
        settings.showWindow(nil)

        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
            if let window = editor.window {
                snapshot(window, to: "/tmp/snapkit-inline-ui.png")
            }
            if let window = settings.window {
                snapshot(window, to: "/tmp/snapkit-settings-ui.png")
            }
            NSApp.terminate(nil)
        }
    }

    private static func findFontSizeField(in view: NSView) -> NSTextField? {
        if let field = view as? NSTextField,
           field.accessibilityLabel() == L("size.label") {
            return field
        }
        for subview in view.subviews {
            if let found = findFontSizeField(in: subview) { return found }
        }
        return nil
    }

    private static func annotationEditingTest() {
        var ok = true

        func makeCanvas() -> (NSWindow, InlineCanvasView) {
            let size = NSSize(width: 720, height: 480)
            let window = NSWindow(
                contentRect: NSRect(origin: .zero, size: size),
                styleMask: [.borderless],
                backing: .buffered,
                defer: false
            )
            let canvas = InlineCanvasView(
                image: demoImage(),
                imageRect: CGRect(x: 40, y: 40, width: 640, height: 400)
            )
            canvas.frame = CGRect(origin: .zero, size: size)
            window.contentView = canvas
            window.orderFrontRegardless()
            return (window, canvas)
        }

        func mouse(
            _ type: NSEvent.EventType,
            _ point: CGPoint,
            _ flags: NSEvent.ModifierFlags,
            _ window: NSWindow,
            clickCount: Int = 1
        ) -> NSEvent? {
            NSEvent.mouseEvent(
                with: type,
                location: point,
                modifierFlags: flags,
                timestamp: ProcessInfo.processInfo.systemUptime,
                windowNumber: window.windowNumber,
                context: nil,
                eventNumber: 0,
                clickCount: clickCount,
                pressure: 0.5
            )
        }

        var rectangle = Annotation(
            tool: .rectangle,
            start: CGPoint(x: 70, y: 90),
            end: CGPoint(x: 260, y: 230)
        )
        rectangle.color = .systemRed
        rectangle.lineWidth = 4

        // 同类型工具点击形状：选中并拖动。
        let (window, canvas) = makeCanvas()
        canvas.annotations = [rectangle]
        canvas.tool = .rectangle
        let center = canvas.viewPoint(forImagePoint: CGPoint(x: 70, y: 150))
        if let down = mouse(.leftMouseDown, center, [], window) {
            canvas.mouseDown(with: down)
        }
        ok = ok && canvas.selectedIndex == 0
        if let drag = mouse(.leftMouseDragged, CGPoint(x: center.x + 20, y: center.y + 10), [], window) {
            canvas.mouseDragged(with: drag)
        }
        if let up = mouse(.leftMouseUp, CGPoint(x: center.x + 20, y: center.y + 10), [], window) {
            canvas.mouseUp(with: up)
        }
        print("step1 selected=\(String(describing: canvas.selectedIndex)) start=\(canvas.annotations[0].start)")
        ok = ok && canvas.annotations[0].start.x > 70

        // 矩形左上控制点：拖动后改变边界，仍保持选中。
        let topLeft = canvas.viewPoint(forImagePoint: CGPoint(x: 110, y: 250))
        ok = ok && canvas.pointer(at: topLeft) === NSCursor.arrow
        if let down = mouse(.leftMouseDown, topLeft, [], window) {
            canvas.mouseDown(with: down)
        }
        let expandedTopLeft = canvas.viewPoint(forImagePoint: CGPoint(x: 60, y: 260))
        if let drag = mouse(.leftMouseDragged, expandedTopLeft, [], window) {
            canvas.mouseDragged(with: drag)
        }
        if let up = mouse(.leftMouseUp, expandedTopLeft, [], window) {
            canvas.mouseUp(with: up)
        }
        print("step1b rect=\(canvas.annotations[0].rect) selected=\(String(describing: canvas.selectedIndex))")
        ok = ok && canvas.annotations[0].rect.minX < 110 && canvas.annotations[0].rect.maxY > 250

        // 选中后滚轮改的是标注粗细，不是截图缩放。
        let beforeWidth = canvas.annotations[0].lineWidth
        canvas.adjustLineWidthForSnapshot(by: 1)
        print("step1b2 width=\(canvas.annotations[0].lineWidth) selected=\(String(describing: canvas.selectedIndex))")
        ok = ok && canvas.annotations[0].lineWidth > beforeWidth
        ok = ok && canvas.selectedIndex == 0
        window.close()

        // 箭头只使用两个端点控制点。
        let (arrowWindow, arrowCanvas) = makeCanvas()
        var arrow = Annotation(
            tool: .arrow,
            start: CGPoint(x: 100, y: 100),
            end: CGPoint(x: 300, y: 200)
        )
        arrow.color = .systemBlue
        arrow.lineWidth = 4
        arrowCanvas.annotations = [arrow]
        arrowCanvas.tool = .arrow
        let arrowBody = arrowCanvas.viewPoint(forImagePoint: CGPoint(x: 200, y: 150))
        if let down = mouse(.leftMouseDown, arrowBody, [], arrowWindow) { arrowCanvas.mouseDown(with: down) }
        if let up = mouse(.leftMouseUp, arrowBody, [], arrowWindow) { arrowCanvas.mouseUp(with: up) }
        let arrowStart = arrowCanvas.viewPoint(forImagePoint: CGPoint(x: 100, y: 100))
        if let down = mouse(.leftMouseDown, arrowStart, [], arrowWindow) { arrowCanvas.mouseDown(with: down) }
        let movedStart = arrowCanvas.viewPoint(forImagePoint: CGPoint(x: 60, y: 60))
        if let drag = mouse(.leftMouseDragged, movedStart, [], arrowWindow) { arrowCanvas.mouseDragged(with: drag) }
        if let up = mouse(.leftMouseUp, movedStart, [], arrowWindow) { arrowCanvas.mouseUp(with: up) }
        print("step1c arrow=\(arrowCanvas.annotations[0].start) -> \(arrowCanvas.annotations[0].end)")
        ok = ok && arrowCanvas.annotations[0].start.x < 100
        ok = ok && arrowCanvas.annotations[0].end.x == 300
        arrowWindow.close()

        // 异类工具不抢占起笔；同类工具可以悬停、选中和拖动。
        let (hoverWindow, hoverCanvas) = makeCanvas()
        hoverCanvas.annotations = [rectangle]
        hoverCanvas.tool = .ellipse
        let hoverCenter = hoverCanvas.viewPoint(forImagePoint: CGPoint(x: 70, y: 150))
        if let move = mouse(.mouseMoved, hoverCenter, [], hoverWindow) { hoverCanvas.mouseMoved(with: move) }
        let ignored = hoverCanvas.hoveredAnnotationIndex == nil && hoverCanvas.pointer(at: hoverCenter) === NSCursor.crosshair
        if let down = mouse(.leftMouseDown, hoverCenter, [], hoverWindow) { hoverCanvas.mouseDown(with: down) }
        if let up = mouse(.leftMouseUp, hoverCenter, [], hoverWindow) { hoverCanvas.mouseUp(with: up) }
        ok = ok && ignored && hoverCanvas.selectedIndex == nil
        var ellipse = rectangle
        ellipse.tool = .ellipse
        hoverCanvas.annotations = [rectangle, ellipse]
        hoverCanvas.tool = .rectangle
        if let move = mouse(.mouseMoved, hoverCenter, [], hoverWindow) { hoverCanvas.mouseMoved(with: move) }
        print("step1c2 mismatchIgnored=\(ignored) matching=\(String(describing: hoverCanvas.hoveredAnnotationIndex))")
        ok = ok && hoverCanvas.hoveredAnnotationIndex == 0 && hoverCanvas.pointer(at: hoverCenter) === NSCursor.arrow

        if let down = mouse(.leftMouseDown, hoverCenter, [], hoverWindow) { hoverCanvas.mouseDown(with: down) }
        if let up = mouse(.leftMouseUp, hoverCenter, [], hoverWindow) { hoverCanvas.mouseUp(with: up) }
        let selectedWithMouse = hoverCanvas.selectedIndex == 0
        let imageRectBeforeDrag = hoverCanvas.imageRect
        let startBeforeDrag = hoverCanvas.annotations[0].start
        if let down = mouse(.leftMouseDown, hoverCenter, [], hoverWindow) { hoverCanvas.mouseDown(with: down) }
        if let drag = mouse(.leftMouseDragged, CGPoint(x: hoverCenter.x + 30, y: hoverCenter.y + 20), [], hoverWindow) {
            hoverCanvas.mouseDragged(with: drag)
        }
        if let up = mouse(.leftMouseUp, CGPoint(x: hoverCenter.x + 30, y: hoverCenter.y + 20), [], hoverWindow) {
            hoverCanvas.mouseUp(with: up)
        }
        let movedWithMouse = hoverCanvas.annotations[0].start != startBeforeDrag
        let imageStayed = hoverCanvas.imageRect == imageRectBeforeDrag
        print("step1c3 selected=\(selectedWithMouse) moved=\(movedWithMouse) imageStayed=\(imageStayed)")
        ok = ok && selectedWithMouse && movedWithMouse && imageStayed
        hoverCanvas.tool = .select
        ok = ok && hoverCanvas.hoveredAnnotationIndex == nil && hoverCanvas.selectedIndex == nil
        let normal = hoverCanvas.pointer(at: hoverCenter) === NSCursor.arrow
        hoverCanvas.tool = .text
        let textCursor = hoverCanvas.pointer(at: hoverCenter) === NSCursor.iBeam
        let outside = hoverCanvas.pointer(at: CGPoint(x: -2, y: -2)) === NSCursor.arrow
        print("pointer select=\(normal) text=\(textCursor) outside=\(outside)")
        ok = ok && normal && textCursor && outside
        hoverWindow.close()

        // 已选外框也允许在内部起笔，椭圆的外接矩形角落不是轮廓。
        for tool in [AnnotationTool.rectangle, .ellipse] {
            let (host, view) = makeCanvas()
            var outer = rectangle
            outer.tool = tool
            view.tool = tool
            view.annotations = [outer]
            view.selectedIndex = 0
            var added: Annotation?
            view.onAdd = { added = $0 }
            let inner = view.viewPoint(forImagePoint: CGPoint(x: 134, y: 145))
            let end = view.viewPoint(forImagePoint: CGPoint(x: 211, y: 186))
            let border = view.viewPoint(forImagePoint: CGPoint(x: 70, y: 160))
            let canDraw = view.pointer(at: inner) === NSCursor.crosshair
            if let e = mouse(.leftMouseDown, inner, [], host) { view.mouseDown(with: e) }
            if let e = mouse(.leftMouseDragged, end, [], host) { view.mouseDragged(with: e) }
            if let e = mouse(.leftMouseUp, end, [], host) { view.mouseUp(with: e) }
            let nested = canDraw && added?.tool == tool && view.annotations.first?.rect == outer.rect
                && view.pointer(at: border) === NSCursor.arrow
            let corner = view.viewPoint(forImagePoint: outer.start)
            let cornerOK = view.pointer(at: corner) === (tool == .ellipse ? NSCursor.crosshair : NSCursor.arrow)
            print("nested \(tool) inner=\(nested) corner=\(cornerOK)")
            ok = ok && nested && cornerOK
            host.close()
        }

        // 文字四角缩放字号，上方圆点旋转，Shift + 四角恢复水平。
        let (textWindow, textCanvas) = makeCanvas()
        var text = Annotation(
            tool: .text,
            start: CGPoint(x: 120, y: 180),
            end: CGPoint(x: 120, y: 180)
        )
        text.text = "二次编辑"
        text.fontSize = 28
        text.color = .systemBlue
        textCanvas.annotations = [text]
        textCanvas.tool = .text
        let textBody = textCanvas.viewPoint(forImagePoint: CGPoint(x: 150, y: 170))
        if let down = mouse(.leftMouseDown, textBody, [], textWindow) { textCanvas.mouseDown(with: down) }
        if let up = mouse(.leftMouseUp, textBody, [], textWindow) { textCanvas.mouseUp(with: up) }

        func textGeometry(_ annotation: Annotation) -> CGRect {
            AnnotationRenderer.textRect(for: annotation, scale: 1)
        }
        func rotate(_ point: CGPoint, around center: CGPoint, by angle: CGFloat) -> CGPoint {
            let c = cos(angle), s = sin(angle)
            let dx = point.x - center.x, dy = point.y - center.y
            return CGPoint(x: center.x + dx * c - dy * s, y: center.y + dx * s + dy * c)
        }

        var geometry = textGeometry(textCanvas.annotations[0])
        let topRight = textCanvas.viewPoint(forImagePoint: CGPoint(x: geometry.maxX, y: geometry.maxY))
        if let down = mouse(.leftMouseDown, topRight, [], textWindow) { textCanvas.mouseDown(with: down) }
        if let drag = mouse(.leftMouseDragged, CGPoint(x: topRight.x + 50, y: topRight.y + 10), [], textWindow) { textCanvas.mouseDragged(with: drag) }
        if let up = mouse(.leftMouseUp, CGPoint(x: topRight.x + 50, y: topRight.y + 10), [], textWindow) { textCanvas.mouseUp(with: up) }
        let scaled = textCanvas.annotations[0]
        print("step1d textSelected=\(String(describing: textCanvas.selectedIndex)) fontSize=\(scaled.fontSize) width=\(textGeometry(scaled).width)")
        ok = ok && scaled.fontSize > 28

        geometry = textGeometry(scaled)
        let textCenter = CGPoint(x: geometry.midX, y: geometry.midY)
        let scale = textCanvas.imageRect.width / CGFloat(textCanvas.sourceImage.width)
        let rotateAnchor = CGPoint(x: textCenter.x, y: geometry.maxY + 18 / max(scale, 0.001))
        let rotateView = textCanvas.viewPoint(forImagePoint: rotateAnchor)
        if let down = mouse(.leftMouseDown, rotateView, [], textWindow) { textCanvas.mouseDown(with: down) }
        let rotateTarget = textCanvas.viewPoint(forImagePoint: CGPoint(x: textCenter.x + geometry.width / 2, y: textCenter.y))
        if let drag = mouse(.leftMouseDragged, rotateTarget, [], textWindow) { textCanvas.mouseDragged(with: drag) }
        if let up = mouse(.leftMouseUp, rotateTarget, [], textWindow) { textCanvas.mouseUp(with: up) }
        let rotated = textCanvas.annotations[0]
        print("step1e rotation=\(rotated.rotation)")
        ok = ok && abs(rotated.rotation) > 0.2

        geometry = textGeometry(rotated)
        let rotatedCenter = CGPoint(x: geometry.midX, y: geometry.midY)
        let rotatedTopRight = rotate(
            CGPoint(x: geometry.maxX, y: geometry.maxY),
            around: rotatedCenter,
            by: rotated.rotation
        )
        let rotatedTopRightView = textCanvas.viewPoint(forImagePoint: rotatedTopRight)
        if let down = mouse(.leftMouseDown, rotatedTopRightView, [.shift], textWindow) { textCanvas.mouseDown(with: down) }
        let resetTarget = CGPoint(x: rotatedTopRightView.x + 20, y: rotatedTopRightView.y - 12)
        if let drag = mouse(.leftMouseDragged, resetTarget, [.shift], textWindow) { textCanvas.mouseDragged(with: drag) }
        if let up = mouse(.leftMouseUp, resetTarget, [.shift], textWindow) { textCanvas.mouseUp(with: up) }
        let reset = textCanvas.annotations[0]
        print("step1f rotation=\(reset.rotation) fontSize=\(reset.fontSize)")
        ok = ok && abs(reset.rotation) < 0.001
        ok = ok && abs(reset.fontSize - rotated.fontSize) < 0.001
        textWindow.close()

        // Ctrl 拖拽生成副本，原形状保留。
        let (cloneWindow, cloneCanvas) = makeCanvas()
        cloneCanvas.annotations = [rectangle]
        cloneCanvas.tool = .rectangle
        let cloneCenter = cloneCanvas.viewPoint(forImagePoint: CGPoint(x: 70, y: 150))
        if let down = mouse(.leftMouseDown, cloneCenter, [.control], cloneWindow) {
            cloneCanvas.mouseDown(with: down)
        }
        if let drag = mouse(.leftMouseDragged, CGPoint(x: cloneCenter.x + 30, y: cloneCenter.y), [.control], cloneWindow) {
            cloneCanvas.mouseDragged(with: drag)
        }
        if let up = mouse(.leftMouseUp, CGPoint(x: cloneCenter.x + 30, y: cloneCenter.y), [.control], cloneWindow) {
            cloneCanvas.mouseUp(with: up)
        }
        print("step2 count=\(cloneCanvas.annotations.count) selected=\(String(describing: cloneCanvas.selectedIndex)) starts=\(cloneCanvas.annotations.map { $0.start.x })")
        ok = ok && cloneCanvas.annotations.count == 2 && cloneCanvas.selectedIndex == 1
        ok = ok && cloneCanvas.annotations[0].start.x == 70
        cloneWindow.close()

        // 控制器层：绘制 → 选中 → ⌃⇧C/⌃⇧V → Del。
        if let screen = NSScreen.main ?? NSScreen.screens.first {
            let image = demoImage()
            let rect = CGRect(
                x: screen.frame.midX - 320,
                y: screen.frame.midY - 200,
                width: 640,
                height: 400
            )
            let controller = InlineEditorController(image: image, screen: screen, captureRect: rect)
            controller.showWindow(nil)
            controller.beginPinEditing()
            if let editorWindow = controller.window as? InlineEditorWindow,
               let canvas = editorWindow.contentView as? InlineCanvasView {
                canvas.tool = .rectangle
                let p1 = canvas.viewPoint(forImagePoint: CGPoint(x: 100, y: 100))
                let p2 = canvas.viewPoint(forImagePoint: CGPoint(x: 250, y: 200))
                if let down = mouse(.leftMouseDown, p1, [], controller.window!) { canvas.mouseDown(with: down) }
                if let drag = mouse(.leftMouseDragged, p2, [], controller.window!) { canvas.mouseDragged(with: drag) }
                if let up = mouse(.leftMouseUp, p2, [], controller.window!) { canvas.mouseUp(with: up) }
                print("step3 count=\(canvas.annotations.count) selected=\(String(describing: canvas.selectedIndex))")
                ok = ok && canvas.annotations.count == 1 && canvas.selectedIndex == 0

                let originalColor = canvas.color
                let picked = NSColor(srgbRed: 0.23, green: 0.48, blue: 0.71, alpha: 1)
                controller.finishSampling(picked)
                let applied = canvas.annotations.first?.color == picked && canvas.color == picked
                controller.finishSampling(nil)
                let cancelled = editorWindow.isVisible && canvas.annotations.first?.color == picked
                controller.undoForDiagnostics()
                let restored = canvas.annotations.first?.color == originalColor
                controller.finishSampling(picked)
                let nextStroke = canvas.color == picked && canvas.annotations.first?.color == originalColor
                print("sample applied=\(applied) cancelled=\(cancelled) undo=\(restored) next=\(nextStroke)")
                ok = ok && applied && cancelled && restored && nextStroke

                let center = canvas.viewPoint(forImagePoint: CGPoint(x: 100, y: 150))
                if let down = mouse(.leftMouseDown, center, [], controller.window!) { canvas.mouseDown(with: down) }
                if let up = mouse(.leftMouseUp, center, [], controller.window!) { canvas.mouseUp(with: up) }
                print("step4 selected=\(String(describing: canvas.selectedIndex))")
                ok = ok && canvas.selectedIndex == 0

                @MainActor func key(_ keyCode: UInt16, _ chars: String, _ flags: NSEvent.ModifierFlags) -> NSEvent? {
                    NSEvent.keyEvent(
                        with: .keyDown,
                        location: .zero,
                        modifierFlags: flags,
                        timestamp: ProcessInfo.processInfo.systemUptime,
                        windowNumber: controller.window?.windowNumber ?? 0,
                        context: nil,
                        characters: chars,
                        charactersIgnoringModifiers: chars,
                        isARepeat: false,
                        keyCode: keyCode
                    )
                }

                if let copy = key(8, "c", [.control, .shift]) {
                    _ = editorWindow.keyHandler?(copy)
                }
                if let paste = key(9, "v", [.control, .shift]) {
                    _ = editorWindow.keyHandler?(paste)
                }
                print("step5 count=\(canvas.annotations.count) selected=\(String(describing: canvas.selectedIndex))")
                ok = ok && canvas.annotations.count == 2
                ok = ok && canvas.selectedIndex == 1

                if let delete = key(51, "\u{7F}", []) {
                    _ = editorWindow.keyHandler?(delete)
                }
                print("step6 count=\(canvas.annotations.count) selected=\(String(describing: canvas.selectedIndex))")
                ok = ok && canvas.annotations.count == 1

                // Tab 在箭头/直线之间切换，并同步选中图形与当前工具。
                canvas.tool = .arrow
                let a1 = canvas.viewPoint(forImagePoint: CGPoint(x: 80, y: 80))
                let a2 = canvas.viewPoint(forImagePoint: CGPoint(x: 220, y: 160))
                if let down = mouse(.leftMouseDown, a1, [], controller.window!) { canvas.mouseDown(with: down) }
                if let drag = mouse(.leftMouseDragged, a2, [], controller.window!) { canvas.mouseDragged(with: drag) }
                if let up = mouse(.leftMouseUp, a2, [], controller.window!) { canvas.mouseUp(with: up) }
                let arrowIndex = canvas.annotations.count - 1
                ok = ok && canvas.selectedIndex == arrowIndex
                if let tab = key(48, "\t", []) { canvas.keyDown(with: tab) }
                print("step7 tool=\(canvas.tool.rawValue) annotation=\(canvas.annotations[arrowIndex].tool.rawValue)")
                ok = ok && canvas.tool == .line && canvas.annotations[arrowIndex].tool == .line
                if let tab = key(48, "\t", []) { _ = editorWindow.keyHandler?(tab) }
                ok = ok && canvas.tool == .arrow && canvas.annotations[arrowIndex].tool == .arrow

                // 文字输入框必须透明，且宽度随输入内容增长。
                canvas.tool = .text
                let textStart = canvas.viewPoint(forImagePoint: CGPoint(x: 300, y: 220))
                if let down = mouse(.leftMouseDown, textStart, [], controller.window!) { canvas.mouseDown(with: down) }
                if let up = mouse(.leftMouseUp, textStart, [], controller.window!) { canvas.mouseUp(with: up) }
                if let field = canvas.subviews.compactMap({ $0 as? NSTextField }).first {
                    let transparent = !field.drawsBackground && !field.isBezeled && !field.isBordered
                    let initialWidth = field.frame.width
                    let scale = canvas.imageRect.width / CGFloat(canvas.sourceImage.width)
                    let expectedFieldFont = canvas.textFontSize * scale
                    let fontMatches = abs((field.font?.pointSize ?? 0) - expectedFieldFont) < 0.01
                    let editingHidden = canvas.editingAnnotationIndex == nil
                    if let editor = field.currentEditor() {
                        editor.string = "文字输入框宽度测试"
                    } else {
                        field.stringValue = "文字输入框宽度测试"
                    }
                    controller.controlTextDidChange(
                        Notification(name: NSControl.textDidChangeNotification, object: field)
                    )
                    print("step8 fieldTransparent=\(transparent) width=\(initialWidth)->\(field.frame.width) fontMatches=\(fontMatches) editingHidden=\(editingHidden)")
                    ok = ok && transparent
                    ok = ok && field.frame.width > initialWidth
                    ok = ok && fontMatches
                    ok = ok && editingHidden

                    // 回车提交后，双击这段文字应回填原内容并允许改写。
                    if let action = field.action {
                        NSApp.sendAction(action, to: field.target, from: field)
                    }
                    // 文字工具下双击原有文字重新编辑。
                    canvas.tool = .text
                    let textIndex = canvas.annotations.indices.last {
                        canvas.annotations[$0].tool == .text
                    }
                    if let textIndex {
                        let before = canvas.annotations[textIndex]
                        let committedSize = abs(before.fontSize - canvas.textFontSize) < 0.001
                        let fontField = findFontSizeField(in: canvas)
                        var controlApplied = false
                        if let fontField {
                            let shown = fontField.integerValue
                            fontField.stringValue = "48"
                            if let action = fontField.action {
                                NSApp.sendAction(action, to: fontField.target, from: fontField)
                            }
                            controlApplied = abs(canvas.annotations[textIndex].fontSize - 48) < 0.001
                            print("step8b fontControlShouldShow=\(shown) fontControlApplied=\(controlApplied)")
                        } else {
                            print("step8b fontControl missing")
                        }
                        ok = ok && committedSize && controlApplied
                        let textBeforeEdit = canvas.annotations[textIndex]
                        let rect = AnnotationRenderer.textRect(for: textBeforeEdit, scale: 1)
                        let textPoint = canvas.viewPoint(forImagePoint: CGPoint(x: rect.midX, y: rect.midY))
                        if let down = mouse(.leftMouseDown, textPoint, [], controller.window!, clickCount: 2) {
                            canvas.mouseDown(with: down)
                        }
                        if let editField = canvas.subviews.compactMap({ $0 as? NSTextField }).first {
                            let prefilled = editField.stringValue == textBeforeEdit.text
                            let editFontMatches = abs((editField.font?.pointSize ?? 0) - textBeforeEdit.fontSize * scale) < 0.01
                            let editAnnotationHidden = canvas.editingAnnotationIndex == textIndex
                            if let editor = editField.currentEditor() {
                                editor.string = "重新编辑成功"
                            } else {
                                editField.stringValue = "重新编辑成功"
                            }
                            if let action = editField.action {
                                NSApp.sendAction(action, to: editField.target, from: editField)
                            }
                            let edited = canvas.annotations.indices.contains(textIndex)
                                && canvas.annotations[textIndex].text == "重新编辑成功"
                            let fontSizeKept = abs(canvas.annotations[textIndex].fontSize - textBeforeEdit.fontSize) < 0.001
                            print("step9 textPrefilled=\(prefilled) edited=\(edited) fontSizeKept=\(fontSizeKept) fontMatches=\(editFontMatches) hidden=\(editAnnotationHidden)")
                            ok = ok && prefilled && edited && fontSizeKept && editFontMatches && editAnnotationHidden
                        } else {
                            print("step9 edit field missing")
                            ok = false
                        }
                    } else {
                        print("step9 committed text missing")
                        ok = false
                    }
                } else {
                    print("step8 field missing")
                    ok = false
                }

                // 第二行参数必须跟着当前工具/选中标注走，不能常驻。
                controller.setToolForSnapshot(.select)
                let selectGroups = controller.visibleOptionGroups()
                controller.setToolForSnapshot(.rectangle)
                let rectGroups = controller.visibleOptionGroups()
                controller.setToolForSnapshot(.text)
                let textGroups = controller.visibleOptionGroups()
                controller.setToolForSnapshot(.mosaic)
                let mosaicGroups = controller.visibleOptionGroups()
                print("step10 select=\(selectGroups) rect=\(rectGroups)")
                print("step10 text=\(textGroups) mosaic=\(mosaicGroups)")
                ok = ok && !selectGroups.row
                ok = ok && rectGroups.row && rectGroups.width && rectGroups.color
                ok = ok && !rectGroups.font && !rectGroups.mosaic
                ok = ok && textGroups.row && textGroups.font && textGroups.color
                ok = ok && textGroups.textStyle && !textGroups.width && !textGroups.mosaic
                ok = ok && mosaicGroups.row && mosaicGroups.mosaic
                ok = ok && !mosaicGroups.width && !mosaicGroups.color && !mosaicGroups.font
                let icons = controller.toolButtonIcons()
                print("step10 icons=\(icons.map { "\($0.0):\($0.1 ? "ok" : "bad")" }.joined(separator: ","))")
                ok = ok && icons.count == 9 && icons.allSatisfy { $0.1 }
                ok = ok && icons.map(\.0) == ["pointer-2", "square", "circle", "slash", "arrow-up-right", "pencil", "highlight", "letter-a", "grain"]
                controller.setToolForSnapshot(.select)
                let collapsedHeight = controller.toolbarSizeForDiagnostics().height
                controller.setToolForSnapshot(.mosaic)
                let expandedHeight = controller.toolbarSizeForDiagnostics().height
                print("step10 toolbar collapsed=\(collapsedHeight) expanded=\(expandedHeight) rows=\(controller.toolbarRowHeights())")
                ok = ok && collapsedHeight >= 50 && collapsedHeight <= 56
                controller.setToolForSnapshot(.rectangle)
                let rectHeight = controller.toolbarSizeForDiagnostics().height
                controller.setToolForSnapshot(.text)
                let textHeight = controller.toolbarSizeForDiagnostics().height
                print("step10 heights select=\(collapsedHeight) rect=\(rectHeight) text=\(textHeight) mosaic=\(expandedHeight)")
                ok = ok && expandedHeight > collapsedHeight + 10
                ok = ok && abs(rectHeight - expandedHeight) < 0.5 && abs(textHeight - expandedHeight) < 0.5

                // 工具条焦点不改变选中项；再次按 F6 返回画布。
                if let focus = key(97, "\u{f709}", [.function]), let right = key(124, "\u{f703}", [.function]) {
                    _ = editorWindow.keyHandler?(focus)
                    let first = editorWindow.firstResponder as? GlassToolButton
                    _ = editorWindow.keyHandler?(right)
                    let next = editorWindow.firstResponder as? GlassToolButton
                    let moved = first?.selectedTool == true && next != nil && first !== next
                    _ = editorWindow.keyHandler?(focus)
                    print("toolbar focus moved=\(moved) returned=\(editorWindow.firstResponder === canvas)")
                    ok = ok && moved && editorWindow.firstResponder === canvas
                } else { ok = false }

                // 图标配色：默认全黑，只有关闭红色、撤销/重做按可用性黑/灰。
                var tints = controller.toolbarIconTints()
                var history = controller.historyAvailability()
                print("step13 tints=\(tints) available=\(history)")
                ok = ok && tints["confirm"] == "label" && tints["ocr"] == "label"
                for index in 0..<9 { ok = ok && tints["tool\(index)"] == "label" }
                ok = ok && tints["undo"] == (history.undo ? "label" : "tertiary")
                ok = ok && tints["redo"] == (history.redo ? "label" : "tertiary")
                controller.undoForDiagnostics()
                tints = controller.toolbarIconTints()
                history = controller.historyAvailability()
                print("step13 afterUndo tints=\(tints) available=\(history)")
                ok = ok && tints["undo"] == (history.undo ? "label" : "tertiary")
                ok = ok && tints["redo"] == (history.redo ? "label" : "tertiary")
                ok = ok && history.redo

                // 选中文字滚轮改字号、选中马赛克滚轮改密度，都不应缩放视图。
                canvas.tool = .text
                let textPoint2 = canvas.viewPoint(forImagePoint: CGPoint(x: 260, y: 260))
                if let down = mouse(.leftMouseDown, textPoint2, [], controller.window!) { canvas.mouseDown(with: down) }
                if let up = mouse(.leftMouseUp, textPoint2, [], controller.window!) { canvas.mouseUp(with: up) }
                if let action = canvas.subviews.compactMap({ $0 as? NSTextField }).first?.action,
                   let field = canvas.subviews.compactMap({ $0 as? NSTextField }).first {
                    field.stringValue = "滚轮字号"
                    NSApp.sendAction(action, to: field.target, from: field)
                }
                if let textIdx = canvas.annotations.indices.last(where: { canvas.annotations[$0].tool == .text }) {
                    canvas.selectedIndex = textIdx
                    let zoomBefore = canvas.imageRect.width
                    let sizeBefore = canvas.annotations[textIdx].fontSize
                    let consumed = canvas.handleParameterScroll(deltaY: 3, precise: false)
                    let sizeAfter = canvas.annotations[textIdx].fontSize
                    let zoomAfter = canvas.imageRect.width
                    print("step11 textWheel consumed=\(consumed) size=\(sizeBefore)->\(sizeAfter) zoomStayed=\(abs(zoomAfter - zoomBefore) < 0.01)")
                    ok = ok && consumed && sizeAfter > sizeBefore && abs(zoomAfter - zoomBefore) < 0.01
                } else {
                    print("step11 text wheel: no text annotation")
                    ok = false
                }

                canvas.tool = .mosaic
                let m1 = canvas.viewPoint(forImagePoint: CGPoint(x: 470, y: 60))
                let m2 = canvas.viewPoint(forImagePoint: CGPoint(x: 610, y: 170))
                if let down = mouse(.leftMouseDown, m1, [], controller.window!) { canvas.mouseDown(with: down) }
                if let drag = mouse(.leftMouseDragged, m2, [], controller.window!) { canvas.mouseDragged(with: drag) }
                if let up = mouse(.leftMouseUp, m2, [], controller.window!) { canvas.mouseUp(with: up) }
                if let mosaicIdx = canvas.annotations.indices.last(where: { canvas.annotations[$0].tool == .mosaic }) {
                    canvas.selectedIndex = mosaicIdx
                    controller.setMosaicStyleForSnapshot(.mosaic)
                    let zoomBefore = canvas.imageRect.width
                    let densityBefore = canvas.annotations[mosaicIdx].mosaicDensity
                    let consumed = canvas.handleParameterScroll(deltaY: 2, precise: false)
                    let densityAfter = canvas.annotations[mosaicIdx].mosaicDensity
                    let zoomAfter = canvas.imageRect.width
                    controller.setMosaicStyleForSnapshot(.gaussian)
                    let styleAfter = canvas.annotations[mosaicIdx].mosaicStyle
                    print("step12 mosaicWheel consumed=\(consumed) density=\(densityBefore)->\(densityAfter) style=\(styleAfter.rawValue) zoomStayed=\(abs(zoomAfter - zoomBefore) < 0.01)")
                    ok = ok && consumed && densityAfter > densityBefore
                    ok = ok && styleAfter == .gaussian
                    ok = ok && abs(zoomAfter - zoomBefore) < 0.01
                } else {
                    print("step12 mosaic wheel: no mosaic annotation")
                    ok = false
                }
            } else {
                ok = false
            }
            controller.close()
        } else {
            ok = false
        }

        print("ANNOTATION TEST: \(ok ? "OK" : "FAIL")")
        exit(ok ? 0 : 1)
    }

    private static func pinWindowTest() {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString("SnapKit 剪贴板钉图\n这是一段测试文字。", forType: .string)
        let coordinator = CaptureCoordinator()
        coordinator.pinClipboard()

        Task { @MainActor in
            let windows = NSApp.windows.filter { $0 is InlineEditorWindow && $0.isVisible }
            guard let window = windows.first,
                  let canvas = window.contentView as? InlineCanvasView else {
                print("PIN WINDOW: FAIL")
                exit(1)
            }
            if ImageAnalyzer.isSupported {
                guard let live = canvas.liveText else { exit(1) }
                await live.analysisTask?.value
                canvas.layoutSubtreeIfNeeded()
                let layer = live.overlay
                let rect = canvas.imageRect
                func at(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
                    CGPoint(x: rect.minX + rect.width * x, y: rect.minY + rect.height * y)
                }
                let start = at(0.24, 0.62)
                let end = at(0.78, 0.36)
                guard live.containsText(at: start), live.containsText(at: end),
                      canvas.hitTest(start)?.isDescendant(of: live) == true else { print("hit failed"); exit(1) }
                let t = ProcessInfo.processInfo.systemUptime
                for (idx, pair) in [(NSEvent.EventType.leftMouseDown, start), (.leftMouseDragged, end), (.leftMouseUp, end)].enumerated() {
                    guard let event = NSEvent.mouseEvent(with: pair.0, location: canvas.convert(pair.1, to: nil),
                        modifierFlags: [], timestamp: t + Double(idx) * 0.1, windowNumber: window.windowNumber,
                        context: nil, eventNumber: idx, clickCount: 1, pressure: 1) else { exit(1) }
                    NSApp.postEvent(event, atStart: false)
                }
                try? await Task.sleep(for: .milliseconds(200))
                let selected = layer.selectedText
                guard layer.hasActiveTextSelection, selected.contains("Kit"), selected.contains("测试"),
                      canvas.imageRect == rect else { print("Live Text drag failed: \(selected)"); exit(1) }
                snapshot(window, to: "/tmp/snapkit-live-text.png")
                @MainActor func key(_ keyCode: UInt16, _ chars: String, _ flags: NSEvent.ModifierFlags) -> Bool {
                    guard let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: flags,
                        timestamp: t + 1, windowNumber: window.windowNumber, context: nil,
                        characters: chars, charactersIgnoringModifiers: chars, isARepeat: false, keyCode: keyCode)
                    else { return false }
                    return window.performKeyEquivalent(with: event)
                }
                guard key(8, "c", .command), pasteboard.string(forType: .string) == selected,
                      key(53, "\u{1b}", []), !layer.hasActiveTextSelection, window.isVisible else {
                    print("Live Text copy or Escape failed"); exit(1)
                }
                canvas.imageRect = rect.insetBy(dx: -32, dy: -16).offsetBy(dx: 14, dy: 20)
                canvas.layoutSubtreeIfNeeded()
                let moved = CGPoint(x: canvas.imageRect.midX, y: canvas.imageRect.minY + canvas.imageRect.height * 0.62)
                let blank = CGPoint(x: canvas.imageRect.midX, y: canvas.imageRect.minY + 3)
                guard live.containsText(at: moved), canvas.hitTest(blank) === canvas else {
                    print("Live Text geometry failed"); exit(1)
                }
                canvas.tool = .pen
                guard canvas.hitTest(moved) === canvas else { print("Pen blocked"); exit(1) }
                canvas.tool = .select
                canvas.imageRect = rect
                print("LIVE TEXT: OK drag, copy, Escape, zoom, background and pen")
            }
            guard let menu = canvas.menu, let copy = menu.items.firstIndex(where: { $0.title == L("copy") }) else { exit(1) }
            menu.performActionForItem(at: copy)
            guard window.isVisible, canvas.statusMessage == L("copied"), pasteboard.data(forType: .png) != nil else { exit(1) }
            snapshot(window, to: "/tmp/snapkit-pin-window.png")
            if let live = canvas.liveText {
                canvas.tool = .mosaic
                canvas.annotations = [Annotation(tool: .mosaic, start: .zero,
                    end: CGPoint(x: canvas.imageSize.width, y: canvas.imageSize.height))]
                guard live.overlay.analysis == nil, !live.overlay.hasActiveTextSelection else { exit(1) }
            }
            print("PIN WINDOW: OK imageRect=\(canvas.imageRect) source=\(canvas.sourceImage.width)x\(canvas.sourceImage.height)")
            _ = coordinator
            NSApp.terminate(nil)
        }
    }

    private static func clipboardPinTest() {
        let image = demoImage()
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        ImageExporter.copyToPasteboard(image)
        let pin = ClipboardPin.read()
        let imageOK = pin?.image.width == image.width && pin?.image.height == image.height
            && NSScreen.screens.allSatisfy { screen in
                pin?.displaySize(on: screen) == CGSize(width: CGFloat(image.width) / screen.backingScaleFactor,
                                                      height: CGFloat(image.height) / screen.backingScaleFactor)
            }

        pasteboard.clearContents()
        pasteboard.setString("SnapKit 贴图文字\n第二行", forType: .string)
        let textImage = ClipboardPin.read()?.image
        let textOK = textImage != nil && textImage!.width >= 160 && textImage!.height >= 48
        pasteboard.clearContents()

        let ok = imageOK && textOK
        print("CLIPBOARD PIN TEST: \(ok ? "OK" : "FAIL") image=\(imageOK) text=\(textOK) textSize=\(textImage.map { "\($0.width)x\($0.height)" } ?? "nil")")
        exit(ok ? 0 : 1)
    }

    private static func selectionScreenTest() {
        let screens = NSScreen.screens
        guard screens.count >= 2 else {
            print("SELECTION SCREEN TEST: SKIP screens=\(screens.count)")
            exit(0)
        }
        let mouse = NSEvent.mouseLocation
        let expected = screens.first(where: { $0.frame.contains(mouse) }) ?? screens[0]
        let session = SelectionSession(mode: .region)
        session.begin()

        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
            let overlays = NSApp.windows.compactMap { $0 as? SelectionOverlayWindow }
            let active = overlays.filter { $0.selectionView.isActiveScreen }
            let acceptsFirstClick = overlays.allSatisfy {
                $0.selectionView.acceptsFirstMouse(for: nil)
            }
            let ok = overlays.count == screens.count
                && active.count == 1
                && session.activeScreen === expected
                && acceptsFirstClick
            let activeFrame = active.first.map { "\($0.hostScreen.frame)" } ?? "nil"
            for (index, overlay) in overlays.enumerated() {
                snapshot(overlay, to: "/tmp/snapkit-dual-\(index).png")
            }
            print("SELECTION SCREEN TEST: \(ok ? "OK" : "FAIL") overlays=\(overlays.count) active=\(active.count) activeFrame=\(activeFrame) expected=\(expected.frame) firstClick=\(acceptsFirstClick)")
            session.close()
            exit(ok ? 0 : 1)
        }
    }

    private static func fastCaptureTest() {
        guard let screen = NSScreen.main ?? NSScreen.screens.first else {
            print("FAST CAPTURE TEST: FAIL no screen")
            exit(1)
        }
        let image = demoImage()
        let rect = CGRect(x: screen.frame.minX, y: screen.frame.minY,
                          width: CGFloat(image.width) / 2, height: CGFloat(image.height) / 2)
        let oldRetina = Prefs.retinaDownscale
        Prefs.retinaDownscale = true
        let oldShow = Prefs.showAfterCapture
        let oldCopy = Prefs.copyAfterCapture
        let oldSave = Prefs.saveAfterCapture

        let coordinator = CaptureCoordinator()
        NSPasteboard.general.clearContents()
        Prefs.showAfterCapture = false
        Prefs.copyAfterCapture = true
        Prefs.saveAfterCapture = false
        coordinator.deliverCapture(image, screen: screen, captureRect: rect)

        let png = NSPasteboard.general.data(forType: .png)
        let decoded = png.flatMap { NSBitmapImageRep(data: $0) }
        let ok = decoded?.pixelsWide == image.width && decoded?.pixelsHigh == image.height
            && abs((decoded?.size.width ?? 0) - rect.width) < 0.5 && coordinator.editorCount == 0
        Prefs.retinaDownscale = oldRetina
        Prefs.showAfterCapture = oldShow
        Prefs.copyAfterCapture = oldCopy
        Prefs.saveAfterCapture = oldSave
        print("FAST CAPTURE TEST: \(ok ? "OK" : "FAIL") clipboard=\(png?.count ?? 0) editors=\(coordinator.editorCount) restored=\(oldShow)/\(oldCopy)/\(oldSave)")
        exit(ok ? 0 : 1)
    }

    private static func snapshotZoomStatus() {
        let size = NSSize(width: 720, height: 480)
        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        let canvas = InlineCanvasView(
            image: demoImage(),
            imageRect: CGRect(x: 150, y: 90, width: 400, height: 300)
        )
        canvas.frame = CGRect(origin: .zero, size: size)
        window.contentView = canvas
        window.orderFrontRegardless()
        canvas.showZoomStatusForSnapshot(150)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
            snapshot(window, to: "/tmp/snapkit-zoom-status.png")
            NSApp.terminate(nil)
        }
    }


    private static func snapshotTextStyles() {
        let size = NSSize(width: 720, height: 360)
        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        let background = NSImage(size: NSSize(width: 640, height: 300))
        background.lockFocus()
        NSColor(calibratedWhite: 0.93, alpha: 1).setFill()
        NSRect(x: 0, y: 0, width: 640, height: 300).fill()
        background.unlockFocus()
        let backgroundImage = background.cgImage(forProposedRect: nil, context: nil, hints: nil)!

        let canvas = InlineCanvasView(
            image: backgroundImage,
            imageRect: CGRect(x: 40, y: 40, width: 640, height: 300)
        )
        canvas.frame = CGRect(origin: .zero, size: size)

        func sample(_ text: String, y: CGFloat, outline: CGFloat, background: Bool) -> Annotation {
            var annotation = Annotation(
                tool: .text,
                start: CGPoint(x: 80, y: y),
                end: CGPoint(x: 80, y: y)
            )
            annotation.text = text
            annotation.color = .systemRed
            annotation.fontSize = 48
            annotation.textOutlineRatio = outline
            annotation.textBackgroundFill = background
            return annotation
        }

        canvas.annotations = [
            sample("常规：阴影", y: 210, outline: 0, background: false),
            sample("描边：细描边", y: 130, outline: 0.05, background: false),
            sample("填充：底色", y: 50, outline: 0, background: true)
        ]
        canvas.tool = .select
        window.contentView = canvas
        window.orderFrontRegardless()

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
            snapshot(window, to: "/tmp/snapkit-text-styles.png")
            NSApp.terminate(nil)
        }
    }


    /// 马赛克/高斯模糊渲染对比：三种密度并排，并输出区域内的边缘能量，
    /// 用数值确认像素化确实变块、模糊确实变糊，而不是原图照搬。
    /// 马赛克/高斯模糊渲染对比：同一块细密纹理分别做轻/重马赛克与轻/重高斯模糊，
    /// 记录区域内的相邻像素跳变率和平均梯度，用数值确认“像素化变块、模糊变糊”。
    private static func snapshotMosaicStyles() {
        let base = mosaicTestImage()
        let w = CGFloat(base.width)
        let h = CGFloat(base.height)
        let cellW = w / 2
        let cellH = h / 2
        let styles: [(MosaicStyle, CGFloat)] = [
            (.mosaic, 0.2), (.mosaic, 0.7),
            (.gaussian, 0.2), (.gaussian, 0.7)
        ]
        var annotations: [Annotation] = []
        var variants: [(String, Annotation)] = []
        for (index, item) in styles.enumerated() {
            let column = CGFloat(index % 2)
            let rowFromTop = CGFloat(index / 2)
            // 图像坐标原点在左下。
            let rect = CGRect(
                x: column * cellW + 10,
                y: h - (rowFromTop + 1) * cellH + 10,
                width: cellW - 20,
                height: cellH - 20
            )
            var annotation = Annotation(
                tool: .mosaic,
                start: CGPoint(x: rect.minX, y: rect.minY),
                end: CGPoint(x: rect.maxX, y: rect.maxY)
            )
            annotation.mosaicStyle = item.0
            annotation.mosaicDensity = item.1
            annotations.append(annotation)
            variants.append(("\(item.0 == .mosaic ? "mosaic" : "gaussian")\(item.1)", annotation))
        }
        guard let rendered = ImageExporter.render(image: base, annotations: annotations) else {
            print("MOSAIC SNAPSHOT: FAIL render")
            exit(1)
        }
        writePNG(rendered, to: "/tmp/snapkit-mosaic-styles.png")

        struct RegionStats {
            var jump: Double
            var mean: Double
            var colors: Int
        }

        func stats(_ region: CGRect) -> RegionStats {
            // CGImage.cropping 以左上为原点，这里把图像坐标翻过去。
            let flipped = CGRect(
                x: region.minX,
                y: CGFloat(rendered.height) - region.maxY,
                width: region.width,
                height: region.height
            )
            guard let crop = rendered.cropping(to: flipped.integral) else {
                return RegionStats(jump: 0, mean: 0, colors: 0)
            }
            let width = crop.width
            let height = crop.height
            var pixels = [UInt8](repeating: 0, count: width * height * 4)
            pixels.withUnsafeMutableBytes { buffer in
                guard let ctx = CGContext(
                    data: buffer.baseAddress,
                    width: width,
                    height: height,
                    bitsPerComponent: 8,
                    bytesPerRow: width * 4,
                    space: CGColorSpaceCreateDeviceRGB(),
                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
                ) else { return }
                ctx.draw(crop, in: CGRect(x: 0, y: 0, width: width, height: height))
            }
            var jump = 0.0
            var total = 0.0
            var count = 0.0
            var unique = Set<Int>()
            for row in 0..<height {
                for column in 0..<width {
                    let index = (row * width + column) * 4
                    unique.insert(Int(pixels[index]) << 16 | Int(pixels[index + 1]) << 8 | Int(pixels[index + 2]))
                    guard column + 1 < width else { continue }
                    let next = index + 4
                    let diff = (abs(Int(pixels[index]) - Int(pixels[next]))
                        + abs(Int(pixels[index + 1]) - Int(pixels[next + 1]))
                        + abs(Int(pixels[index + 2]) - Int(pixels[next + 2]))) / 3
                    if diff >= 25 { jump += 1 }
                    total += Double(diff)
                    count += 1
                }
            }
            return RegionStats(
                jump: count > 0 ? jump / count : 0,
                mean: count > 0 ? total / count : 0,
                colors: unique.count
            )
        }

        var ok = true
        var measured: [String: RegionStats] = [:]
        for (name, annotation) in variants {
            let value = stats(annotation.rect.insetBy(dx: 8, dy: 8))
            measured[name] = value
            print("mosaic variant \(name) jump=\(String(format: "%.3f", value.jump)) mean=\(String(format: "%.2f", value.mean)) colors=\(value.colors)")
        }
        let empty = RegionStats(jump: 0, mean: 0, colors: 0)
        let mosaicLight = measured["mosaic0.2"] ?? empty
        let mosaicDense = measured["mosaic0.7"] ?? empty
        let gaussianLight = measured["gaussian0.2"] ?? empty
        let gaussianDense = measured["gaussian0.7"] ?? empty
        // 像素化：块边缘保留硬跳变，密度越高块越大，跳变越稀；
        // 高斯模糊：任何密度都不该有硬跳变，且密度越高平均梯度越低。
        ok = ok && mosaicLight.jump > 0.01
        ok = ok && mosaicDense.jump < mosaicLight.jump
        ok = ok && mosaicDense.mean < mosaicLight.mean
        ok = ok && gaussianLight.jump < 0.005 && gaussianDense.jump < 0.005
        ok = ok && gaussianDense.mean < gaussianLight.mean
        // 有标注的合成应等价于先把标注画进原图、再做同一滤镜。
        if let sample = testImage(width: 480, height: 240) {
            var arrow = Annotation(tool: .arrow, start: CGPoint(x: 40, y: 140), end: CGPoint(x: 408, y: 140))
            arrow.lineWidth = 18
            arrow.color = .red
            var label = Annotation(tool: .text, start: CGPoint(x: 134, y: 76), end: .zero)
            label.text = "SnapKit"
            label.fontSize = 36
            label.color = .black
            let marks = [arrow, label]
            var mask = Annotation(tool: .mosaic, start: CGPoint(x: 106, y: 68), end: CGPoint(x: 322, y: 176))
            mask.mosaicDensity = 0.4
            var prior = mask
            prior.end.x = 203
            prior.mosaicStyle = .gaussian
            func pixels(_ image: CGImage?) -> Data? {
                guard let image, let bytes = image.dataProvider?.data else { return nil }
                return bytes as Data
            }
            for style in [MosaicStyle.mosaic, .gaussian] {
                mask.mosaicStyle = style
                guard let flat = ImageExporter.render(image: sample, annotations: marks),
                      let result = ImageExporter.render(image: sample, annotations: marks + [mask]),
                      let first = ImageExporter.render(image: sample, annotations: marks + [prior]) else { exit(1) }
                let match = pixels(result) == pixels(ImageExporter.render(image: flat, annotations: [mask]))
                let overlap = pixels(ImageExporter.render(image: sample, annotations: marks + [prior, mask]))
                    == pixels(ImageExporter.render(image: first, annotations: [mask]))
                let order = pixels(result) != pixels(ImageExporter.render(image: sample, annotations: [mask] + marks))
                    && pixels(result) != pixels(ImageExporter.render(image: sample, annotations: [mask]))
                print("composite \(style) flattened=\(match) overlap=\(overlap) order=\(order)")
                ok = ok && match && overlap && order
                writePNG(result, to: "/tmp/snapkit-layer-\(style).png")
                writePNG(flat, to: "/tmp/snapkit-layer-original.png")
            }
        } else { ok = false }
        print("MOSAIC SNAPSHOT: \(ok ? "OK" : "FAIL")")
        exit(ok ? 0 : 1)
    }

    /// 图标自检：全部来自 Tabler，必须能解码成模板图、矢栅化后有合理墨迹覆盖，
    /// 并把整套图标排成一张对照图，方便肉眼复核。
    private static func iconTest() {
        let pointSize: CGFloat = 18
        let scale: CGFloat = 2
        let side = Int(pointSize * scale)
        var ok = true
        var report: [String] = []

        for icon in TablerIcon.allCases {
            guard let image = icon.image(pointSize: pointSize) else {
                print("icon \(icon.rawValue) FAIL decode")
                ok = false
                continue
            }
            let rep = NSBitmapImageRep(
                bitmapDataPlanes: nil,
                pixelsWide: side,
                pixelsHigh: side,
                bitsPerSample: 8,
                samplesPerPixel: 4,
                hasAlpha: true,
                isPlanar: false,
                colorSpaceName: .deviceRGB,
                bytesPerRow: side * 4,
                bitsPerPixel: 32
            )
            guard let rep,
                  let ctx = NSGraphicsContext(bitmapImageRep: rep) else {
                ok = false
                continue
            }
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = ctx
            NSColor.clear.setFill()
            NSRect(x: 0, y: 0, width: side, height: side).fill()
            image.draw(
                in: NSRect(x: 0, y: 0, width: pointSize, height: pointSize),
                from: .zero,
                operation: .sourceOver,
                fraction: 1
            )
            NSGraphicsContext.restoreGraphicsState()

            var inked = 0
            for y in 0..<side {
                for x in 0..<side {
                    if let color = rep.colorAt(x: x, y: y), color.alphaComponent > 0.25 {
                        inked += 1
                    }
                }
            }
            let coverage = Double(inked) / Double(side * side)
            let template = image.isTemplate
            report.append("\(icon.rawValue)=\(String(format: "%.2f", coverage))")
            if !template || coverage < 0.02 || coverage > 0.45 {
                print("icon \(icon.rawValue) bad template=\(template) coverage=\(String(format: "%.2f", coverage))")
                ok = false
            }
        }
        print("icons \(report.joined(separator: " "))")
        let logo = Product.statusIcon
        ok = ok && logo.isTemplate && logo.size == NSSize(width: 22, height: 22)
        let preview = NSImage(size: NSSize(width: 68, height: 24))
        preview.lockFocus()
        for (x, background, foreground) in [(0, NSColor.white, NSColor.black), (34, .black, .white)] {
            let tile = NSRect(x: x, y: 0, width: 34, height: 24)
            logo.draw(in: tile.insetBy(dx: 6, dy: 1))
            foreground.setFill()
            tile.fill(using: .sourceIn)
            background.setFill()
            tile.fill(using: .destinationOver)
        }
        preview.unlockFocus()
        if let cg = preview.cgImage(forProposedRect: nil, context: nil, hints: nil) {
            writePNG(cg, to: "/tmp/perch-status-icon.png")
        }

        // 对照图：每个图标画在 34pt 格子里，下面标注名字。
        let columns = 5
        let cell: CGFloat = 54
        let rows = Int(ceil(Double(TablerIcon.allCases.count) / Double(columns)))
        let sheet = NSImage(size: NSSize(width: cell * CGFloat(columns), height: cell * CGFloat(rows)))
        sheet.lockFocus()
        NSColor.white.setFill()
        NSRect(origin: .zero, size: sheet.size).fill()
        let attributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 7),
            .foregroundColor: NSColor.black
        ]
        for (index, icon) in TablerIcon.allCases.enumerated() {
            let column = CGFloat(index % columns)
            let row = CGFloat(index / columns)
            let x = column * cell
            let y = sheet.size.height - (row + 1) * cell
            if let image = icon.image(pointSize: 24) {
                image.draw(in: NSRect(x: x + 15, y: y + 18, width: 24, height: 24))
            }
            (icon.rawValue as NSString).draw(
                at: NSPoint(x: x + 3, y: y + 4),
                withAttributes: attributes
            )
        }
        sheet.unlockFocus()
        if let cg = sheet.cgImage(forProposedRect: nil, context: nil, hints: nil) {
            writePNG(cg, to: "/tmp/snapkit-icons.png")
        }
        print("ICON TEST: \(ok ? "OK" : "FAIL")")
        exit(ok ? 0 : 1)
    }

    /// 细密棋盘 + 文字，专用于验证马赛克/模糊对细节的破坏程度。
    private static func mosaicTestImage() -> CGImage {
        let size = NSSize(width: 320, height: 240)
        let image = NSImage(size: size)
        image.lockFocus()
        NSColor.white.setFill()
        NSRect(origin: .zero, size: size).fill()
        let cell: CGFloat = 4
        for row in 0..<Int(size.height / cell) {
            for column in 0..<Int(size.width / cell) {
                if (row + column) % 2 == 0 {
                    NSColor(calibratedRed: 0.1, green: 0.25, blue: 0.7, alpha: 1).setFill()
                    NSRect(x: CGFloat(column) * cell, y: CGFloat(row) * cell, width: cell, height: cell).fill()
                }
            }
        }
        NSColor.systemOrange.setFill()
        NSBezierPath(ovalIn: NSRect(x: 40, y: 40, width: 90, height: 70)).fill()
        "SNAP 收 42".draw(
            at: NSPoint(x: 30, y: 150),
            withAttributes: [
                .font: NSFont.systemFont(ofSize: 26, weight: .bold),
                .foregroundColor: NSColor.black
            ]
        )
        image.unlockFocus()
        return image.cgImage(forProposedRect: nil, context: nil, hints: nil)!
    }

    private static func checkGuideReplay() -> Bool {
        guard let app = NSApp.delegate as? AppDelegate else { return false }
        let completed = Prefs.didOnboard
        let progress = Prefs.onboardingStep
        func visible<T: NSWindowController>(_ type: T.Type) -> T? {
            NSApp.windows.filter(\.isVisible).compactMap { $0.windowController as? T }.first
        }
        let menu = app.makeStatusMenu()
        let actions = menu.items.filter { !$0.isSeparatorItem }
        guard actions.map(\.title) == [L("status.login"), L("settings"), L("status.quit")],
              actions.allSatisfy({ $0.target === app && $0.action != nil }),
              actions[0].state == (Prefs.launchAtLogin ? .on : .off) else { return false }
        print("status menu=\(actions.map(\.title)) login=\(Prefs.launchAtLogin)")
        menu.performActionForItem(at: 1)
        guard NSApp.activationPolicy() == .regular, let opened = visible(SettingsWindowController.self) else { return false }
        opened.selectAbout()
        for finish in [false, true] {
            guard let settings = visible(SettingsWindowController.self),
                  settings.currentTabForDiagnostics() == 2 else { print("settings missing"); return false }
            guard settings.pressGuideForDiagnostics() else { print("guide button missed"); return false }
            guard let guide = visible(OnboardingWindowController.self),
                  guide.exerciseReplayForDiagnostics(finish: finish) else { return false }
            guard visible(OnboardingWindowController.self) == nil,
                  visible(SettingsWindowController.self)?.currentTabForDiagnostics() == 2,
                  Prefs.didOnboard == completed, Prefs.onboardingStep == progress else { return false }
        }
        visible(SettingsWindowController.self)?.close()
        return NSApp.activationPolicy() == .accessory
    }

    private static func settingsTest() {
        var ok = true
        let guideSize = CGSize(width: 304, height: 198)
        let display = CGRect(x: -1440, y: 140, width: 1440, height: 870)
        for x in [-1430, -1100, -750] {
            let frame = CGRect(x: x, y: 210, width: 730, height: 700)
            let origin = PermissionGuide.placement(beside: frame, within: display, size: guideSize)
            let guide = CGRect(origin: origin, size: guideSize)
            ok = ok && display.contains(guide) && !guide.intersects(frame)
        }
        let compact = CGRect(x: 0, y: 0, width: 1024, height: 740)
        let position = PermissionGuide.placement(beside: compact, within: compact, size: guideSize)
        ok = ok && compact.contains(CGRect(origin: position, size: guideSize))
        print("permission guide placement=\(ok)")
        let oldFormat = Prefs.saveFormat
        let oldRetina = Prefs.retinaDownscale
        let oldShow = Prefs.showAfterCapture
        let oldCopy = Prefs.copyAfterCapture
        let oldSaveAfter = Prefs.saveAfterCapture
        let oldDirectory = Prefs.saveDirectory
        let oldCancel = Prefs.cancelOnAppSwitch
        let oldWindowHotKey = Prefs.windowHotKey
        func restore() {
            Prefs.saveFormat = oldFormat
            Prefs.retinaDownscale = oldRetina
            Prefs.showAfterCapture = oldShow
            Prefs.copyAfterCapture = oldCopy
            Prefs.saveAfterCapture = oldSaveAfter
            Prefs.saveDirectory = oldDirectory
            Prefs.cancelOnAppSwitch = oldCancel
            Prefs.windowHotKey = oldWindowHotKey
        }

        let controller = SettingsWindowController()
        controller.showWindow(nil)
        controller.window?.contentView?.layoutSubtreeIfNeeded()

        Prefs.saveFormat = .jpeg
        Prefs.retinaDownscale = true
        Prefs.showAfterCapture = true
        Prefs.copyAfterCapture = true
        Prefs.saveAfterCapture = false
        controller.refreshForDiagnostics()
        let state = controller.stateForDiagnostics()
        print("settings state=\(state)")
        ok = ok && state["tab"] as? Int == 0
        ok = ok && state["format"] as? Int == SaveFormat.allCases.firstIndex(of: .jpeg)
        ok = ok && state["retina"] as? Bool == true
        ok = ok && state["show"] as? Bool == true
        ok = ok && state["copy"] as? Bool == true
        ok = ok && state["save"] as? Bool == false
        ok = ok && state["cancelOnSwitch"] as? Bool == Prefs.cancelOnAppSwitch
        ok = ok && (state["switchWidth"] as? CGFloat) == 42
        ok = ok && (state["switchHeight"] as? CGFloat) == 24
        ok = ok && (state["launchWidth"] as? CGFloat) == 42
        ok = ok && (state["launchHeight"] as? CGFloat) == 24
        ok = ok && (state["windowWidth"] as? CGFloat) == 530

        // 真正检查控件命中与 action 链路，而不是只看偏好值。
        let interaction = controller.interactionDiagnostics()
        print("settings interaction=\(interaction)")
        ok = ok && interaction.values.allSatisfy { $0 }

        let beforeRetina = Prefs.retinaDownscale
        controller.pressRetinaForDiagnostics()
        ok = ok && Prefs.retinaDownscale != beforeRetina
        controller.pressRetinaForDiagnostics()

        let beforeFast = Prefs.fastCapture
        controller.pressFastCaptureForDiagnostics()
        ok = ok && Prefs.fastCapture != beforeFast
        if Prefs.fastCapture { ok = ok && Prefs.copyAfterCapture }
        controller.pressFastCaptureForDiagnostics()

        let beforeCancel = Prefs.cancelOnAppSwitch
        controller.pressCancelOnSwitchForDiagnostics()
        ok = ok && Prefs.cancelOnAppSwitch != beforeCancel
        controller.pressCancelOnSwitchForDiagnostics()

        controller.selectFormatForDiagnostics(0)
        ok = ok && Prefs.saveFormat == .automatic
        controller.selectFormatForDiagnostics(2)
        ok = ok && Prefs.saveFormat == SaveFormat.allCases[2]
        controller.selectFormatForDiagnostics(1)
        ok = ok && Prefs.saveFormat == SaveFormat.allCases[1]

        var openedSystemSettings = false
        controller.setOpenSystemSettingsHandlerForDiagnostics { openedSystemSettings = true }
        controller.pressPermissionForDiagnostics()
        ok = ok && openedSystemSettings
        controller.setOpenSystemSettingsHandlerForDiagnostics(nil)

        // 占用检测：重复、系统符号快捷键、无法注册三条路径都要有结果。
        let oldRegionHotKey = Prefs.regionHotKey
        let duplicateCombo = oldRegionHotKey.isValid ? oldRegionHotKey : Prefs.defaultRegion
        Prefs.regionHotKey = duplicateCombo
        Prefs.windowHotKey = duplicateCombo
        let duplicate = controller.validateHotKeyForDiagnostics(duplicateCombo, slot: .window)
        Prefs.regionHotKey = oldRegionHotKey
        Prefs.windowHotKey = oldWindowHotKey
        let systemTaken = controller.validateHotKeyForDiagnostics(
            KeyCombo(keyCode: 49, modifiers: UInt32(cmdKey), display: "⌘Space"),
            slot: .region
        )
        let invalid = controller.validateHotKeyForDiagnostics(.unset, slot: .region)
        print("settings hotkey validation duplicate=\(duplicate ?? "nil") system=\(systemTaken ?? "nil") invalid=\(invalid ?? "nil")")
        ok = ok && duplicate == L("key.duplicate")
        ok = ok && systemTaken == L("key.system")
        ok = ok && invalid == L("key.failed")

        controller.selectTabForSnapshot(1)
        let shortcutState = controller.stateForDiagnostics()
        ok = ok && controller.currentTabForDiagnostics() == 1
        ok = ok && shortcutState["generalHidden"] as? Bool == true
        ok = ok && shortcutState["shortcutHidden"] as? Bool == false
        controller.selectTabForSnapshot(2)
        let aboutState = controller.stateForDiagnostics()
        ok = ok && controller.currentTabForDiagnostics() == 2
        ok = ok && aboutState["aboutHidden"] as? Bool == false

        let issues = controller.layoutIssuesForDiagnostics()
        let metrics = controller.pageMetricsForDiagnostics()
        print("settings layout issues=\(issues) metrics=\(metrics)")
        ok = ok && issues.isEmpty
        // 关于页在原有布局下新增 16pt 间距和 32pt 引导按钮。
        // HTML 基线：分组标题 18pt，关于页按各行实际行高计算（不含 73pt 顶栏）。
        ok = ok && metrics["generalHeight"] == 688
        ok = ok && metrics["shortcutHeight"] == 427
        ok = ok && metrics["aboutHeight"] == 293 + 16 + 32
        controller.close()

        let replayOK = checkGuideReplay()
        print("settings guide replay=\(replayOK)")
        ok = ok && replayOK

        // 格式与 Retina 缩放必须真的写进文件，而不是只改设置值。
        guard let base = testImage(width: 80, height: 40) else {
            print("settings test: cannot make image")
            restore()
            exit(1)
        }
        let dir = URL(fileURLWithPath: "/tmp/snapkit-settings-test", isDirectory: true)
        try? FileManager.default.removeItem(at: dir)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        for format in SaveFormat.allCases {
            let output = ImageExporter.Output(base, format: format, targetPointSize: CGSize(width: 40, height: 20))
            let url = dir.appendingPathComponent(output.defaultFileName)
            do {
                try output.save(to: url)
                let source = CGImageSourceCreateWithURL(url as CFURL, nil)
                let type = source.flatMap { CGImageSourceGetType($0) } as String?
                let image = source.flatMap { CGImageSourceCreateImageAtIndex($0, 0, nil) }
                let expected: UTType = format == .jpeg ? .jpeg : .png
                print("settings save \(format.rawValue): \(type ?? "nil") .\(url.pathExtension)")
                ok = ok && image?.width == 40 && image?.height == 20 && type == expected.identifier
                    && url.pathExtension == (expected == .jpeg ? "jpg" : "png")
            } catch {
                print("settings save \(format.rawValue) failed: \(error)")
                ok = false
            }
        }

        guard let gradient = gradientSample() else { restore(); exit(1) }
        guard let sample = CGContext(data: nil, width: 128, height: 128, bitsPerComponent: 8, bytesPerRow: 512,
                                     space: CGColorSpaceCreateDeviceRGB(),
                                     bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
              let buffer = sample.data?.assumingMemoryBound(to: UInt8.self) else { restore(); exit(1) }
        for i in stride(from: 0, to: 128 * 512, by: 4) {
            for c in 0..<3 { buffer[i + c] = .random(in: 0...255) }
            buffer[i + 3] = 255
        }
        let noise = sample.makeImage()!
        sample.clear(CGRect(x: 0, y: 0, width: 20, height: 20))
        let transparent = sample.makeImage()!
        ok = ok && ImageExporter.Output(noise, format: .automatic).contentType == .jpeg
        ok = ok && ImageExporter.Output(transparent, format: .automatic).contentType == .png
        let gradientOutput = ImageExporter.Output(gradient, format: .automatic)
        let textOutput = ImageExporter.Output(demoImage(), format: .automatic)
        print("automatic gradient=\(gradientOutput.fileExtension) annotated UI=\(textOutput.fileExtension)")
        ok = ok && gradientOutput.contentType == .jpeg && textOutput.contentType == .png
        ok = ok && ImageExporter.Output(gradient, format: .png).contentType == .png
        ok = ok && Prefs.defaultSaveDirectory == URL.documentsDirectory.appendingPathComponent("perch", isDirectory: true)

        // 自动保存路径与「不显示浮层」应协同工作。
        Prefs.saveDirectory = dir
        Prefs.saveFormat = .automatic
        Prefs.retinaDownscale = true
        Prefs.showAfterCapture = false
        Prefs.copyAfterCapture = false
        Prefs.saveAfterCapture = true
        let coordinator = CaptureCoordinator()
        let screen = NSScreen.main ?? NSScreen.screens[0]
        let before = Set((try? FileManager.default.contentsOfDirectory(atPath: dir.path)) ?? [])
        coordinator.deliverCapture(
            base,
            screen: screen,
            captureRect: CGRect(x: 0, y: 0, width: 40, height: 20)
        )
        let after = Set((try? FileManager.default.contentsOfDirectory(atPath: dir.path)) ?? [])
        let saved = after.subtracting(before)
        print("settings autosave new=\(saved.sorted()) editors=\(coordinator.editorCount)")
        ok = ok && coordinator.editorCount == 0
        ok = ok && saved.count == 1 && saved.first?.hasSuffix(".png") == true
        Prefs.retinaDownscale = false
        for _ in 0..<2 {
            coordinator.deliverCapture(gradient, screen: screen, captureRect: screen.frame)
        }
        let files = (try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)) ?? []
        let photos = files.filter { $0.pathExtension == "jpg" && !before.contains($0.lastPathComponent) }
        print("automatic JPEG files=\(photos.count)")
        ok = ok && photos.count == 2 && photos.allSatisfy { url in
            guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
                  let decoded = CGImageSourceCreateImageAtIndex(source, 0, nil) else { return false }
            return CGImageSourceGetType(source) as String? == UTType.jpeg.identifier
                && decoded.width == gradient.width && decoded.height == gradient.height
        }

        restore()
        try? FileManager.default.removeItem(at: dir)
        print("SETTINGS TEST: \(ok ? "OK" : "FAIL")")
        exit(ok ? 0 : 1)
    }

    private static func gradientSample() -> CGImage? {
        let space = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(data: nil, width: 512, height: 256, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
              let gradient = CGGradient(colorSpace: space, colorComponents: [0,0,1,1, 1,1,0,1],
                                        locations: nil, count: 2) else { return nil }
        ctx.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: 512, y: 0), options: [])
        return ctx.makeImage()
    }

    private static func testImage(width: Int, height: Int) -> CGImage? {
        guard let ctx = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        ctx.setFillColor(NSColor.systemBlue.cgColor)
        ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))
        ctx.setFillColor(NSColor.white.cgColor)
        ctx.fill(CGRect(x: width / 4, y: height / 4, width: width / 2, height: height / 2))
        return ctx.makeImage()
    }

    private static func shortcutRecorderTest() {
        var ok = true
        let combo = KeyCombo(keyCode: 49, modifiers: 0, display: "⌃⌥Space")
        let recorder = HotKeyRecorderView(combo: combo)
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 420, height: 100),
            styleMask: [.titled],
            backing: .buffered,
            defer: false
        )
        let container = NSView()
        window.contentView = container
        container.addSubview(recorder)
        NSLayoutConstraint.activate([
            recorder.centerXAnchor.constraint(equalTo: container.centerXAnchor),
            recorder.centerYAnchor.constraint(equalTo: container.centerYAnchor)
        ])
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)

        ok = ok && recorder.badgePartsForDiagnostics == ["⌃", "⌥", "Space"]
        print("shortcut badges=\(recorder.badgePartsForDiagnostics)")

        recorder.beginRecordingForDiagnostics()
        print("shortcut recording=\(recorder.isRecordingForDiagnostics) pill=\(recorder.recordingPillVisibleForDiagnostics) breathing=\(recorder.recordingPillBreathingForDiagnostics)")
        ok = ok && recorder.isRecordingForDiagnostics
        ok = ok && recorder.recordingPillVisibleForDiagnostics
        ok = ok && recorder.recordingPillBreathingForDiagnostics
        ok = ok && recorder.recordingPillDotBreathingForDiagnostics
        ok = ok && !recorder.recordingPillFrameBreathingForDiagnostics

        recorder.setStatus(.registered)
        let dotColor = recorder.statusDotColorForDiagnostics
        ok = ok && dotColor?.usingColorSpace(.sRGB)?.greenComponent ?? 0 > 0.5
        print("shortcut statusDot=\(String(describing: dotColor))")

        recorder.cancelRecording()
        print("shortcut cancelled recording=\(recorder.isRecordingForDiagnostics) pill=\(recorder.recordingPillVisibleForDiagnostics) breathing=\(recorder.recordingPillBreathingForDiagnostics)")
        ok = ok && !recorder.isRecordingForDiagnostics
        ok = ok && !recorder.recordingPillVisibleForDiagnostics
        ok = ok && !recorder.recordingPillBreathingForDiagnostics

        // 再录一次，确认真实按键会更新徽标并结束录制。
        var changed: KeyCombo?
        recorder.onChange = { changed = $0 }
        recorder.beginRecordingForDiagnostics()
        let event = NSEvent.keyEvent(
            with: .keyDown,
            location: .zero,
            modifierFlags: [.control, .option],
            timestamp: ProcessInfo.processInfo.systemUptime,
            windowNumber: window.windowNumber,
            context: nil,
            characters: "a",
            charactersIgnoringModifiers: "a",
            isARepeat: false,
            keyCode: 0
        )
        if let event { recorder.keyDown(with: event) }
        print("shortcut recorded=\(changed?.display ?? "nil") badges=\(recorder.badgePartsForDiagnostics)")
        ok = ok && changed?.display == "⌃⌥A"
        ok = ok && recorder.badgePartsForDiagnostics == ["⌃", "⌥", "A"]
        ok = ok && !recorder.isRecordingForDiagnostics
        var cleared: KeyCombo?
        recorder.onChange = { cleared = $0 }
        recorder.clearForDiagnostics()
        ok = ok && recorder.isUnsetForDiagnostics
        ok = ok && recorder.badgePartsForDiagnostics.isEmpty
        ok = ok && cleared?.display == ""

        window.close()
        print("SHORTCUT RECORDER TEST: \(ok ? "OK" : "FAIL")")
        exit(ok ? 0 : 1)
    }

    private static func snapshotShortcutRecording() {
        let controller = SettingsWindowController()
        controller.showWindow(nil)
        controller.selectTabForSnapshot(1)
        controller.beginShortcutRecordingForSnapshot()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) {
            if let window = controller.window {
                captureWindow(window, to: "/tmp/snapkit-settings-shortcuts-recording.png") {
                    controller.close()
                    NSApp.terminate(nil)
                }
            } else {
                controller.close()
                NSApp.terminate(nil)
            }
        }
    }

    private static func snapshotShortcutStatus() {
        let controller = SettingsWindowController()
        controller.showWindow(nil)
        controller.updateHotKeyStates([
            .region: .registered,
            .window: .systemConflict,
            .fullscreen: .failed,
            .ocr: .noResponse
        ])
        controller.selectTabForSnapshot(1)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
            if let window = controller.window {
                captureWindow(window, to: "/tmp/snapkit-settings-shortcuts-status.png") {
                    controller.close()
                    NSApp.terminate(nil)
                }
            } else {
                controller.close()
                NSApp.terminate(nil)
            }
        }
    }

    /// 设置窗口使用 setFrame 自适应高度，离屏 cacheDisplay 在延迟布局后可能拿到
    /// 未重绘的图层树；这里用 ScreenCaptureKit 按窗口号抓真实上屏内容。
    private static func captureWindow(_ window: NSWindow, to path: String, then finish: @escaping () -> Void) {
        let scale = window.backingScaleFactor
        let frame = window.frame
        let screen = window.screen ?? NSScreen.main!
        Task { @MainActor in
            do {
                let image = try await ScreenCapturer.captureWindow(id: CGWindowID(window.windowNumber), scale: scale)
                let cgRect = CGRect(
                    x: frame.origin.x * scale,
                    y: (screen.frame.maxY - frame.maxY) * scale,
                    width: frame.width * scale,
                    height: frame.height * scale
                ).integral
                let clipped = image.cropping(to: cgRect.intersection(CGRect(x: 0, y: 0, width: image.width, height: image.height)))
                if let clipped,
                   let data = ImageExporter.pngData(clipped) {
                    try? data.write(to: URL(fileURLWithPath: path))
                    print("snapshot: \(path)")
                } else {
                    snapshot(window, to: path)
                }
                finish()
            } catch {
                print("snapshot failed: \(error)")
                snapshot(window, to: path)
                finish()
            }
        }
    }

    private static func snapshotSettings() {
        let controller = SettingsWindowController()
        controller.showWindow(nil)
        let names = ["general", "shortcuts", "about"]

        func step(_ index: Int) {
            guard index < names.count else {
                controller.close()
                NSApp.terminate(nil)
                return
            }
            controller.selectTabForSnapshot(index)
            controller.window?.contentView?.layoutSubtreeIfNeeded()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
                if let window = controller.window {
                    captureWindow(window, to: "/tmp/snapkit-settings-\(names[index]).png") {
                        step(index + 1)
                    }
                } else {
                    step(index + 1)
                }
            }
        }
        step(0)
    }

    private static func snapshotToolbarStates() {
        guard let screen = NSScreen.main ?? NSScreen.screens.first else {
            NSApp.terminate(nil)
            return
        }
        let image = demoImage()
        let rect = CGRect(
            x: screen.frame.midX - CGFloat(image.width) / 2,
            y: screen.frame.midY - CGFloat(image.height) / 2,
            width: CGFloat(image.width),
            height: CGFloat(image.height)
        )
        let controller = InlineEditorController(image: image, screen: screen, captureRect: rect)
        controller.showWindow(nil)
        controller.beginPinEditing()
        guard let canvas = controller.window?.contentView as? InlineCanvasView else {
            NSApp.terminate(nil)
            return
        }
        let states: [(String, AnnotationTool)] = [
            ("select", .select),
            ("rectangle", .rectangle),
            ("text", .text),
            ("mosaic", .mosaic),
            ("focus", .pen)
        ]
        func capture(_ index: Int) {
            guard index < states.count else {
                NSApp.terminate(nil)
                return
            }
            let state = states[index]
            controller.setToolForSnapshot(state.1)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                if let window = controller.window {
                    controller.updateMousePassthrough(at: CGPoint(x: canvas.imageRect.midX, y: canvas.imageRect.midY))
                    window.contentView?.layoutSubtreeIfNeeded()
                    if state.0 == "focus", let editor = window as? InlineEditorWindow {
                        for code: UInt16 in [97, 124] {
                            if let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [.function],
                                timestamp: 0, windowNumber: window.windowNumber, context: nil, characters: "",
                                charactersIgnoringModifiers: "", isARepeat: false, keyCode: code) {
                                _ = editor.keyHandler?(event)
                            }
                        }
                    }
                    window.displayIfNeeded()
                    print("toolbar \(state.0) key=\(window.isKeyWindow) active=\(NSApp.isActive) frame=\(controller.toolbarSizeForDiagnostics()) groups=\(controller.visibleOptionGroups())")
                    snapshot(window, to: "/tmp/snapkit-toolbar-\(state.0).png")
                }
                capture(index + 1)
            }
        }
        _ = canvas
        capture(0)
    }

    private static func snapshotTextInput() {
        guard let screen = NSScreen.main ?? NSScreen.screens.first else {
            NSApp.terminate(nil)
            return
        }
        let image = demoImage()
        let rect = CGRect(
            x: screen.frame.midX - CGFloat(image.width) / 2,
            y: screen.frame.midY - CGFloat(image.height) / 2,
            width: CGFloat(image.width),
            height: CGFloat(image.height)
        )
        // 让指针落在截图内，快照里能看到工具条。
        CGWarpMouseCursorPosition(CGPoint(x: rect.midX, y: rect.midY))
        let controller = InlineEditorController(image: image, screen: screen, captureRect: rect)
        controller.showWindow(nil)
        controller.beginPinEditing()
        guard let canvas = controller.window?.contentView as? InlineCanvasView else {
            NSApp.terminate(nil)
            return
        }

        let fillMode = CommandLine.arguments.contains("--fill-text")
        if fillMode {
            canvas.textBackgroundFill = true
        }
        canvas.tool = .text
        let point = canvas.viewPoint(forImagePoint: CGPoint(x: 260, y: 260))
        if let down = NSEvent.mouseEvent(
            with: .leftMouseDown,
            location: point,
            modifierFlags: [],
            timestamp: ProcessInfo.processInfo.systemUptime,
            windowNumber: controller.window?.windowNumber ?? 0,
            context: nil,
            eventNumber: 0,
            clickCount: 1,
            pressure: 0.5
        ) {
            canvas.mouseDown(with: down)
        }
        if let field = canvas.subviews.compactMap({ $0 as? NSTextField }).first,
           let editor = field.currentEditor() {
            editor.string = "透明输入框会随文字变宽"
            controller.controlTextDidChange(
                Notification(name: NSControl.textDidChangeNotification, object: field)
            )
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
            let suffix = fillMode ? "-fill" : ""
            if let window = controller.window {
                snapshot(window, to: "/tmp/snapkit-text-input\(suffix).png")
            }
            if let field = canvas.subviews.compactMap({ $0 as? NSTextField }).first,
               let action = field.action {
                NSApp.sendAction(action, to: field.target, from: field)
            }
            canvas.selectedIndex = nil
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                if let window = controller.window {
                    snapshot(window, to: "/tmp/snapkit-text-committed\(suffix).png")
                }
                NSApp.terminate(nil)
            }
        }
    }


    private static func editorPersistenceTest() {
        guard let screen = NSScreen.main ?? NSScreen.screens.first else {
            print("EDITOR PASSTHROUGH: FAIL no screen")
            exit(1)
        }
        let image = demoImage()
        let rect = CGRect(
            x: screen.frame.midX - CGFloat(image.width) / 2,
            y: screen.frame.midY - CGFloat(image.height) / 2,
            width: CGFloat(image.width),
            height: CGFloat(image.height)
        )
        let controller = InlineEditorController(image: image, screen: screen, captureRect: rect)
        controller.showWindow(nil)
        guard let window = controller.window,
              let canvas = window.contentView as? InlineCanvasView else {
            print("EDITOR PASSTHROUGH: FAIL no window")
            exit(1)
        }
        let bar = controller.toolbarForDiagnostics
        let empty = CGPoint(x: 8, y: 8)
        let center = CGPoint(x: canvas.imageRect.midX, y: canvas.imageRect.midY)
        let menu = CGPoint(x: bar.frame.midX, y: bar.frame.midY)
        controller.updateMousePassthrough(at: empty)
        controller.updateMousePassthrough(at: menu)
        let hidden = bar.isHidden && window.ignoresMouseEvents && window.isVisible
        controller.updateMousePassthrough(at: center)
        let corners = canvas.subviews.compactMap { $0 as? PinCornerButton }
        let inside = bar.isHidden && !window.ignoresMouseEvents && canvas.acceptsFirstMouse(for: nil)
            && corners.count == 2 && corners.allSatisfy { !$0.isHidden }
        let commands = canvas.menu?.items.filter { !$0.isSeparatorItem }.map(\.title) ?? []
        let original = canvas.imageRect
        canvas.imageRect = original.insetBy(dx: 50, dy: 32)
        canvas.restoreScale()
        let scaleOK = canvas.imageRect == original
        controller.beginPinEditing()
        controller.updateMousePassthrough(at: empty)
        let pinned = !bar.isHidden && window.ignoresMouseEvents && corners.allSatisfy { $0.isHidden }
        controller.updateMousePassthrough(at: menu)
        let usable = !bar.isHidden && !window.ignoresMouseEvents
        let changesPersist = controller.checkPinEditingForDiagnostics()
        print("editing=\(changesPersist) managed=\(window.collectionBehavior.contains(.managed))")

        controller.updateMousePassthrough(at: empty)
        var ok = changesPersist && window.collectionBehavior.contains(.managed) && window.level == .floating && hidden && inside && scaleOK && pinned && usable && bar.isHidden && window.ignoresMouseEvents && window.isVisible
            && commands == [L("copy"), L("download"), L("edit"), L("restore"), L("close")]
        print("hidden=\(hidden) corners=\(inside) scale=\(scaleOK) fixed=\(pinned) usable=\(usable) commands=\(commands)")
        if let other = NSScreen.screens.first(where: { $0 !== screen }) {
            controller.updateMousePassthrough(at: center)
            func send(_ type: NSEvent.EventType, _ global: CGPoint) {
                guard let e = NSEvent.mouseEvent(with: type, location: window.convertPoint(fromScreen: global),
                    modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                    context: nil, eventNumber: 1, clickCount: 1, pressure: 1) else { ok = false; return }
                switch type {
                case .leftMouseDown: canvas.mouseDown(with: e)
                case .leftMouseDragged: canvas.mouseDragged(with: e)
                default: canvas.mouseUp(with: e)
                }
            }
            let grip = CGPoint(x: rect.midX + 10, y: rect.midY + 5)
            send(.leftMouseDown, grip)
            for destination in [other, screen] {
                let goal = CGPoint(x: destination.frame.midX + 10, y: destination.frame.midY + 5)
                send(.leftMouseDragged, goal)
                let actual = window.convertToScreen(canvas.imageRect)
                ok = ok && window.frame == destination.frame && actual.size == rect.size
                    && abs(actual.midX + 10 - goal.x) < 1 && abs(actual.midY + 5 - goal.y) < 1
                    && canvas.bounds.contains(bar.frame)
                print("drag screen=\(window.frame) image=\(actual)")
            }
            send(.leftMouseUp, grip)
        }
        print("EDITOR PASSTHROUGH: \(ok ? "OK" : "FAIL")")
        controller.close()
        exit(ok ? 0 : 1)
    }

    private static func snapshotAnnotationSelection() {
        let size = NSSize(width: 720, height: 480)
        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        let image = demoImage()
        let canvas = InlineCanvasView(
            image: image,
            imageRect: CGRect(x: 40, y: 40, width: 640, height: 400)
        )
        canvas.frame = CGRect(origin: .zero, size: size)

        var rectangle = Annotation(
            tool: .rectangle,
            start: CGPoint(x: 70, y: 90),
            end: CGPoint(x: 260, y: 230)
        )
        rectangle.color = .systemRed
        rectangle.lineWidth = 4

        var text = Annotation(
            tool: .text,
            start: CGPoint(x: 300, y: 170),
            end: CGPoint(x: 300, y: 170)
        )
        text.text = "二次编辑"
        text.color = .systemBlue
        text.fontSize = 28

        var arrow = Annotation(
            tool: .arrow,
            start: CGPoint(x: 360, y: 90),
            end: CGPoint(x: 540, y: 190)
        )
        arrow.color = .systemPurple
        arrow.lineWidth = 4

        canvas.annotations = [rectangle, text, arrow]
        canvas.tool = .rectangle
        canvas.selectedIndex = 0
        window.contentView = canvas
        window.orderFrontRegardless()

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
            snapshot(window, to: "/tmp/snapkit-annotation-selection.png")
            canvas.tool = .arrow
            canvas.selectedIndex = 2
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
                snapshot(window, to: "/tmp/snapkit-arrow-selection.png")
                var rotated = canvas.annotations
                rotated[1].rotation = -.pi / 7
                canvas.annotations = rotated
                canvas.tool = .text
                canvas.selectedIndex = 1
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
                    snapshot(window, to: "/tmp/snapkit-text-selection.png")
                    canvas.selectedIndex = nil
                    let hoverPoint = canvas.viewPoint(forImagePoint: CGPoint(x: 150, y: 150))
                    if let move = NSEvent.mouseEvent(
                        with: .mouseMoved,
                        location: hoverPoint,
                        modifierFlags: [],
                        timestamp: ProcessInfo.processInfo.systemUptime,
                        windowNumber: window.windowNumber,
                        context: nil,
                        eventNumber: 0,
                        clickCount: 1,
                        pressure: 0
                    ) {
                        canvas.mouseMoved(with: move)
                    }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
                        snapshot(window, to: "/tmp/snapkit-hover.png")
                        NSApp.terminate(nil)
                    }
                }
            }
        }
    }

    private static func snapshotPin() {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString("SnapKit 剪贴板钉图\n支持中文与多行文字，\n自动换行并以图片显示。", forType: .string)
        guard let image = ClipboardPin.read()?.image else {
            print("PIN RENDER: FAIL")
            NSApp.terminate(nil)
            return
        }
        let rep = NSBitmapImageRep(cgImage: image)
        if let data = rep.representation(using: .png, properties: [:]) {
            try? data.write(to: URL(fileURLWithPath: "/tmp/snapkit-pin-render.png"))
        }
        print("PIN RENDER: OK \(image.width)x\(image.height)")
        NSApp.terminate(nil)
    }

    private static func snapshotInline() {
        guard let screen = NSScreen.main ?? NSScreen.screens.first else {
            NSApp.terminate(nil)
            return
        }
        let image = demoImage()
        let rect = CGRect(
            x: screen.frame.midX - CGFloat(image.width) / 2,
            y: screen.frame.midY - CGFloat(image.height) / 2,
            width: CGFloat(image.width),
            height: CGFloat(image.height)
        )
        let controller = InlineEditorController(image: image, screen: screen, captureRect: rect)
        controller.showWindow(nil)

        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
            if let window = controller.window {
                snapshot(window, to: "/tmp/snapkit-inline-ui.png")
            }
            NSApp.terminate(nil)
        }
    }

    private static func snapshotOCRHUD() {
        guard let screen = NSScreen.main ?? NSScreen.screens.first else {
            NSApp.terminate(nil)
            return
        }
        let hud = OCRResultHUD()
        let rect = CGRect(
            x: screen.frame.midX - 160,
            y: screen.frame.midY - 100,
            width: 320,
            height: 200
        )
        hud.show("已识别 12 行，已复制", success: true, near: rect, on: screen)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
            if let window = hud.windowForSnapshot {
                snapshot(window, to: "/tmp/snapkit-ocr-hud.png")
            }
            hud.dismiss()
            NSApp.terminate(nil)
        }
    }

    private static func snapshotSelection() {
        let size = NSSize(width: 720, height: 480)
        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        let view = SelectionView(frame: NSRect(origin: .zero, size: size), mode: .region)
        view.backgroundImage = selectionDemoImage(size: size)
        view.isActiveScreen = true
        window.contentView = view
        window.orderFrontRegardless()

        view.simulatePointer(at: CGPoint(x: size.width / 2, y: size.height / 2))
        view.simulateSelection(
            from: CGPoint(x: 90, y: 90),
            to: CGPoint(x: 620, y: 380)
        )
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
            snapshot(view.window ?? window, to: "/tmp/snapkit-selection-ui.png")
            view.simulateColorFormat(rgb: true)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
                snapshot(view.window ?? window, to: "/tmp/snapkit-selection-rgb.png")
                NSApp.terminate(nil)
            }
        }
    }

    private static func selectionDemoImage(size: NSSize) -> CGImage {
        let image = NSImage(size: size)
        image.lockFocus()

        let halfW = size.width / 2
        let halfH = size.height / 2
        NSColor(calibratedRed: 1, green: 0, blue: 0, alpha: 1).setFill()
        NSRect(x: 0, y: halfH, width: halfW, height: halfH).fill()
        NSColor(calibratedRed: 0, green: 0.75, blue: 0.2, alpha: 1).setFill()
        NSRect(x: halfW, y: halfH, width: halfW, height: halfH).fill()
        NSColor(calibratedRed: 0.1, green: 0.25, blue: 1, alpha: 1).setFill()
        NSRect(x: 0, y: 0, width: halfW, height: halfH).fill()
        NSColor(calibratedWhite: 0.95, alpha: 1).setFill()
        NSRect(x: halfW, y: 0, width: halfW, height: halfH).fill()

        NSColor(calibratedRed: 1, green: 0, blue: 1, alpha: 1).setFill()
        NSRect(x: size.width / 2 - 3, y: size.height / 2 - 3, width: 6, height: 6).fill()

        let title = "SnapKit 取色"
        title.draw(
            at: NSPoint(x: 28, y: size.height - 60),
            withAttributes: [
                .font: NSFont.systemFont(ofSize: 28, weight: .bold),
                .foregroundColor: NSColor.white
            ]
        )

        image.unlockFocus()
        return image.cgImage(forProposedRect: nil, context: nil, hints: nil)!
    }

    private static func writePNG(_ image: CGImage, to path: String) {
        let rep = NSBitmapImageRep(cgImage: image)
        guard let data = rep.representation(using: .png, properties: [:]) else { return }
        try? data.write(to: URL(fileURLWithPath: path))
        print("snapshot: \(path)")
    }

    private static func snapshot(_ window: NSWindow, to path: String) {
        guard let view = window.contentView, view.bounds.width > 1 else { return }
        view.layoutSubtreeIfNeeded()
        guard let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return }
        view.cacheDisplay(in: view.bounds, to: rep)
        guard let data = rep.representation(using: .png, properties: [:]) else { return }
        try? data.write(to: URL(fileURLWithPath: path))
        print("snapshot: \(path)")
    }

    private static func demoImage() -> CGImage {
        let size = NSSize(width: 640, height: 400)
        let image = NSImage(size: size)
        image.lockFocus()

        NSColor(calibratedWhite: 0.97, alpha: 1).setFill()
        NSRect(origin: .zero, size: size).fill()

        NSColor.systemBlue.withAlphaComponent(0.85).setFill()
        NSBezierPath(roundedRect: NSRect(x: 36, y: 240, width: 220, height: 110), xRadius: 12, yRadius: 12).fill()

        NSColor.systemOrange.withAlphaComponent(0.9).setFill()
        NSBezierPath(ovalIn: NSRect(x: 330, y: 210, width: 170, height: 120)).fill()

        NSColor.systemGreen.withAlphaComponent(0.8).setFill()
        NSBezierPath(roundedRect: NSRect(x: 390, y: 60, width: 200, height: 90), xRadius: 8, yRadius: 8).fill()

        let title = "SnapKit 截图预览"
        title.draw(
            at: NSPoint(x: 36, y: 150),
            withAttributes: [
                .font: NSFont.systemFont(ofSize: 28, weight: .semibold),
                .foregroundColor: NSColor(calibratedWhite: 0.15, alpha: 1)
            ]
        )

        image.unlockFocus()
        return image.cgImage(forProposedRect: nil, context: nil, hints: nil)!
    }
}
