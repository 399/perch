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

    @discardableResult
    static func copyToPasteboard(_ image: CGImage, pointSize: CGSize? = nil) -> Bool {
        let pasteboard = NSPasteboard.general

        // 无边框截图通常很大；只编码 PNG，避免再生成一份未压缩 TIFF
        // 让剪贴板内存翻倍。PNG 已是 macOS 应用通用的图片粘贴格式。
        if let png = pngData(image, pointSize: pointSize) {
            pasteboard.clearContents()
            return pasteboard.setData(png, forType: .png)
        } else if let tiff = NSBitmapImageRep(cgImage: image).tiffRepresentation {
            // 只在 PNG 编码失败时兜底，正常路径不会走这里。
            pasteboard.clearContents()
            return pasteboard.setData(tiff, forType: .tiff)
        }
        return false
    }

    /// 在展示保存面板前就确定实际格式，扩展名、UTType、文件编码始终对应。
    struct Output {
        let image: CGImage
        let contentType: UTType

        init(_ source: CGImage, format: SaveFormat = Prefs.saveFormat, targetPointSize: CGSize? = nil) {
            image = targetPointSize.flatMap { downscaled(source, toPointSize: $0) } ?? source
            switch format {
            case .automatic: contentType = preferredType(for: image)
            case .png: contentType = .png
            case .jpeg: contentType = .jpeg
            }
        }

        var fileExtension: String { contentType == .jpeg ? "jpg" : "png" }

        var defaultFileName: String {
            let formatter = DateFormatter()
            formatter.dateFormat = "yyyy-MM-dd 'at' HH.mm.ss"
            return "Perch \(formatter.string(from: Date())).\(fileExtension)"
        }

        func save(to url: URL) throws {
            let title = contentType == .jpeg ? "JPEG" : "PNG"
            guard let destination = CGImageDestinationCreateWithURL(
                url as CFURL, contentType.identifier as CFString, 1, nil
            ) else {
                throw NSError(domain: "com.perch.app", code: 1,
                              userInfo: [NSLocalizedDescriptionKey: L("export.encode", title)])
            }
            let properties: CFDictionary? = contentType == .jpeg
                ? [kCGImageDestinationLossyCompressionQuality: 0.80] as CFDictionary : nil
            CGImageDestinationAddImage(destination, image, properties)
            guard CGImageDestinationFinalize(destination) else {
                throw NSError(domain: "com.perch.app", code: 1,
                              userInfo: [NSLocalizedDescriptionKey: L("export.write", title)])
            }
        }
    }

    /// 在小尺寸上比较相邻像素，不对整张 Retina 位图做第二次编码。
    private static func preferredType(for image: CGImage) -> UTType {
        let width = min(image.width, 256)
        let height = min(image.height, 256)
        guard let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
                                      bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
              let data = context.data else { return .png }
        context.interpolationQuality = .none
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        let pixels = data.assumingMemoryBound(to: UInt8.self)
        var varied = 0
        var sharp = 0
        var colors = Set<UInt32>()
        for y in 0..<height {
            for x in 0..<width {
                let i = (y * width + x) * 4
                if pixels[i + 3] != 255 { return .png }
                if colors.count < 32 {
                    let rgb = UInt32(pixels[i]) << 16 | UInt32(pixels[i + 1]) << 8 | UInt32(pixels[i + 2])
                    colors.insert(rgb)
                }
                let left = x > 0 ? i - 4 : i
                let above = y > 0 ? i - width * 4 : i
                var delta = 0
                for c in 0..<3 {
                    let value = Int(pixels[i + c])
                    delta = max(delta, abs(value - Int(pixels[left + c])), abs(value - Int(pixels[above + c])))
                }
                if delta > 0 { varied += 1 }
                if delta >= 48 { sharp += 1 }
            }
        }
        // 少色、大片纯色或以锐利边缘为主的界面优先无损。其余连续色调、照片和噪点用 JPEG。
        let count = width * height
        if colors.count < 32 || varied * 5 < count || (varied * 2 < count && sharp * 3 > varied) {
            return .png
        }
        return .jpeg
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

    static func savePNG(_ image: CGImage, to url: URL) throws {
        try Output(image, format: .png).save(to: url)
    }
}
