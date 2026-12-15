# SnapKit

原生 macOS 截图与标注工具。Swift + AppKit + ScreenCaptureKit，无第三方依赖、无 Electron、无遥测。

当前版本 **0.2.0**，目标是把「截图 → 标注 → 复制/保存」这条最小闭环做扎实。更新记录见 [CHANGELOG.md](CHANGELOG.md)，开发进度和当前验证状态见 [PROGRESS.md](PROGRESS.md)。

## 轻量化

- Release 安装包约 **1 MB**（本机 `1.0 MB`），可执行文件约 `770 KB`；没有第三方库、没有内嵌运行时、没有 Electron/WebView。
- 空闲 physical footprint 约 **21–22 MB**（Activity Monitor 的“内存”口径）；RSS 里的共享系统框架页不算应用私有内存。
- 截图、标注、复制/保存的峰值由截图像素数决定，通常每份全尺寸位图约 `4 bytes/px`；多屏选区会同时冻结各屏，峰值是各屏之和。没有标注时复制/保存直接复用原图，避免再复制一份。
- 剪贴板只编码 PNG；保存用 ImageIO 直接写文件，避免先构造整张 PNG `Data`。
- 不做截图历史、缩略图缓存或后台索引；只有用户明确保存的文件会落盘。
- `.build/` 是开发缓存（本机约 `500 MB`），不属于安装包；需要释放时执行 `swift package clean`，不影响 `/Applications/SnapKit.app`。

## 技术框架

- **语言与运行时**：Swift 6、macOS 14+，原生 AppKit；没有 SwiftUI、Electron、WebView 或第三方运行时依赖。
- **截图采集**：ScreenCaptureKit + CoreGraphics。区域/窗口/全屏截图，多屏同时冻结首帧，Retina 按原生像素采集；窗口命中由 `WindowHitTester` 完成。
- **界面**：AppKit 自定义控件和 Core Animation layer。设置页、浮动工具条、选区遮罩均为原生视图；`NSStackView` 负责布局，自绘控件负责 demo 对齐的尺寸和状态。
- **标注与导出**：`InlineEditorController` / `InlineCanvasView` 维护标注模型，`AnnotationRenderer` 用 CoreGraphics 合成；ImageIO 写 PNG/JPEG/TIFF，支持 Retina 降采样。
- **文字与 OCR**：`NSTextField` 透明输入框负责文字编辑，Vision `VNRecognizeTextRequest` 负责完全离线的整图/区域 OCR。
- **快捷键**：Carbon `RegisterEventHotKey` 注册全局快捷键；`CopySymbolicHotKeys` 检查 macOS 自带快捷键；`NSEvent` 全局监听用于判断按下后是否真的收到 Carbon 事件。
- **持久化与系统集成**：UserDefaults 保存偏好；`NSOpenPanel` 选目录；`SMAppService` 管理登录启动；自签名证书固定 bundle 身份，避免重编译后 TCC 授权失效。
- **构建**：Swift Package Manager 可执行目标 + `scripts/build-app.sh` 组装 `.app`、复制图标、签名；无 Xcode 工程、无构建步骤依赖。

## 开发思路

1. **先定交互，再做实现**：仓库外的 `snapkit-settings-mock.html` 是设置页视觉基线，App 向 demo 对齐，不反向改 demo。新增设置先确认控件、文案、行高和点击路径，再落到 AppKit。
2. **保持原生和轻量**：只使用系统框架，避免引入编辑器、Web 容器或大型 UI 依赖；截图、标注、OCR、剪贴板都走系统 API，减少启动和内存开销。
3. **原位工作流**：截图后不打开居中编辑器，而是在屏幕原位置冻结图像、浮出工具条；只有截图和工具条区域拦截鼠标，其余区域穿透，尽量不打断用户当前工作。
4. **功能必须有真实落点**：每个设置项都要能写回偏好并影响实际行为；例如保存格式影响 ImageIO 导出，Retina 影响导出尺寸，快捷截图影响 `showAfterCapture`，登录启动直接调用 `SMAppService`，屏幕录制按钮打开系统隐私面板。
5. **诊断驱动迭代**：用 `--snapshot-*` 输出 UI 快照，用 `--settings-test`、`--hotkey-test`、`--fast-capture-test` 等命令行自检验证真实行为；每次 UI 改动同时检查快照和交互链路。
6. **明确能力边界**：OCR、第三方快捷键占用、跨机器签名等受系统 API 限制的地方在 README「已知限制」中写清楚，不把不可检测的能力包装成已实现。

