# Perch 技术参考规范

本文件是项目的“能力 → 参考实现”索引。后续每加一个功能，先在 §2 找到对应行，
再去表里给出的具体文件看实现，最后把取舍写进 `docs/DECISIONS.md`。

> 原则：**只读参考，不复制 GPL 代码。** 本项目为 MIT。参考 MIT/BSD 项目时也建议
> 重写而不是整段搬运，保证风格统一、责任边界清楚。

待办优先级、新增来源和采用范围见 [TODO](TODO.md)。

## 1. 许可矩阵（2026-12-01 核对）

| 项目 | 许可 | 能否复用代码 | 说明 |
|---|---|---|---|
| [capcap](https://github.com/realskyrin/capcap) | MIT | ✅ | 首选参考；SwiftPM + AppKit，macOS 14+ |
| [Capso](https://github.com/lzhgus/Capso) | MIT | ✅ | 模块划分最清晰；Swift 6 + SwiftUI，macOS 15+ |
| [Snapzy](https://github.com/duongductrong/Snapzy) | BSD-3-Clause | ✅（保留版权声明） | 功能最全的 SwiftUI 实现；Xcode 工程 |
| [ScrollSnap](https://github.com/Brkgng/ScrollSnap) | MIT | ✅ | 滚动截图拼接算法 |
| [macshot](https://github.com/sw33tLie/macshot) | GPL-3.0 | ❌ 仅看思路 | 功能最全，但 GPL 会传染 |
| [snow-shot](https://github.com/mg-chao/snow-shot) | GPL-3.0 | ❌ 仅看思路 | C++/Qt，Windows 为主 |
| [flameshot](https://github.com/flameshot-org/flameshot) | GPL-3.0 | ❌ 仅看思路 | Qt，macOS 体验差 |
| Apple 文档 / Sample Code | Apple 许可 | ✅ | API 用法以官方为准 |

## 2. 能力索引

| 能力 | 本项目位置 | 参考实现（仓库:路径） | 关键点 |
|---|---|---|---|
| 显示器采集 | `SnapKit/Capture/ScreenCapturer.swift` | capcap `capcap/Capture/ScreenCapturer.swift`；Capso `Packages/CaptureKit/Sources/CaptureKit/`；Snapzy `Snapzy/Services/Capture/` | `SCScreenshotManager.captureImage` + `SCContentFilter(display:excludingWindows:)`；宽高取 `CGDisplayPixelsWide/High`，不要用 point 尺寸 |
| Retina 裁剪与坐标 | `ScreenCapturer.crop` | capcap `Tests/capcapTests/ScreenCapturerDimensionTests.swift` | 用 `image.width / screen.frame.width` 反推缩放，避免硬编码 2x；y 轴要翻转 |
| 区域选区遮罩 | `SnapKit/Selection/SelectionView.swift`、`SelectionSession.activate` | capcap `capcap/Capture/SelectionView.swift`、`OverlayWindowController.swift`；Capso `App/Sources/Capture/CaptureOverlayView.swift`；macshot `macshot/UI/Overlay/SelectionBorderOverlay.swift` | 每个 `NSScreen` 一个 borderless 窗口，层级 `.screenSaver`；even-odd 路径挖洞；Esc 取消；选区显示像素尺寸；只有指针所在屏是 active 并显示提示/HUD；非 key 窗口 `acceptsFirstMouse` 返回 true，首次点击直接落入选区 |
| 遮罩冻结首帧 | `CaptureCoordinator` + `SelectionSession.begin(images:)` | macshot `macshot/UI/Overlay/OverlayView+WindowSnapping.swift` 的冻结截图思路 | 先截所有屏，再把图交给遮罩；取色、裁剪都用同一张冻结图，避免遮罩被截进去 |
| 取色 HUD | `SnapKit/Selection/ColorSampler.swift`、`SelectionView.drawColorHUD` | Snapzy 取色交互；Apple `CGImage` 像素读取 | 从冻结 `CGImage` 按视图/图像比例取像素；默认 HEX，按一下 Shift 切换 RGB/HEX 并保持，按 `C` 写 `NSPasteboard` 并直接取消选区；HUD 贴边时翻转/夹取 |
| 区域模式窗口吸附 | `SelectionView.updatePointer` + `WindowHitTester` | macshot `macshot/UI/Overlay/OverlayView+WindowSnapping.swift`；capcap `WindowDetector.swift` | 鼠标未按下时只更新 hover 高亮；单击且未拖拽就截窗口，拖拽超过 3pt 切自由选区 |
| 窗口命中 | `SnapKit/Capture/WindowHitTester.swift` | capcap `capcap/Capture/WindowDetector.swift`；macshot `macshot/UI/Overlay/OverlayView+WindowSnapping.swift` | `CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements])`；只要 `layer == 0`；CG 全局坐标原点在主屏左上，需 `y = H - cgY - h` 转 AppKit |
| 窗口采集 | `ScreenCapturer.captureWindow` | capcap `capcap/Capture/WindowCaptureSource.swift`、`WindowCapturePreparation.swift`；Capso `CaptureCoordinator.swift` | `SCContentFilter(desktopIndependentWindow:)`；宽高 = 窗口 point 尺寸 × 所在屏 scale |
| 全屏采集 | `CaptureCoordinator.captureFullScreen` | Capso `App/Sources/Capture/CaptureCoordinator.swift` | 取鼠标所在屏；`showsCursor = false` |
| 截图完成之后 | `CaptureCoordinator.deliverCapture`、`Prefs.showAfterCapture` / `copyAfterCapture` / `saveAfterCapture` | 自有实现 | 设置里多选显示/复制/保存；显示创建 `InlineEditorController` 浮层，复制写剪贴板，保存按格式与 Retina 选项导出；菜单「快速截图」等价于关闭显示 |
| 全局快捷键 | `SnapKit/Support/HotKeyCenter.swift` | capcap `capcap/Trigger/HotkeyManager.swift`；macshot `macshot/Services/HotkeyManager.swift` | Carbon `RegisterEventHotKey`：**不需要辅助功能权限**；不要用 `CGEventTap`（要权限） |
| 快捷键键帽/录制态 | `SnapKit/Settings/HotKeyRecorderView.swift` | CleanShot X 设置参考图（用户提供）；macOS 系统设置键帽样式 | 徽标按修饰键/主键拆分；录制态绿色边框 + 透明度 `CABasicAnimation` 呼吸；状态圆点绿/红 |
| 快捷键录制 | `SnapKit/Settings/HotKeyRecorderView.swift` | Capso `App/Sources/Preferences/Tabs/ShortcutSettingsView.swift`；capcap `capcap/Trigger/KeyMonitor.swift` | `NSEvent.keyCode` 与 Carbon 修饰键一一对应；不强制含 ⌘/⌥/⌃，支持单键与任意修饰键组合；冲突时 `RegisterEventHotKey` 返回非 0 |
| 快捷键冲突检测 | `Support/InputPermission.swift`、`Support/HotKeyConflictMonitor.swift` | capcap `capcap/Trigger/KeyMonitor.swift`；Apple `CGPreflightListenEventAccess` | 先用 `CGPreflightListenEventAccess` 检查输入监控；全局 `NSEvent.addGlobalMonitorForEvents(matching: .keyDown)` 只观察不拦截；按下后 0.45s 内 Carbon 没触发就标记“按下无响应” |
| 原位标注浮层 | `SnapKit/Editor/InlineCanvasView.swift`、`InlineEditorController.swift` | macshot `macshot/UI/Overlay/` 系列；Capso `App/Sources/AnnotationEditor/` | 无标题栏窗口铺满截图所在屏；截图按截取时的全局 rect 绘制；不压暗屏幕，截图边缘用 CGContext 阴影；默认“鼠标”工具可拖动截图，未选中标注时滚轮围绕指针缩放；选中标注时滚轮调线宽；缩放百分比锚定截图左上角并随截图移动；保存/复制只合成原图+标注 |
| 底部浮动工具条 | `InlineEditorController.buildToolbar` | macshot `EditorTopBarView.swift`；Snapzy 工具栏 | 工具按钮 + OCR + 颜色 + 粗细 + 撤销/重做 + 保存/复制/取消；工具条优先放截图下方，空间不足翻到上方，再不足放进截图内部；默认隐藏，鼠标进入截图或工具条区域才显示；`InlineCanvasView.scrollWheel` 普通滚动缩放截图并在左上角显示比例，缩放时跳过阴影/降低采样，⌥+滚动调粗细并同步滑杆 |
| 标注二次编辑 | `SnapKit/Editor/InlineCanvasView.swift`、`InlineEditorController.swift` | capcap `capcap/Editor/Annotations.swift`；Capso `Packages/AnnotationKit/Sources/AnnotationKit/AnnotationObject.swift` | 绘制提交后自动选中；当前工具类型命中已有形状即选中；矩形/椭圆/铅笔/马克笔/马赛克显示 8 个控制点，文字显示 4 角 + 上方旋转圆点，线条/箭头只显示两端点；`Del` 删除、`⌃⇧C`/`⌃⇧V` 内部复制/粘贴、按住 `⌃` 拖拽克隆；颜色/线宽应用到选中形状；`Tab` 切换线/箭头 |
| 标注数据模型 | `SnapKit/Editor/Annotation.swift` | capcap `capcap/Editor/Annotations.swift`；Capso `Packages/AnnotationKit/Sources/AnnotationKit/AnnotationObject.swift`；macshot `macshot/Model/Annotation.swift` | 坐标存**图像像素坐标、原点左下**，与视图尺寸解耦；渲染/导出共用同一套坐标 |
| 标注渲染 | `SnapKit/Editor/AnnotationRenderer.swift` | capcap `capcap/Editor/EditCanvasView.swift`；Capso `Packages/AnnotationKit/Sources/AnnotationKit/AnnotationRenderer.swift` | 直接 `CGContext` 画；文字用 `CTLineDraw`；线宽按导出倍率缩放 |
| 马赛克 | `AnnotationRenderer.drawMosaic` | capcap `capcap/Editor/MosaicTool.swift` | 局部降采样再放大，`interpolationQuality = .none`；`CGImage.cropping` 是左上原点，注意翻转 |
| 文字标注 | `InlineEditorController.commitText`、`AnnotationRenderer.drawText` | capcap `Tests/capcapTests/TextAnnotationCalloutLeaderTests.swift`；Capso `App/Sources/AnnotationEditor/AnnotationTextEditor.swift` | `NSTextField` 覆盖在画布上，回车提交；字号随图像高度取比例；文字支持 `rotation`、四角缩放字号、上方圆点旋转；Shift + 四角恢复水平并保持字号 |
| 撤销 / 重做 | `EditorWindowController` | capcap `capcap/Editor/EditorShortcutRegistry.swift` | 快照数组最省事；提交前 push，重做栈在新增时清空 |
| 编辑器窗口 / 工具栏 | `EditorWindowController`、`EditorToolbarView` | macshot `macshot/UI/Editor/EditorView.swift`、`EditorTopBarView.swift`；Capso `App/Sources/AnnotationEditor/AnnotationToolbar.swift` | 顶部工具栏 + 自适应画布；窗口尺寸按图片比例算，别超过屏幕 |
| 复制 / 保存 | `SnapKit/Editor/ImageExporter.swift` | Capso `App/Sources/Editor/EditorOutputFormat.swift`；capcap `capcap/Capture/ClipboardManager.swift` | 粘贴板同时写 PNG 和 TIFF；保存用 `NSSavePanel` |
| 菜单栏 | `SnapKit/App/AppDelegate.swift` | capcap `capcap/UI/StatusBarController.swift`；Snapzy `Snapzy/App/AppStatusBarController.swift` | `NSStatusItem` + `LSUIElement = true`；仅打开设置时显示 Dock 图标 |
| 权限引导 | `SnapKit/Support/Permissions.swift`、`InputPermission.swift` | capcap `ThirdParty/PermissionFlow/`；Capso `Packages/SharedKit/Sources/SharedKit/Permissions/PermissionManager.swift` | 屏幕录制用 `CGPreflightScreenCaptureAccess` / `CGRequestScreenCaptureAccess`；输入监控用 `CGPreflightListenEventAccess` / `CGRequestListenEventAccess`；授权后通常要重启应用 |
| 设置窗口 | `Settings/SettingsWindowController.swift` | capcap `capcap/Settings/`；Capso `App/Sources/Preferences/` | 快捷键行 + 选项行 + 权限状态 |
| 长截图（后续） | 未实现 | ScrollSnap 全仓库；capcap `capcap/Capture/ScrollCapturer.swift`、`ScrollFrameMatcher.swift`；macshot `macshot/Capture/ScrollStitcher.swift` | 固定列/行做重叠匹配；滚动时保留上一帧，匹配失败要能回退 |
| 取消与自动收起 | `SelectionView`、`SelectionSession`、`InlineEditorController` | `Prefs.cancelOnAppSwitch` + `NSWorkspace.didActivateApplicationNotification`；`rightMouseDown`；本地 key monitor | 贴图编辑时 Esc 或 ✓ 收起工具栏并保留标注，查看时 Esc 关闭贴图；应用激活自动取消可在设置「通用 → 其他」关闭 |
| 剪贴板钉图 | `SnapKit/Capture/ClipboardPin.swift`、`CaptureCoordinator.pinClipboard` | Capso `App/Sources/AnnotationEditor/`；macshot `macshot/UI/Overlay/` | `NSPasteboard.general` 读 PNG/TIFF/NSImage；纯文本用 `NSGraphicsContext` 白底 2x 渲染成图片；复用原位编辑浮层，钉在指针附近；不需要屏幕录制权限 |
| OCR | `SnapKit/Editor/TextRecognizer.swift`、`InlineEditorController.recognizeText`、`CaptureCoordinator.presentOCR` | Capso `Packages/OCRKit/`；macshot `macshot/Services/VisionOCR.swift`；Snapzy `Snapzy/Services/Media/OCR/` | 本机 Vision：`VNRecognizeTextRequest`，`recognitionLevel = .accurate`，语言 `zh-Hans`/`en-US`，`usesLanguageCorrection = true`；完全离线、无第三方依赖；按 boundingBox 聚合成行后复制纯文本，不做选择/二次编辑；`⌃⌥O` 快速 OCR 选区不压暗、窗口/选区浅灰，单击窗口/回车或拖拽选区后由 `OCRResultHUD` 浮窗提示并复制 |
| 钉图 | `InlineEditorController` / `InlineCanvasView`、`CaptureCoordinator.pinClipboard` | Capso `App/Sources/Capture/PinnedScreenshotController.swift`；capcap `capcap/Capture/PinLauncher.swift` | 原位编辑器已支持置顶、拖动和滚轮缩放；剪贴板图片/文字入口 `⌃⌥P` 已接入，复用同一浮层 |
| 美化（后续） | 未实现 | capcap `capcap/Editor/BeautifyRenderer.swift`；Capso `BeautifyRenderer.swift` | 背景渐变/壁纸 + 圆角 + 阴影 + 内边距 |
| 录屏（后续） | 未实现 | Capso `Packages/RecordingKit/`；Snapzy `Snapzy/Services/Recording/`；macshot `macshot/Capture/RecordingEngine` 相关 | `SCStream` + `AVAssetWriter`；音视频分轨再合并 |
| 历史记录（后续） | 未实现 | capcap `capcap/Capture/HistoryManager.swift`；Capso `App/Sources/History/` | 本地目录 + 索引，别把图塞 UserDefaults |

## 2.1 长截图方案调研记录（2026-12-18）

### 结论

Perch 后续长截图优先采用：

> **ScreenCaptureKit 连续采集 + 手动滚动为主 + 局部像素匹配拼接 + 固定头尾检测 + 可恢复失败状态**

第一版不默认做自动滚动。原因：不需要一开始申请辅助功能权限，不抢用户当前应用焦点，适配网页/聊天/文档/代码窗口，且与 Perch 原生、轻量、少打扰的定位一致。

### 技术路线

| 路线 | 采集与滚动 | 拼接方式 | 权限 | 取舍 |
|---|---|---|---|---|
| A. 手动滚动拼接（推荐 MVP） | ScreenCaptureKit；用户自行滚轮/触控板 | 相邻帧重叠匹配，只追加新增区域 | 屏幕录制 | 通用、少权限、失败可让用户回滚 |
| B. 自动滚动拼接（后续） | ScreenCaptureKit；CoreGraphics/辅助功能投递滚轮 | 与 A 相同，增加到底检测 | 屏幕录制 + 辅助功能 | 操作省事，但权限和焦点风险更高 |
| C. 浏览器 DOM 长截图 | 页面 DOM/浏览器渲染接口 | 直接获取完整页面 | 取决于浏览器 | 网页效果好，但不适用于普通 App |
| D. 单次超大区域截图 | 一次性扩大捕获区域 | 不拼接 | 屏幕录制 | 受窗口、系统和内存限制，不作为主路线 |

### 已查阅的开源参考

- [iScreenshot / SnapScreen](https://github.com/cduyzh/SnapScreen/)：Swift + AppKit/SwiftUI + ScreenCaptureKit；支持手动和辅助功能自动滚动、异步采集、失败后重新对齐、固定头尾去重、约 40 MP 安全上限，最后一次性合成并复制/保存。
- [Screen Capture macOS](https://github.com/nasadunadu/screen-capture-macos)：灰度特征粗匹配 + 原生像素精修；处理吸顶栏、底部悬浮栏、慢速/快速滚动、桥接帧和两步前瞻。重点参考 `trimOutputTail`、固定栏解耦和 1:1 接缝精修。
- [EditHere 长截图参考](https://github.com/dljzc/EditHere/blob/refs/heads/codex/native/docs/LONG-CAPTURE.md)：手动滚动优先；没有可信重叠时不猜位移，而是提示回滚；支持向上/向下扩展、回访去重、固定尺寸实时预览和临时切片储存。
- [ScrollSnap](https://github.com/Brkgng/ScrollSnap)：Swift + AppKit + ScreenCaptureKit 的轻量 macOS 滚动截图产品参考，包含选区、滚动拼接、保存/剪贴板和多语言设置的完整用户流程。
- [ShareX ScrollingCaptureManager](https://github.com/ShareX/ShareX/blob/73967140f4fd64ca4b93203ae8ad5ac05ade9aaf/ShareX.ScreenCaptureLib/ScrollingCaptureManager.cs)：逐轮采集、等待滚动、检测重叠和到底；可参考流程，不采用其依赖历史位移猜测的回退。
- [deepin-screen-recorder pixmergethread](https://github.com/linuxdeepin/deepin-screen-recorder/blob/88d7a015ea4c043389fe5c7658779ca5aebf7974/src/utils/pixmergethread.cpp)：固定头尾检测 + 模板匹配；匹配不可信时明确失败。
- [wayscrollshot template_match](https://github.com/jswysnemc/wayscrollshot/blob/master/src/stitch/template_match.rs)：模板先产生位移候选，再用重叠区域像素误差复核，并比较最佳/次佳候选，拒绝歧义。

以上项目仅用于路线、算法和交互参考；不复制 GPL 代码，不新增 OpenCV 运行时依赖。

### Perch 推荐的 MVP

1. 框选区域后进入「长截图」模式，冻结选区和采集范围。
2. ScreenCaptureKit 约每 50–80ms 异步采样；排除 Perch 自身的工具条、边框和预览。
3. 先用缩小灰度、多行多列特征做粗匹配，再用原始 RGB 像素对候选位置做精匹配。
4. 记录 `bestScore`、`secondBestScore`、`overlapHeight`、`deltaY`、`stableFrameCount`；最佳与次佳差距不足时拒绝拼接。
5. 默认支持向下手动滚动；后续扩展向上追加、回滚去重和横向模式。
6. 检测吸顶导航、底部悬浮栏和滚动条区域，固定内容只保留一次。
7. 右侧使用固定尺寸实时预览，显示累计高度、当前视口和对齐状态；预览不随长图增长而无限缩小。
8. 匹配失败不结束、不猜位移，提示「请向上回滚一点」；恢复可信重叠后继续。
9. 用户点击完成后一次性生成完整图片，复用现有复制、保存、编辑和贴图链路。
10. 设置安全上限：普通模式限制帧数/像素数；超长模式后续再用临时磁盘切片和分块导出。

### 后续阶段

- **MVP-1**：手动滚动、向下拼接、可靠重叠检测、实时预览、复制/保存/编辑。
- **MVP-2**：向上拼接、回滚去重、固定头尾识别、匹配失败恢复。
- **MVP-3**：可选自动向下滚动、辅助功能权限、到底检测、自动停止。

## 2.2 自动文字马赛克方案调研记录（2026-12-18）

### 结论

Perch 可以做“自动扩展文字马赛克”，但不应把它设计成对任意画面都自动识别。推荐将它定义为：

> **用户点击或框选少量文字 → 本地 OCR 找到对应文字行/段 → 预览扩展后的遮罩区域 → 用户确认后生成可继续编辑的马赛克标注。**

照片、插画和纯图形区域默认保持普通马赛克工具，不自动触发文字识别。

### 已查阅的参考

- [macshot](https://github.com/sw33tLie/macshot)：Apple Vision OCR；支持自动识别 PII、文字专用打码模式、脸部/人物检测，以及 Pixelate / Blur / Solid / Erase。页面没有公开其整行扩展算法，因此只参考能力边界和交互，不复制代码；项目为 GPL-3.0。
- [Flashcap](https://www.cyberneura.com/app/flashcap)：macOS 使用 Vision 做本地 OCR；“Redact sensitive text”按包含邮箱、IP、API Key、卡号的文字行放置普通遮罩，漏报和误报都允许用户删除/补充。其默认使用纯色遮挡，因为马赛克和模糊可能被逆向恢复；项目为 MIT。
- [macOCR](https://github.com/ragaeeb/macOCR)：输出带像素坐标和置信度的 OCR 结果，可做行/段落分组；macOS 26+ 支持结构化段落识别。适合参考数据模型，不直接依赖 CLI。
- [Apple Vision 文本识别](https://developer.apple.com/cn/documentation/vision/recognizing-text-in-images)：`VNRecognizeTextRequest` 返回文本观察、置信度和归一化边界框；`VNRecognizedText` 可按字符串范围取得边界框。Apple 明确提醒字符边界框适合 UI 引导，不应直接作为精确图像处理边界，因此需要外扩和确认预览。

### 推荐的交互逻辑

#### A. 单击文字：自动扩展到整行

1. 用户选中马赛克工具，在截图中的文字上单击。
2. 以点击点周围的小区域运行 Vision OCR，避免每次扫描整张照片。
3. 找到点击点包含的文字观察；如果点击落在字间空白，选择最近且距离足够近的文字观察。
4. 将该观察所在行的相邻文字合并为一个候选行，按 `y` 中心、行高和水平间距判断是否同一行。
5. 生成带左右/上下安全边距的候选矩形，显示半透明预览，不立即提交。
6. 点击确认提交；再次点击候选区域可切换到该行/该段。

#### B. 框选少量文字：扩展到整行或段落

1. 用户只框选几个字，系统只把它当作“定位提示”，不是最终马赛克边界。
2. OCR 结果与框选区域相交的文字观察进入候选集合。
3. 默认扩展到这些观察所在的整行；若框选跨越多行，则扩展到连续文字行组成的段落。
4. 段落扩展只合并垂直间距接近、左边界/文本列一致的相邻行，不跨越明显空行、气泡边界或不同栏。
5. 预览支持拖动边缘微调；确认后保存为普通马赛克标注，继续支持移动、缩放、删除和撤销。

### “是文字还是照片”的判定

自动扩展只在以下条件同时基本满足时触发：

- OCR 找到至少一个候选文字观察。
- 点击/框选与文字观察有足够交集或距离足够近。
- 识别置信度达到阈值；低置信度只给出“尝试识别”提示，不自动提交。
- 候选区域具有文字行特征：多个近似高度的观察、稳定基线、合理水平间距。
- 候选区域不是大面积照片/插画；若 OCR 为空、结果分散或文本框覆盖比例过低，回退为普通自由马赛克。

不要用“画面里能识别出一个字”作为唯一条件。照片上的招牌、书页或纹理可能产生误识别，必须保留预览和撤销。

### 遮罩范围规则

- 默认目标是**文字行**，不是单个字符，也不是整张气泡/卡片。
- 左右外扩建议为 `max(4 px, 0.12 × 行高)`，上下外扩建议为 `max(3 px, 0.18 × 行高)`；最终仍需限制在截图边界内。
- 中文无空格，不能依赖词边界；按文字观察的行几何关系合并。
- 对话框场景可以增加“同一气泡”扩展，但不作为默认自动行为，避免把头像、按钮和背景一起打码。
- 标注存储为普通 `mosaic` annotation，并记录 `source = autoText`、候选 OCR 置信度和扩展模式，便于后续重新编辑；导出时不依赖 OCR 结果重算。

### 马赛克形式建议

- 用户明确选择“马赛克”时使用现有局部降采样放大实现。
- 自动文字马赛克默认使用与普通马赛克相同的参数，避免出现两套视觉规则。
- 对邮箱、电话、卡号、Token 等高敏感信息，产品上应另提供“纯色遮挡/安全打码”，不要把马赛克当成不可恢复的安全措施；Flashcap 的做法值得参考。
- 识别、候选框和预览全部本地完成，沿用 Perch 当前 Vision 离线 OCR 方案，不需要云端模型。

### 推荐 MVP

1. 先只做单击文字 → 整行扩展，不做自动识别照片、脸和任意物体。
2. 增加框选少量文字 → 同行扩展；跨行时支持连续段落扩展。
3. 候选框半透明预览，确认后才生成普通马赛克标注。
4. 识别失败、置信度不足或场景疑似照片时，静默回退普通马赛克，不阻塞用户。
5. 后续再考虑“同一对话气泡”和敏感信息规则识别，不与首版文字行扩展混在一起。

### 不建议的做法

- 不要点击后直接把整个文本框、聊天卡片或窗口打码。
- 不要仅凭单个 OCR 字符就自动提交结果。
- 不要把 Vision 的字符边界框未经外扩直接当作像素处理区域。
- 不要为了识别照片引入通用视觉模型；本需求的价值是文字行扩展。
- 不要用不可解释的“AI 猜区域”替代可预览、可撤销的普通标注。

## 3. 四个主力参考项目速览

### capcap（MIT，首选）
- 结构：`capcap/Capture`（采集、遮罩、长截图）、`capcap/Editor`（标注、美化、马赛克）、
  `capcap/Trigger`（Carbon 热键）、`capcap/UI`（状态栏）。
- 强项：对象化标注（画完还能改）、双击 ⌘ 触发、窗口贴边、SwiftPM 打包 `.app`。
- 注意：代码量约 3.3 MB / 210 个 Swift 文件，直接 fork 会背上它的历史包袱。

### Capso（MIT，工程分层最好）
- 结构：`App/Sources/Capture|AnnotationEditor|Preferences`，能力拆到 `Packages/CaptureKit`、
  `AnnotationKit`、`OCRKit`、`RecordingKit`。
- 强项：CleanShot 风格 HUD、选区比例预设、模块边界清楚，适合抄“怎么分层”。
- 注意：Swift 6 + macOS 15+，XcodeGen 工程；本机只有 CLT 时编不了。

### Snapzy（BSD-3，功能最全的 SwiftUI 实现）
- 结构：`Snapzy/Services/Capture`、`Snapzy/Features/Annotate`、`Snapzy/Services/Media`。
- 强项：滚动截图、OCR、标尺、取色、录屏、CLI/Raycast 集成。
- 注意：1200+ Swift 文件、Xcode 工程；适合查“某个边缘情况怎么处理”。

### macshot（GPL-3，只读）
- 强项：19+ 标注工具、滚动拼接、PII 自动打码、录屏编辑器，交互细节最全。
- 注意：**不能复制任何代码**；它的 `ScrollStitcher`、`WindowSnapping` 可以看思路。

## 4. 本项目实现约定

1. **坐标**：`CGImage` 像素为准。标注存图像坐标、原点左下；视图 point 与像素之间一律用
   `image.size / screen.frame.size` 计算，禁止硬编码 `2.0`。
2. **多屏**：每个 `NSScreen` 一个遮罩窗口；CG 全局坐标原点在主屏左上，AppKit 全局原点在
   主屏左下，转换公式 `appKitY = mainScreenHeight - cgY - height`。
3. **截屏时机**：先关闭遮罩，延迟 ~120 ms 再采集，否则会把遮罩截进图里。后续如需更快，
   可在 `SCContentFilter` 里排除本进程窗口。
4. **权限**：TCC 按 bundle id + 签名记录。项目已配置本地自签名证书
   `SnapKit Local Signing`（`scripts/build-app.sh` 自动使用），指定要求是
   `identifier + certificate leaf`，重编译不会掉权限。ad-hoc 签名的要求是 cdhash，
   每次编译都变，只能临时用。换证书/换机器要重新授权；正式分发换 Developer ID 并公证。
5. **线程**：采集是 async，UI 统一 `@MainActor`；Carbon 热键回调已在主线程。
6. **依赖**：不引入第三方库；系统框架够用（AppKit、ScreenCaptureKit、Carbon、CoreText、Vision）。

## 5. 关键 API 速查

- 采集：`SCShareableContent.excludingDesktopWindows(_:onScreenWindowsOnly:)`、
  `SCContentFilter(display:excludingWindows:)`、`SCContentFilter(desktopIndependentWindow:)`、
  `SCStreamConfiguration`、`SCScreenshotManager.captureImage(contentFilter:configuration:)`
- 窗口枚举：`CGWindowListCopyWindowInfo(_:_:)`，字段 `kCGWindowNumber`、`kCGWindowLayer`、
  `kCGWindowBounds`、`kCGWindowOwnerPID`
- 热键：Carbon `RegisterEventHotKey` / `UnregisterEventHotKey` / `InstallEventHandler`
- 权限：`CGPreflightScreenCaptureAccess()`、`CGRequestScreenCaptureAccess()`、
  `CGPreflightListenEventAccess()`、`CGRequestListenEventAccess()`、`AXIsProcessTrusted()`
- 全局按键旁路监听：`NSEvent.addGlobalMonitorForEvents(matching: .keyDown)`（需要输入监控）
- 剪贴板：`NSPasteboard.general.setData(_:forType: .png)`
- 本地 OCR：`VNRecognizeTextRequest` / `VNImageRequestHandler(cgImage:)`（Vision，完全离线）

## 6. 更新规则

- 新增能力：先在 §2 加一行（本项目位置 + 参考路径 + 关键点），再写代码。
- 参考 GPL 项目：只记录“思路/交互”，不贴代码片段。
- 参考 MIT/BSD 项目：若确实搬了函数，在文件头注明来源与许可。
