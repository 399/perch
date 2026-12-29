// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "Perch",
    defaultLocalization: "en",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "Perch", targets: ["Perch"])
    ],
    targets: [
        .executableTarget(
            name: "Perch",
            path: "SnapKit",
            // 旧独立窗口编辑器仅保留源码；实际编辑入口为 InlineEditorController。
            exclude: [
                "Editor/EditorWindow.swift",
                "Editor/EditorWindowController.swift",
                "Editor/AnnotationCanvasView.swift"
            ],
            resources: [.process("Resources")],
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