## 已实现

> 完整功能清单在下面；当前版本已完成截图、选区、标注、OCR、贴图、快捷键和设置页，仍在持续打磨交互与稳定性。进度与验证记录见 [PROGRESS.md](PROGRESS.md)。

- 菜单栏常驻；开发期可在设置里打开 Dock 图标（默认开，日常可关）
- 三种截图：区域、窗口、全屏
- 设置页：顶部「通用 / 快捷键 / 关于」三段导航，下方显示对应内容；tab 88×58、图标 24pt + 文字 12pt（间距 4），页面/卡片/行高与 `snapkit-settings-mock.html` 的 Safari 渲染逐项对齐
- 应用设置：Dock 图标、切换应用取消选区使用 42×24 自绘开关；关于页副标题为「极简截图与标注工具」
- 「快捷截图」开关：开启后截图直接复制到剪贴板，不打开编辑浮层；默认关闭
- 保存设置：保存位置、格式（PNG / JPEG / TIFF）、Retina 截屏保存时降为 1 倍分辨率；「登录时自动启动」使用开关
- 快捷截图也能从菜单栏「快速截图（直接复制）」切换，与设置开关同步
- 选区界面：多屏、Retina 原生像素、冻结首帧（取色和裁剪用同一张图）；不压暗全屏，只给窗口/选区加浅灰，蓝色细高对比描边；多屏时只在指针所在屏显示提示，另一块屏不显示“拖拽选择区域”，首次点击也直接落入选区；尺寸提示、Esc 取消
- 取色器：遮罩内实时显示指针坐标与色值；默认 HEX，按一下 Shift 切换 RGB/HEX 并保持；按 `C` 复制当前色值并立即退出截图，不等待区域确认（不再使用 ⌘C）
- 窗口吸附：区域/OCR 模式下鼠标未按下时自动高亮光标下的窗口，单击直接截窗口或识别；按住拖拽仍是自由选区
- 全局快捷键：默认 `⌃⌥A` / `⌃⌥W` / `⌃⌥F` / `⌃⌥O` / `⌃⌥P`，可在设置里录制修改（不限制修饰键，支持单键或任意 ⌘/⌥/⌃/⇧ 组合）；与 macOS 自带快捷键冲突会立即提示，其他应用占用会在按下后标记「按下无响应」
- 设置里显示每个快捷键的状态：已注册 / 系统占用 / 注册失败 / 按下无响应
- 快捷键设置用独立键帽徽标展示每个按键；点键帽框进入录制，框尾 `✕` 清除；录制时状态点呼吸、显示提示条，可随时取消
- 快捷键状态前带圆点：已注册为绿色，系统占用 / 注册失败 / 按下无响应为红色
- 快捷键冲突检测：菜单栏 →「打开输入监控设置」可选授权；按下组合后若本应用没收到，会标记为“按下无响应”
- OCR 选区同样不压暗，只给窗口/选区加浅灰；识别失败不会覆盖剪贴板
- 原位标注：截图保留在屏幕原位置，底部浮出工具条，不再另开居中编辑窗口；不压暗屏幕其他内容，截图边缘带阴影，像 pin 在桌面上；默认工具为“鼠标”，可直接拖动截图；工具栏默认隐藏，鼠标进入截图/工具条才显示
- 工具：矩形、椭圆、线条、箭头、铅笔、马克笔、文字、马赛克；可选颜色与粗细
- 工具条分两行：第一行是工具与撤销/保存/复制/关闭，第二行只显示当前工具或选中标注用得到的参数（粗细、颜色、文字效果/字号、马赛克模式与密度），没有参数时自动收起
- 马赛克支持「马赛克」与「高斯模糊」两种模式，密度滑块控制块大小/模糊强度；选中马赛克后滚轮直接调密度，选中文字后滚轮调字号
- 标注二次编辑：画完立即自动选中刚绘制的图形；鼠标悬停到任一标注上会出现边缘阴影，单击即可进入编辑态并等待拖动/改色（不要求当前工具与标注类型一致）；矩形、椭圆、铅笔、马克笔、马赛克显示 8 个控制点，文字显示 4 个角和上方旋转圆点，线条/箭头只显示 2 个端点；`Del` 删除，`⌃⇧C` / `⌃⇧V` 复制/粘贴，按住 `⌃` 拖拽直接克隆；改颜色/粗细会应用到当前选中形状；文字支持常规阴影、细黑描边和圆角底色三种效果
- 箭头/直线：选中线或箭头后按 `Tab` 在两者之间切换；箭头不再显示矩形包围盒，只保留两个端点
- 文字编辑：工具条新增「字号 px」输入框，可直接输入像素字号，选中文字时显示并修改当前文字；拖动四角会等比缩放字号（只改变字号，不横向/纵向拉伸变形），拖动上方小圆点旋转；双击任意已有文字可回填原内容重新编辑，保留原字号、位置、旋转和描边/底色样式；按住 `Shift` 再拖动四角可把旋转文字恢复水平并保持字号；输入框透明、宽度随文字数量增长，并且编辑时只显示一份文字（原标注与选择框暂时隐藏），输入字号与确认后完全一致
- 鼠标在截图内滚动：未选中标注时按滚轮/触控板缩放整张截图（围绕指针缩放），缩放百分比跟随截图左上角（拖动截图后也跟着移动）；选中标注后滚轮按类型调参数——**文字调字号、马赛克调密度、其他标注调线宽**，都不缩放截图；未选中时 `⌥ + 滚轮` 也可调线宽，粗细滑杆同步变化；缩放时降低阴影/采样开销避免卡顿
- 文字识别：工具条「识别文字」按钮，用本机 Vision 识别整张截图，识别结果直接复制为纯文本；不弹选框、不做二次编辑
- 快速 OCR：`⌃⌥O` 进入不压暗的文字选框，默认高亮鼠标下窗口，单击/回车确认，或拖拽选区；直接识别并复制；成功/失败用轻量浮窗提示，不打开编辑器
- 快捷贴图：`⌃⌥P` 或菜单栏「快捷贴图」，把系统剪贴板内容转成图片并置顶显示；支持剪贴板图像，也支持纯文字（白底、自动换行渲染成图片）；贴出后可继续标注、复制、保存
- 撤销/重做（⌘Z / ⇧⌘Z）
- 复制到剪贴板（回车 / ⌘C）、另存为（⌘S，按设置里的格式与 Retina 选项导出）；工具条右侧也有保存/复制/取消
- 取消截图：Esc、工具条关闭按钮、非编辑状态右键；截图编辑浮层和贴图不会因为失去焦点而销毁，并且只有截图/工具条区域拦截鼠标，其他区域直接穿透，操作其他软件不受影响；指针回到截图即可恢复焦点继续拖拽/编辑
- OCR 完全离线：`VNRecognizeTextRequest`，`.accurate`，`zh-Hans` + `en-US`，不上传图片
- 屏幕录制权限检查与系统设置跳转

