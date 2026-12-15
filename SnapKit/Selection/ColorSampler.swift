import CoreGraphics

struct SampledColor {
    let r: UInt8
    let g: UInt8
    let b: UInt8
    let px: Int
    let py: Int

    var hex: String {
        String(format: "#%02X%02X%02X", r, g, b)
    }

    var rgb: String {
        "rgb(\(r), \(g), \(b))"
    }
}

final class ColorSampler {
    // 每个选区独享一个像素缓冲区，不持有整屏像素副本。
    private let context: CGContext? = {
        guard let space = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
        let ctx = CGContext(data: nil, width: 1, height: 1, bitsPerComponent: 8,
                            bytesPerRow: 4, space: space,
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        ctx?.interpolationQuality = .none
        ctx?.setBlendMode(.copy)
        return ctx
    }()

    /// 从图像像素坐标取色，统一转换到 sRGB，避免不同显示器色彩空间导致 Hex 不一致。
    func sample(_ image: CGImage, px: Int, py: Int) -> SampledColor? {
        guard px >= 0, py >= 0, px < image.width, py < image.height else { return nil }
        guard let pixel = image.cropping(to: CGRect(x: px, y: py, width: 1, height: 1)) else { return nil }

        guard let context, let data = context.data else { return nil }
        context.draw(pixel, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        let bytes = data.assumingMemoryBound(to: UInt8.self)
        return SampledColor(r: bytes[0], g: bytes[1], b: bytes[2], px: px, py: py)
    }
}
