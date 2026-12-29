# 2026-12-29 · 贴图窗口与编辑状态

- 对照 [Capso main · PinnedScreenshotController.swift](https://github.com/lzhgus/Capso/blob/main/App/Sources/Capture/PinnedScreenshotController.swift) 的内容窗、控制窗分离方案。Perch 保留同一个透明窗口和画布，避免两扇窗口在跨屏及展示桌面时分别定位。
- 依据本机 AppKit SDK 的 `NSWindow.h`：贴图用 `.floating` 置顶，使用 `.managed` 而非 `.stationary` 参与系统窗口管理。截图选区遮罩另保留原行为。阴影只在屏幕画布绘制，不进入导出图。
- 收起工具栏只结束交互手势，保留原图、标注和撤销栈。清空作为一次可撤销操作。复制成功不关闭贴图。图标来自 Tabler outline [check](https://tabler.io/icons/icon/check)、[eraser](https://tabler.io/icons/icon/eraser)。
- `--editor-persistence-test` 检查层级、窗口行为、右键勾选、工具切换、确认保留、清空与历史、跨屏拖动。系统「展示桌面」手势需在 macOS 桌面单独验证。

## 1.0.5 · 贴图选字

采用 macOS SDK 的 [VisionKit ImageAnalysisOverlayView](https://developer.apple.com/documentation/visionkit/imageanalysisoverlayview)，仅开启 textSelection。按 [hasText(at:)](https://developer.apple.com/documentation/visionkit/imageanalysisoverlayview/hastext(at:)) 在视图坐标中判断起点，容器跟随画布 imageRect，缩放和跨屏移动不重新识别。不用整行 OCR 框估算字符位置。标注变化先清除旧分析，再从合成图识别；工具栏 OCR 也使用合成图。保留独立的 Vision 整图及快速 OCR。