## 构建与运行

需要 macOS 14+ 和 Swift 6 工具链（命令行工具即可，不强制完整 Xcode）。

```bash
cd snapkit
./scripts/run.sh          # 编译、签名、安装到 /Applications 并启动
```

`run.sh` 会优先装到 `/Applications/SnapKit.app`（方便从启动台/Dock 启动）；
没有写权限时退回 `~/Applications/SnapKit.app`。只打包不安装：

```bash
./scripts/build-app.sh release
open build/SnapKit.app
```

启动后图标出现在菜单栏（相机取景框）。首次截图需要在
「系统设置 → 隐私与安全性 → 屏幕录制」里勾选 SnapKit，然后重启应用。

想启用快捷键冲突检测：菜单栏 SnapKit 图标 →「打开输入监控设置」，
在「系统设置 → 隐私与安全性 → 输入监控」里勾选 SnapKit，然后重启应用。
这项权限只用于旁路监听按键，判断按下组合后本应用是否真的响应，不拦截按键。

## 固定签名（推荐，避免重编译后重新授权）

ad-hoc 签名的 designated requirement 是 `cdhash`，每次重新编译都会变，
屏幕录制授权随之失效。用固定证书签名后，TCC 记录的是「bundle id + 证书」，
重编译不受影响。

一次性创建本地证书：

