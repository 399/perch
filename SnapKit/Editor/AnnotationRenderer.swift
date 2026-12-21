import AppKit
import CoreText
import CoreImage

enum AnnotationRenderer {
    /// `scale` 用于把图像像素尺寸映射到当前绘图上下文（画布预览时 < 1，导出时为 1）。
    static func draw(
        _ annotations: [Annotation],
        in ctx: CGContext,
        source: CGImage,
        imageSize: CGSize,
        scale: CGFloat
    ) {
        // 每次重绘只保留本轮已算出的滤镜区域，重叠时直接复用，不递归重算。
        var patches: [Int: CGImage] = [:]
        for (index, annotation) in annotations.enumerated() {
            if annotation.tool == .mosaic {
                patches[index] = filteredRegion(annotation, source: source, imageSize: imageSize,
                    previous: annotations.prefix(index), patches: patches, scale: scale)
            }
            paint(annotation, patch: patches[index], in: ctx, imageSize: imageSize, scale: scale)
        }
    }

    private static func paint(
        _ annotation: Annotation,
        patch: CGImage?,
        in ctx: CGContext,
        imageSize: CGSize,
        scale: CGFloat
    ) {
        let width = max(1, annotation.lineWidth * scale)
        let color = annotation.color.usingColorSpace(.sRGB) ?? annotation.color

        switch annotation.tool {
        case .select:
            return
        case .rectangle:
            stroke(CGPath(rect: annotation.rect, transform: nil), ctx, color, width)
        case .ellipse:
            stroke(CGPath(ellipseIn: annotation.rect, transform: nil), ctx, color, width)
        case .line:
            let path = CGMutablePath()
            path.move(to: annotation.start)
            path.addLine(to: annotation.end)
            stroke(path, ctx, color, width)
        case .arrow:
            drawArrow(annotation, in: ctx, color: color, width: width, scale: scale)
        case .pen:
            drawFreehand(annotation, in: ctx, color: color, width: width, alpha: 1)
        case .highlighter:
            drawFreehand(annotation, in: ctx, color: color, width: width * 3.5, alpha: 0.32)
        case .text:
            drawText(annotation, in: ctx, color: color, scale: scale)
        case .mosaic:
            guard let patch else { return }
            let rect = annotation.rect.intersection(CGRect(origin: .zero, size: imageSize))
            ctx.saveGState()
            ctx.clip(to: rect)
            // 已含原图和先前标注，透明背景也必须替换而非叠加。
            ctx.setBlendMode(.copy)
            if annotation.mosaicStyle == .mosaic { ctx.interpolationQuality = .none }
            ctx.draw(patch, in: rect)
            ctx.restoreGState()
        }
    }

    // MARK: - 基础图元

