import AppKit

extension Product {
    // 原始品牌图自带透明边距，22pt 画布上的鸟形约高 16pt。
    @MainActor static let statusIcon: NSImage = {
        guard let url = Bundle.perchResources.url(forResource: "StatusBar-Icon", withExtension: "png"),
              let image = NSImage(contentsOf: url) else {
            preconditionFailure("Missing StatusBar-Icon.png")
        }
        image.size = NSSize(width: 22, height: 22)
        image.isTemplate = true
        return image
    }()
}
