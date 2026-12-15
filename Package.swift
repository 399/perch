// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "SnapKit",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "SnapKit", targets: ["SnapKit"])
    ],
    targets: [
        .executableTarget(
            name: "SnapKit",
            path: "SnapKit",
            // 旧独立窗口编辑器仅保留源码；实际编辑入口为 InlineEditorController。
            exclude: [
                "Editor/EditorWindow.swift",
                "Editor/EditorWindowController.swift",
                "Editor/AnnotationCanvasView.swift"
            ],
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("ScreenCaptureKit"),
                .linkedFramework("Carbon"),
                .linkedFramework("CoreGraphics"),
                .linkedFramework("CoreText"),
                .linkedFramework("UniformTypeIdentifiers")
            ]
        )
    ]
)