    private static func stroke(_ path: CGPath, _ ctx: CGContext, _ color: NSColor, _ width: CGFloat) {
        ctx.saveGState()
        ctx.addPath(path)
        ctx.setStrokeColor(color.cgColor)
        ctx.setLineWidth(width)
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)
        ctx.strokePath()
        ctx.restoreGState()
    }

    private static func drawArrow(
        _ annotation: Annotation,
        in ctx: CGContext,
        color: NSColor,
        width: CGFloat,
        scale: CGFloat
    ) {
        let start = annotation.start
        let end = annotation.end
        let dx = end.x - start.x
        let dy = end.y - start.y
        let length = sqrt(dx * dx + dy * dy)
        guard length > 1 else { return }

        let angle = atan2(dy, dx)
        let headLength = min(max(10 * scale, width * 3.5), length * 0.5)
        let headAngle = CGFloat.pi / 7

        let path = CGMutablePath()
        path.move(to: start)
        path.addLine(to: end)
        path.move(to: end)
        path.addLine(to: CGPoint(
            x: end.x - headLength * cos(angle - headAngle),
            y: end.y - headLength * sin(angle - headAngle)
        ))
        path.move(to: end)
        path.addLine(to: CGPoint(
            x: end.x - headLength * cos(angle + headAngle),
            y: end.y - headLength * sin(angle + headAngle)
        ))

        stroke(path, ctx, color, width)
    }

    private static func drawFreehand(
        _ annotation: Annotation,
        in ctx: CGContext,
        color: NSColor,
        width: CGFloat,
        alpha: CGFloat
    ) {
        let points = annotation.points.isEmpty ? [annotation.start, annotation.end] : annotation.points
        guard let first = points.first else { return }

        let path = CGMutablePath()
        path.move(to: first)
        if points.count == 2 {
            path.addLine(to: points[1])
        } else {
            for point in points.dropFirst() { path.addLine(to: point) }
        }

        ctx.saveGState()
        ctx.addPath(path)
        ctx.setStrokeColor(color.withAlphaComponent(alpha).cgColor)
        ctx.setLineWidth(width)
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)
        ctx.strokePath()
        ctx.restoreGState()
    }

    private static func drawText(
        _ annotation: Annotation,
        in ctx: CGContext,
        color: NSColor,
        scale: CGFloat
    ) {
        guard !annotation.text.isEmpty else { return }
        let font = NSFont.systemFont(ofSize: max(1, annotation.fontSize * scale), weight: .semibold)
        // 有底色时文字反白，否则使用当前颜色填充。
        let fillColor = annotation.textBackgroundFill ? NSColor.white : color
        let attributes: [NSAttributedString.Key: Any] = [
            NSAttributedString.Key(kCTFontAttributeName as String): font,
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): fillColor.cgColor
        ]
        let line = CTLineCreateWithAttributedString(
            NSAttributedString(string: annotation.text, attributes: attributes)
        )

        ctx.saveGState()
        ctx.textMatrix = .identity
        let rect = textRect(for: annotation, scale: scale)
        let center = CGPoint(x: rect.midX, y: rect.midY)
        ctx.translateBy(x: center.x, y: center.y)
        ctx.rotate(by: annotation.rotation)
        ctx.translateBy(x: -center.x, y: -center.y)

        if annotation.textBackgroundFill {
            let radius = min(rect.height * 0.28, 10 * scale)
            ctx.addPath(CGPath(
                roundedRect: rect,
                cornerWidth: radius,
                cornerHeight: radius,
                transform: nil
            ))
            ctx.setFillColor(color.cgColor)
            ctx.fillPath()
        } else if annotation.textOutlineRatio <= 0.001 {
            // 无描边时保留轻微阴影，贴合桌面/浅色截图。
            ctx.setShadow(
                offset: CGSize(width: 0, height: -1),
                blur: 3,
                color: NSColor.black.withAlphaComponent(0.55).cgColor
            )
        }

        ctx.translateBy(x: annotation.start.x, y: annotation.start.y)

        // 先描边再填充：描边在字形外沿展开，填充盖住内部，得到参考图的空心黑边效果。
        if annotation.textOutlineRatio > 0.001 && !annotation.textBackgroundFill {
            ctx.setLineJoin(.round)
            ctx.setLineWidth(max(1, font.pointSize * annotation.textOutlineRatio * 2))
            ctx.setStrokeColor(NSColor.black.cgColor)
            ctx.setTextDrawingMode(.stroke)
            // CTLineDraw 会推进文本位置；描边和填充必须每次都从同一个基线开始。
            ctx.textPosition = .zero
            CTLineDraw(line, ctx)
        }

        ctx.setTextDrawingMode(.fill)
        ctx.textPosition = .zero
        CTLineDraw(line, ctx)
        ctx.restoreGState()
    }

    /// 文字未旋转时的包围盒（图像坐标）；画布和导出共用同一套尺寸规则。
    /// 宽度始终由文字本身决定，不带横向拉伸；描边/底色只增加等量的外扩留白。
    static func textRect(for annotation: Annotation, scale: CGFloat) -> CGRect {
        let font = NSFont.systemFont(ofSize: max(1, annotation.fontSize * scale), weight: .semibold)
        let width = (annotation.text as NSString).size(withAttributes: [.font: font]).width
        let padding = textExtraPadding(for: annotation, fontPointSize: font.pointSize)
        // 用字体真实的 ascent/descent 包住字形，避免字母顶部超出底色框。
        let ascent = font.ascender
        let descent = max(0, -font.descender)
        let leading = max(0, font.leading)
        let contentHeight = ascent + descent + leading
        return CGRect(
            x: annotation.start.x - padding,
            y: annotation.start.y - descent - padding,
            width: max(4, width) + padding * 2,
            height: contentHeight + padding * 2
        )
    }

    /// 描边或底色需要的外扩距离（图像像素），用于文字包围盒和选中框。
    static func textExtraPadding(
        for annotation: Annotation,
        fontPointSize: CGFloat
    ) -> CGFloat {
        if annotation.textBackgroundFill {
            return fontPointSize * 0.22
        }
        guard annotation.textOutlineRatio > 0.001 else { return 0 }
        return fontPointSize * annotation.textOutlineRatio
    }

    private static let ciContext = CIContext(options: [.cacheIntermediates: false])

    private static func filteredRegion(
        _ annotation: Annotation, source: CGImage, imageSize: CGSize,
        previous: ArraySlice<Annotation>, patches: [Int: CGImage], scale: CGFloat
    ) -> CGImage? {
        let rect = annotation.rect.intersection(CGRect(origin: .zero, size: imageSize))
        guard rect.width >= 2, rect.height >= 2 else { return nil }
        let region = rect.integral
        let crop = CGRect(x: region.minX, y: imageSize.height - region.maxY,
                          width: region.width, height: region.height)
        guard var input = source.cropping(to: crop) else { return nil }
        if previous.contains(where: { $0.tool != .mosaic || $0.rect.intersects(region) }) {
            // 按原图像素、左下原点合成局部画面，不把选框、工具条或控制点带入滤镜。
            guard let local = CGContext(data: nil, width: input.width, height: input.height,
                bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
            local.translateBy(x: -region.minX, y: -region.minY)
            local.draw(input, in: region)
            for i in previous.indices {
                paint(previous[i], patch: patches[i], in: local, imageSize: imageSize, scale: scale)
            }
            guard let composite = local.makeImage() else { return nil }
            input = composite
        }
        let density = min(max(annotation.mosaicDensity, 0.05), 1)
        if annotation.mosaicStyle == .gaussian, let blurred = gaussian(input, density: density) {
            return blurred
        }
        return pixelated(input, rect: rect, density: density)
    }

    private static func pixelated(_ cropped: CGImage, rect: CGRect, density: CGFloat) -> CGImage? {
        let block = max(3, 6 + density * 30)
        let smallWidth = max(1, Int((rect.width / block).rounded()))
        let smallHeight = max(1, Int((rect.height / block).rounded()))

        guard let smallCtx = CGContext(
            data: nil,
            width: smallWidth,
            height: smallHeight,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }

        smallCtx.interpolationQuality = .none
        smallCtx.draw(cropped, in: CGRect(x: 0, y: 0, width: smallWidth, height: smallHeight))
        return smallCtx.makeImage()
    }

    private static func gaussian(_ cropped: CGImage, density: CGFloat) -> CGImage? {
        let input = CIImage(cgImage: cropped).clampedToExtent()
        guard let filter = CIFilter(name: "CIGaussianBlur") else { return nil }
        filter.setValue(input, forKey: kCIInputImageKey)
        filter.setValue(3 + density * 26, forKey: kCIInputRadiusKey)
        let extent = CGRect(origin: .zero, size: CGSize(width: cropped.width, height: cropped.height))
        guard let output = filter.outputImage?.cropped(to: extent) else { return nil }
        return ciContext.createCGImage(output, from: extent)
    }
}
