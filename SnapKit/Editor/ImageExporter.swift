import AppKit
import ImageIO
import UniformTypeIdentifiers

enum ImageExporter {
    /// 把原图与标注合成为最终位图（原始像素尺寸）。
    static func render(image: CGImage, annotations: [Annotation]) -> CGImage? {
        // 没有标注时直接复用原图，省掉一份与截图等大的位图和绘制时间。
        guard !annotations.isEmpty else { return image }

        let width = image.width
        let height = image.height
        guard width > 0, height > 0 else { return nil }

        guard let ctx = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }

        ctx.interpolationQuality = .high
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        AnnotationRenderer.draw(
            annotations,
            in: ctx,
            source: image,
            imageSize: CGSize(width: width, height: height),
            scale: 1
        )
        return ctx.makeImage()
    }

    static func pngData(_ image: CGImage, pointSize: CGSize? = nil) -> Data? {
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(
            data as CFMutableData,
            UTType.png.identifier as CFString,
            1,
            nil
        ) else { return nil }
        // 剪贴板只写显示密度，不重采样。支持 DPI 的应用可恢复截图的逻辑尺寸。
        var properties: [CFString: Any] = [:]
        if let size = pointSize, size.width > 0, size.height > 0 {
            properties[kCGImagePropertyDPIWidth] = 72 * CGFloat(image.width) / size.width
            properties[kCGImagePropertyDPIHeight] = 72 * CGFloat(image.height) / size.height
        }
        CGImageDestinationAddImage(destination, image, properties as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { return nil }
        return data as Data
    }

    static func copyToPasteboard(_ image: CGImage, pointSize: CGSize? = nil) {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()

        // 无边框截图通常很大；只编码 PNG，避免再生成一份未压缩 TIFF
        // 让剪贴板内存翻倍。PNG 已是 macOS 应用通用的图片粘贴格式。
        if let png = pngData(image, pointSize: pointSize) {
            pasteboard.setData(png, forType: .png)
        } else if let tiff = NSBitmapImageRep(cgImage: image).tiffRepresentation {
            // 只在 PNG 编码失败时兜底，正常路径不会走这里。
            pasteboard.setData(tiff, forType: .tiff)
        }
    }

    static func defaultFileName(format: SaveFormat = Prefs.saveFormat) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd 'at' HH.mm.ss"
        return "Perch \(formatter.string(from: Date())).\(format.fileExtension)"
    }

    /// 保存时按需缩到屏幕 point 尺寸；不传目标尺寸则保留原始 Retina 像素。
    static func downscaled(_ image: CGImage, toPointSize target: CGSize) -> CGImage? {
        let width = max(1, Int(target.width.rounded()))
        let height = max(1, Int(target.height.rounded()))
        guard width < image.width || height < image.height else { return image }
        guard let ctx = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        ctx.interpolationQuality = .high
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        return ctx.makeImage()
    }

    static func save(
        _ image: CGImage,
        to url: URL,
        format: SaveFormat = Prefs.saveFormat,
        targetPointSize: CGSize? = nil
    ) throws {
        let output: CGImage
        if let targetPointSize, let scaled = downscaled(image, toPointSize: targetPointSize) {
            output = scaled
        } else {
            output = image
        }

        guard let destination = CGImageDestinationCreateWithURL(
            url as CFURL,
            format.contentType.identifier as CFString,
            1,
            nil
        ) else {
            throw NSError(
                domain: "com.perch.app",
                code: 1,
                userInfo: [NSLocalizedDescriptionKey: "\(format.title) 编码失败"]
            )
        }
        let properties: CFDictionary? = format == .jpeg
            ? [kCGImageDestinationLossyCompressionQuality: 0.9] as CFDictionary
            : nil
        CGImageDestinationAddImage(destination, output, properties)
        guard CGImageDestinationFinalize(destination) else {
            throw NSError(
                domain: "com.perch.app",
                code: 1,
                userInfo: [NSLocalizedDescriptionKey: "\(format.title) 写入失败"]
            )
        }
    }

    static func savePNG(_ image: CGImage, to url: URL) throws {
        try save(image, to: url, format: .png)
    }
}