1. 打开「钥匙串访问」→ 菜单「钥匙串访问」→「证书助理」→「创建证书…」
2. 名称：`SnapKit Local Signing`；身份类型：**自签名根证书**；证书类型：**代码签名**。
3. 勾选「让我覆盖默认值」，有效期 3650 天，继续到底。
4. 双击生成的证书 →「信任」→ 把「代码签名」设为「始终信任」。

之后 `scripts/build-app.sh` 会自动检测并使用该证书（也可用环境变量
`SNAPKIT_SIGN_IDENTITY` 指定其他名称）。首次换证书后，需要在系统设置里
删除旧的 SnapKit 记录，用 `+` 重新添加 `build/SnapKit.app` 并授权一次；
之后再重编译就不用重复授权。

没有证书时构建脚本会退回 ad-hoc，功能不变，只是每次重编译后要删掉旧记录、
重新添加应用再授权。

## 自检

不依赖屏幕权限的核心链路自检（坐标裁剪 + 标注合成）：

```bash
./.build/debug/SnapKit --selftest
# 输出 /tmp/snapkit-selftest.png
```

以应用 bundle 身份检查权限并真实采集一次：

```bash
open -W build/SnapKit.app --args --doctor
cat /tmp/snapkit-doctor.txt
# 成功时输出 /tmp/snapkit-doctor.png
```

区域 / 窗口 / 快捷键 / 界面自检（会真实截屏，需要已授权）：

```bash
open -W build/SnapKit.app --args --region-test   # 模拟 800×600 选区，输出原位编辑快照
open -W build/SnapKit.app --args --window-test   # 抓一个窗口，输出原位编辑快照
open -W build/SnapKit.app --args --hotkey-test   # 真实注册五个全局热键
./.build/debug/SnapKit --fast-capture-test        # 验证快速截图直接写剪贴板、不创建浮层
./.build/debug/SnapKit --selection-screen-test    # 双屏：2 块遮罩、仅指针屏 active、首次点击可落入选区
./.build/debug/SnapKit --pin-clipboard-test       # 验证剪贴板图像/文字都能转成贴图
./.build/debug/SnapKit --annotation-test          # 文字四角缩放、透明输入框、旋转/Shift 摆正、Tab 切换、参数行显隐、滚轮调字号/密度
./.build/debug/SnapKit --snapshot-mosaic           # 马赛克/高斯模糊四种密度对比图 + 区域边缘数值校验
./.build/debug/SnapKit --snapshot-toolbar          # 鼠标/矩形/文字/马赛克各工具的第二行参数快照
./.build/debug/SnapKit --editor-persistence-test  # 指针移出截图时穿透、移回后可继续操作
./.build/debug/SnapKit --snapshot-text-style      # 常规阴影/细描边/圆角底色快照
./.build/debug/SnapKit --snapshot-text-input      # 透明文字输入框快照
./.build/debug/SnapKit --snapshot-settings        # 设置页三页快照（general/shortcuts/about）
./.build/debug/SnapKit --shortcut-recorder-test   # 键帽拆分、绿色呼吸录制态、取消与真实按键录制
./.build/debug/SnapKit --snapshot-shortcuts-recording  # 快捷键录制态快照
./.build/debug/SnapKit --snapshot-shortcuts-status     # 快捷键绿/红状态圆点快照
./.build/debug/SnapKit --settings-test            # 设置页切页、格式/Retina 落盘、自动保存与偏好恢复
./.build/debug/SnapKit --snapshot-ui             # 原位工具条/设置界面快照
./.build/debug/SnapKit --snapshot-ui --snapshot-inline     # 原位工具条快照
./.build/debug/SnapKit --snapshot-ui --snapshot-selection  # 取色 HUD 快照
./.build/debug/SnapKit --snapshot-ui --snapshot-conflict   # 快捷键冲突状态快照
```

结果分别写到 `/tmp/snapkit-*-test.txt` 和 `/tmp/snapkit-*.png`。

设置里的快捷键状态说明：

- `已注册`：本应用成功拿到这个组合。
- `系统占用` / `注册失败`：与 macOS 自带快捷键相同，或 Carbon 注册失败，需要换一个。
- `按下无响应`：已授权输入监控，旁路监听到组合被按下，但本应用没有收到 Carbon 事件，
  通常是被其他软件占用；换一个组合即可。
