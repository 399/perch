import AppKit

func drawIcon(size s: CGFloat) {
    guard let source = NSImage(contentsOfFile: "Resources/AppIcon-1024.png") else {
        fputs("missing Resources/AppIcon-1024.png\\n", stderr)
        return
    }
    source.draw(in: NSRect(x: 0, y: 0, width: s, height: s),
                from: .zero,
                operation: .sourceOver,
                fraction: 1)
}

func makeRep(pixels: Int) -> NSBitmapImageRep? {
    guard let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: pixels,
        pixelsHigh: pixels,
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
    ) else { return nil }

    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    drawIcon(size: CGFloat(pixels))
    NSGraphicsContext.restoreGraphicsState()
    return rep
}

let outDir = URL(fileURLWithPath: "/tmp/Perch.iconset")
try? FileManager.default.removeItem(at: outDir)
try FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true)

func save(_ pixels: Int, _ name: String) {
    guard let rep = makeRep(pixels: pixels),
          let data = rep.representation(using: .png, properties: [:]) else { return }
    try? data.write(to: outDir.appendingPathComponent(name))
}

save(16, "icon_16x16.png")
save(32, "icon_16x16@2x.png")
save(32, "icon_32x32.png")
save(64, "icon_32x32@2x.png")
save(128, "icon_128x128.png")
save(256, "icon_128x128@2x.png")
save(256, "icon_256x256.png")
save(512, "icon_256x256@2x.png")
save(512, "icon_512x512.png")
save(1024, "icon_512x512@2x.png")

if let rep = makeRep(pixels: 1024),
   let data = rep.representation(using: .png, properties: [:]) {
    try? data.write(to: URL(fileURLWithPath: "Resources/AppIcon-1024.png"))
}

print("iconset ready")