- macOS 没有公开接口枚举**其他应用**注册的全局热键。未授权输入监控时，仍可用
  “按下组合后有没有出现 SnapKit 遮罩”来判断；授权后会自动标记无响应。

## 目录结构

```
SnapKit/
  App/          AppDelegate、菜单栏、热键注册
  Capture/      ScreenCaptureKit 采集、窗口命中、截图流程
  Selection/    全屏选区遮罩（冻结首帧、取色 HUD、区域/窗口模式）
  Editor/       标注模型、渲染、原位画布、浮动工具条、OCR、导出
  Settings/     设置窗口、快捷键录制控件
  Support/      偏好、Carbon 热键、输入监控、权限、键位、Tabler 图标（TablerIcon.swift）
docs/
  REFERENCES.md 能力 → 参考项目/源码位置索引（新增功能前先看）
scripts/
  build-app.sh  编译 + 组装 .app + 固定证书签名
  run.sh        重新构建、安装到 /Applications 并启动
  make-icon.swift 生成 AppIcon.icns
```

## 图标规范

- 界面图标**统一取自 Tabler Icons**（MIT），不自己画、不手改路径、不从其他图标库混搭。
- 全部图标集中在一个文件：`SnapKit/Support/TablerIcon.swift`。新增或替换时：
  1. 到 <https://tabler.io/icons> 搜同名图标，确认是 **outline** 版本（24×24、stroke 2、圆头圆角）；
  2. 复制 SVG 里的 `<path d="...">`（跳过 `stroke="none"` 的占位路径），按现有格式加一个 case；
  3. 用 `TablerIcon.某图标.image()` 取模板图，交给 `NSButton.image`，由 `contentTintColor` 着色。
- 文字工具用 `letter-a`（字母 A），马赛克用 `grain`，OCR 用 `text-recognition`，菜单栏用 `screenshot`。
- 配色固定：所有图标默认 `labelColor`（深色模式自动反白）；只有「取消」是 `systemRed`，「撤销/重做」可用时黑色、不可用 `tertiaryLabelColor`。当前工具选中态只加背景高亮，图标本身不换色，其他按钮也不做状态变色。
- 改完跑 `--icon-test`：所有图标必须能解码成模板图、栅格化墨迹覆盖在 2%–45% 之间，
  同时输出 `/tmp/snapkit-icons.png` 对照图。
- Tabler 里确实没有合适语义时，先换一个 Tabler 同义图标；仍没有再讨论是否引入第二套，不要自行绘制。

## 已知限制

- 没有长截图、录屏、美化、历史记录——这些在 `docs/REFERENCES.md`
  里已经标好参考实现，按需加。
- OCR 只做整图纯文本复制，不提供框选、文本层选择或二次编辑；复杂多栏排版、低对比度、
  小字、旋转文字和手写体仍可能漏字或顺序不理想。
- 选中的标注支持移动、8 点变形、改色/粗细；已提交的文字可双击重新编辑；四角拖拽等比调整字号，不做横向/纵向拉伸；文字标注为单行；描边宽度和底色填充会随字号等比缩放。
- 截图支持鼠标拖动与滚轮缩放；缩放比例是临时视图状态，不影响导出的原图像素。
- 本地使用自签名证书 `SnapKit Local Signing`，构建脚本自动签名；本机重编译不会掉授权。
  换证书或换机器时需要重新授权一次。分发给别人的 Mac 仍需对方信任证书/右键打开，
  且每台机器各自授权一次；正式分发应换 Developer ID 并公证。

## 参考与许可

实现思路参考了 capcap、Capso、Snapzy、ScrollSnap 等 MIT/BSD 项目，
具体到文件和 API 的索引见 [`docs/REFERENCES.md`](docs/REFERENCES.md)。
GPL 项目（macshot、snow-shot、flameshot）只做交互参考，不复制代码。

界面图标来自 [Tabler Icons](https://tabler.io/icons)（MIT，版权归 Paweł Kuna 与贡献者），
SVG 原文内嵌在 `SnapKit/Support/TablerIcon.swift`，没有改动路径，也没有自绘图标。

本项目 MIT。
