# Perch

原生 macOS 截图与标注工具。Swift + AppKit + ScreenCaptureKit，无第三方依赖、无 Electron、无遥测。

当前版本 **1.0.5**，目标是把「截图 → 标注 → 复制/保存」这条最小闭环做扎实。更新记录见 [CHANGELOG.md](CHANGELOG.md)，开发进度和当前验证状态见 [PROGRESS.md](PROGRESS.md)。

## 轻量化

- Release 安装包约 **1 MB**（本机 `1.0 MB`），可执行文件约 `770 KB`；没有第三方库、没有内嵌运行时、没有 Electron/WebView。
- 空闲 physical footprint 约 **21–22 MB**（Activity Monitor 的“内存”口径）；RSS 里的共享系统框架页不算应用私有内存。
- 截图、标注、复制/保存的峰值由截图像素数决定，通常每份全尺寸位图约 `4 bytes/px`；多屏选区会同时冻结各屏，峰值是各屏之和。没有标注时复制/保存直接复用原图，避免再复制一份。
- 剪贴板只编码 PNG；保存用 ImageIO 直接写文件，避免先构造整张 PNG `Data`。
- 不做截图历史、缩略图缓存或后台索引；只有用户明确保存的文件会落盘。
- `.build/` 是开发缓存（本机约 `500 MB`），不属于安装包；需要释放时执行 `swift package clean`，不影响 `/Applications/Perch.app`。

## 技术框架

- **语言与运行时**：Swift 6、macOS 14+，原生 AppKit；没有 SwiftUI、Electron、WebView 或第三方运行时依赖。
- **截图采集**：ScreenCaptureKit + CoreGraphics。区域/窗口/全屏截图，多屏同时冻结首帧，Retina 按原生像素采集；窗口命中由 `WindowHitTester` 完成。
- **界面**：AppKit 自定义控件和 Core Animation layer。设置页、浮动工具条、选区遮罩均为原生视图；`NSStackView` 负责布局，自绘控件负责 demo 对齐的尺寸和状态。
- **标注与导出**：`InlineEditorController` / `InlineCanvasView` 维护标注模型，`AnnotationRenderer` 用 CoreGraphics 合成；ImageIO 写 PNG/JPEG，支持 Retina 降采样。
- **文字与 OCR**：`NSTextField` 透明输入框负责文字编辑，Vision `VNRecognizeTextRequest` 负责完全离线的整图/区域 OCR。
- **界面语言**：引导、设置、菜单、选区和编辑器使用 `SnapKit/Resources/{zh-Hans,en}.lproj/Localizable.strings`。同一条文案在两份文件中用相同的键；界面通过 `L("region")` 或 `L("intro.first", combo.display)` 读取。切换语言统一调用 `Localization.select`。
- **快捷键**：Carbon `RegisterEventHotKey` 注册全局快捷键；`CopySymbolicHotKeys` 检查 macOS 自带快捷键；授权输入监控后，通过只读事件监听补充菜单跟踪期间的截图快捷键。混合路径按原始按键时间去重。
- **持久化与系统集成**：UserDefaults 保存偏好；`NSOpenPanel` 选目录；`SMAppService` 管理登录启动；自签名证书固定 bundle 身份，避免重编译后 TCC 授权失效。
- **构建**：Swift Package Manager 可执行目标 + `scripts/build-app.sh` 组装 `.app`、复制图标、签名；无 Xcode 工程、无构建步骤依赖。

## 开发思路

1. **先定交互，再做实现**：仓库外的 `snapkit-settings-mock.html` 是设置页视觉基线，App 向 demo 对齐，不反向改 demo。新增设置先确认控件、文案、行高和点击路径，再落到 AppKit。
2. **保持原生和轻量**：只使用系统框架，避免引入编辑器、Web 容器或大型 UI 依赖；截图、标注、OCR、剪贴板都走系统 API，减少启动和内存开销。
3. **原位工作流**：截图后不打开居中编辑器，而是在屏幕原位置贴图、按需打开编辑工具条；只有截图和工具条区域拦截鼠标，其余区域穿透，尽量不打断用户当前工作。
4. **功能必须有真实落点**：每个设置项都要能写回偏好并影响实际行为；例如保存格式影响 ImageIO 导出，Retina 影响导出尺寸，快捷截图影响 `showAfterCapture`，登录启动直接调用 `SMAppService`，屏幕录制按钮打开系统隐私面板。
5. **诊断驱动迭代**：用 `--snapshot-*` 输出 UI 快照，用 `--settings-test`、`--hotkey-test`、`--fast-capture-test` 等命令行自检验证真实行为；每次 UI 改动同时检查快照和交互链路。
6. **明确能力边界**：OCR、第三方快捷键占用、跨机器签名等受系统 API 限制的地方在 README「已知限制」中写清楚，不把不可检测的能力包装成已实现。

## 已实现

> 完整功能清单在下面；当前版本已完成截图、选区、标注、OCR、贴图、快捷键和设置页，仍在持续打磨交互与稳定性。进度与验证记录见 [PROGRESS.md](PROGRESS.md)。

- 首次启动时按引导设置屏幕录制权限和快捷键。中途关闭后，下次启动继续当前步骤；点「开始使用」后才进入常驻模式。之后可在「设置 → 关于 → 新手引导」从头重看。修改的偏好即时生效，关闭或完成后回到「关于」，下次启动不会重复引导。
- 启动时常驻菜单栏。点击 Perch 鸟形图标可切换「开机启动」、打开「设置」或「退出」；勾选状态与「设置 → 通用 → 登录启动」同步。仅在设置窗口打开期间显示 Dock 图标。
- 三种截图：区域、窗口、全屏
- 设置页：顶部「通用 / 快捷键 / 关于」三段导航，下方显示对应内容；tab 88×58、图标 24pt + 文字 12pt（间距 4），页面/卡片/行高与 `snapkit-settings-mock.html` 的 Safari 渲染逐项对齐
- 应用设置：切换应用取消选区使用 42×24 自绘开关；关于页副标题为「极简截图与标注工具」
- 「快捷截图」开关：开启后截图直接复制到剪贴板，不打开编辑浮层；默认关闭
- 保存设置：默认保存到 `~/Documents/perch`。自动模式优先用 PNG 保存文字、纯色界面和透明图片，用 JPEG（`.jpg`，80%）保存照片、渐变和噪点较多的图片。可手动指定 PNG 或 JPEG，或开启 1 倍分辨率保存；「登录时自动启动」使用开关
- 在「设置 → 通用」中切换「快捷截图」
- 选区界面：多屏、Retina 原生像素、冻结首帧（取色和裁剪用同一张图）；不压暗全屏，只给窗口/选区加浅灰，蓝色细高对比描边；多屏时只在指针所在屏显示提示，另一块屏不显示“拖拽选择区域”，首次点击也直接落入选区；尺寸提示、Esc 取消
- 取色器：遮罩内实时显示指针坐标与色值；默认 HEX，按一下 Shift 切换 RGB/HEX 并保持；按 `C` 复制当前色值并立即退出截图，不等待区域确认（不再使用 ⌘C）
- 窗口吸附：区域/OCR 模式下鼠标未按下时自动高亮光标下的窗口，单击直接截窗口或识别；按住拖拽仍是自由选区
- 全局快捷键：默认 `⌃⌥A` / `⌃⌥W` / `⌃⌥F` / `⌃⌥O` / `⌃⌥P`，可在设置里录制修改（不限制修饰键，支持单键或任意 ⌘/⌥/⌃/⇧ 组合）；与 macOS 自带快捷键冲突会立即提示，其他应用占用会在按下后标记「按下无响应」
- 设置里显示每个快捷键的状态：已注册 / 系统占用 / 注册失败 / 按下无响应
- 快捷键设置用独立键帽徽标展示每个按键；点键帽框进入录制，框尾 `✕` 清除；录制时状态点呼吸、显示提示条，可随时取消
- 引导和设置通过同一个 `ShortcutController.recorder(for:)` 录制。灰点表示未设置或已注册待验证；实际收到全局按键后变绿，系统占用、注册失败或按下无响应显示红色。
- 快捷键冲突检测：设置 → 快捷键 →「打开系统设置」可选授权；按下组合后若本应用没收到，会标记为“按下无响应”
- OCR 选区同样不压暗，只给窗口/选区加浅灰；识别失败不会覆盖剪贴板
- 贴图选字：在支持实况文本的 Mac 上，直接拖选图片中的文字，按 ⌘C 或右键「复制」复制所选文字。Esc 或点击空白处取消选择。拖空白处移动贴图，文字密集时按住 ⌥ 拖动。使用标注工具时优先绘制，切回鼠标工具即可继续选字。
- 贴图日常置顶，参与 macOS「展示桌面」。焦点贴图使用蓝色阴影，失焦变灰。
- 贴图查看：悬停显示左上角编辑、右上角关闭；也可右键复制、下载、勾选「打开工具栏」、恢复比例或关闭。恢复比例以贴图初始大小为 100%，右键复制和下载后保留贴图。
- 工具：矩形、椭圆、线条、箭头、铅笔、马克笔、文字、马赛克；可选颜色与粗细
- 屏幕取色：点击色板右侧的吸管，单击屏幕取色，Esc 取消。选中标注时可直接改色并撤销，否则用于下一笔。色板保留最近一次自定义颜色。
- 工具条分两行：第一行是工具与撤销/重做/清空标注/保存/复制/完成，第二行只显示当前工具或选中标注用得到的参数（粗细、颜色、文字效果/字号、马赛克模式与密度），没有参数时自动收起
- 马赛克支持「马赛克」与「高斯模糊」两种模式，框内已有标注会一起处理，之后添加的标注保持清晰。密度滑块控制块大小/模糊强度；选中马赛克后滚轮直接调密度，选中文字后滚轮调字号
- 标注二次编辑：画完立即自动选中刚绘制的图形；只有使用对应绘图工具时，悬停才会显示标注阴影，单击可拖动或改色。矩形与椭圆拖动轮廓可移动，拖控制点可缩放，在空心处起笔可继续绘制同类图形；鼠标工具拖动整张截图；矩形、椭圆、铅笔、马克笔、马赛克显示 8 个控制点，文字显示 4 个角和上方旋转圆点，线条/箭头只显示 2 个端点；`Del` 删除，`⌃⇧C` / `⌃⇧V` 复制/粘贴，按住 `⌃` 拖拽直接克隆；改颜色/粗细会应用到当前选中形状；文字支持常规阴影、细黑描边和圆角底色三种效果
- 箭头/直线：选中线或箭头后按 `Tab` 在两者之间切换；箭头不再显示矩形包围盒，只保留两个端点
- 文字编辑：工具条新增「字号 px」输入框，可直接输入像素字号，选中文字时显示并修改当前文字；拖动四角会等比缩放字号（只改变字号，不横向/纵向拉伸变形），拖动上方小圆点旋转；双击任意已有文字可回填原内容重新编辑，保留原字号、位置、旋转和描边/底色样式；按住 `Shift` 再拖动四角可把旋转文字恢复水平并保持字号；输入框透明、宽度随文字数量增长，并且编辑时只显示一份文字（原标注与选择框暂时隐藏），输入字号与确认后完全一致
- 鼠标在截图内滚动：未选中标注时按滚轮/触控板缩放整张截图（围绕指针缩放），缩放百分比跟随截图左上角（拖动截图后也跟着移动）；选中标注后滚轮按类型调参数——**文字调字号、马赛克调密度、其他标注调线宽**，都不缩放截图；未选中时 `⌥ + 滚轮` 也可调线宽，粗细滑杆同步变化；缩放时降低阴影/采样开销避免卡顿
- 文字识别：工具条「识别文字」按钮，用本机 Vision 识别整张截图，识别结果直接复制为纯文本；不弹选框、不做二次编辑
- 快速 OCR：`⌃⌥O` 进入不压暗的文字选框，默认高亮鼠标下窗口，单击/回车确认，或拖拽选区；直接识别并复制；成功/失败用轻量浮窗提示，不打开编辑器
- 快捷贴图：`⌃⌥P` 或应用菜单「截图 → 快捷贴图」，把系统剪贴板内容转成图片并置顶显示；支持剪贴板图像，也支持纯文字（白底、自动换行渲染成图片）；按显示器缩放比例显示，可跨屏拖动、标注、复制和保存。按 1 倍分辨率保存只影响文件，不降低剪贴板像素
- 撤销/重做（⌘Z / ⇧⌘Z）
- 复制到剪贴板（回车 / ⌘C）、另存为（⌘S，按设置里的格式与 Retina 选项导出）；复制成功后短暂提示，保留贴图和当前编辑状态
- 收起工具栏：点 ✓、取消右键菜单的勾选或按 Esc，保留标注和撤销历史。再次点击当前工具切回鼠标。清空标注可用 ⌘Z 撤销、⇧⌘Z 重做。查看时如有文字选区，Esc 先取消选择；否则关闭当前贴图。
- OCR 完全离线：`VNRecognizeTextRequest`，`.accurate`，`zh-Hans` + `en-US`，不上传图片
- 屏幕录制权限检查与系统设置跳转

## 构建与运行

需要 macOS 14+ 和 Swift 6 工具链（命令行工具即可，不强制完整 Xcode）。

```bash
cd snapkit
./scripts/run.sh          # 编译、签名、安装到 /Applications 并启动
```

`run.sh` 会优先装到 `/Applications/Perch.app`（方便从启动台/Dock 启动）；
没有写权限时退回 `~/Applications/Perch.app`。只打包不安装：

```bash
./scripts/build-app.sh release
open build/Perch.app
```

### Apple Silicon 发布包

当前发布包只包含 Apple Silicon（M 系列 / `arm64`），不包含 Intel 版本：

```bash
./scripts/package-release.sh arm64
# 生成 outputs/Perch-1.0.5-macOS-AppleSilicon-arm64.dmg
```

脚本会校验二进制架构、固定签名和 DMG 完整性；Intel 版本需后续单独构建并单独命名，不能与 Apple Silicon 包混用。

启动后图标出现在菜单栏（Perch 鸟形标志）。首次截图需要在
「系统设置 → 隐私与安全性 → 屏幕录制」里勾选 Perch，然后重启应用。

想启用快捷键冲突检测：「设置 → 快捷键 → 打开系统设置」，
在「系统设置 → 隐私与安全性 → 输入监控」里勾选 Perch，然后重启应用。
这项权限用于快捷键冲突检测，以及在其他应用菜单展开时及时响应截图、OCR 快捷键。仅匹配已注册的组合，不读取输入文字、不拦截按键。

## 固定签名（打包前必需）

ad-hoc 签名的 designated requirement 是 `cdhash`，每次重新编译都会变，
屏幕录制授权随之失效。用固定证书签名后，TCC 记录的是「bundle id + 证书」，
重编译不受影响。

一次性创建本地证书：

1. 打开「钥匙串访问」→ 菜单「钥匙串访问」→「证书助理」→「创建证书…」
2. 名称：`SnapKit Local Signing`；身份类型：**自签名根证书**；证书类型：**代码签名**。
3. 勾选「让我覆盖默认值」，有效期 3650 天，继续到底。
4. 双击生成的证书 →「信任」→ 把「代码签名」设为「始终信任」。

`scripts/build-app.sh` 使用 `SnapKit Local Signing` 签名并校验。证书不可用或校验失败时停止安装，不回退到 ad-hoc。首次更换签名身份后，可能需要在系统设置里重新添加应用并授权。

Release 打包只剥离 `.app` 副本中的调试和本地符号，`.build/release` 保留未精简的原件，便于调试。

## 自检

不依赖屏幕权限的核心链路自检（坐标裁剪 + 标注合成）：

```bash
./.build/debug/Perch --selftest
# 输出 /tmp/snapkit-selftest.png
```

以应用 bundle 身份检查权限并真实采集一次：

```bash
open -W build/Perch.app --args --doctor
cat /tmp/snapkit-doctor.txt
# 成功时输出 /tmp/snapkit-doctor.png
```

区域 / 窗口 / 快捷键 / 界面自检（会真实截屏，需要已授权）：

```bash
open -W build/Perch.app --args --region-test   # 模拟 800×600 选区，输出原位编辑快照
open -W build/Perch.app --args --window-test   # 抓一个窗口，输出原位编辑快照
open -W build/Perch.app --args --hotkey-test   # 真实注册五个全局热键
./.build/debug/Perch --fast-capture-test        # 验证快速截图直接写剪贴板、不创建浮层
./.build/debug/Perch --selection-screen-test    # 双屏：2 块遮罩、仅指针屏 active、首次点击可落入选区
./.build/debug/Perch --pin-clipboard-test       # 验证剪贴板图像/文字都能转成贴图
./.build/debug/Perch --annotation-test          # 文字四角缩放、透明输入框、旋转/Shift 摆正、Tab 切换、参数行显隐、滚轮调字号/密度
./.build/debug/Perch --snapshot-mosaic           # 马赛克/高斯模糊四种密度对比图 + 区域边缘数值校验
./.build/debug/Perch --snapshot-toolbar          # 鼠标/矩形/文字/马赛克各工具的第二行参数快照
./.build/debug/Perch --editor-persistence-test  # 指针移出截图时穿透、移回后可继续操作
./.build/debug/Perch --snapshot-text-style      # 常规阴影/细描边/圆角底色快照
./.build/debug/Perch --snapshot-text-input      # 透明文字输入框快照
./.build/debug/Perch --snapshot-settings        # 设置页三页快照（general/shortcuts/about）
./.build/debug/Perch --shortcut-recorder-test   # 键帽拆分、绿色呼吸录制态、取消与真实按键录制
./.build/debug/Perch --snapshot-shortcuts-recording  # 快捷键录制态快照
./.build/debug/Perch --snapshot-shortcuts-status     # 快捷键绿/红状态圆点快照
./.build/debug/Perch --settings-test            # 设置页切页、格式/Retina 落盘、自动保存与偏好恢复
./.build/debug/Perch --snapshot-ui             # 原位工具条/设置界面快照
./.build/debug/Perch --snapshot-ui --snapshot-inline     # 原位工具条快照
./.build/debug/Perch --snapshot-ui --snapshot-selection  # 取色 HUD 快照
./.build/debug/Perch --snapshot-ui --snapshot-conflict   # 快捷键冲突状态快照
```

结果分别写到 `/tmp/snapkit-*-test.txt` 和 `/tmp/snapkit-*.png`。

设置里的快捷键状态说明：

- `已注册`：系统接受了该组合。按一次后，Perch 收到 Carbon 回调才会标为已验证。
- `系统占用` / `注册失败`：与 macOS 自带快捷键相同，或 Carbon 注册失败，需要换一个。
- `按下无响应`：已授权输入监控，旁路监听到组合被按下，但本应用没有收到 Carbon 事件，
  通常是被其他软件占用；换一个组合即可。
- macOS 没有公开接口枚举**其他应用**注册的全局热键。未授权输入监控时，仍可用
  “按下组合后有没有出现 Perch 遮罩”来判断；授权后会自动标记无响应。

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

- 界面功能图标**统一取自 Tabler Icons**（MIT），不自己画、不手改路径、不从其他图标库混搭。
- 功能图标集中在一个文件：`SnapKit/Support/TablerIcon.swift`。新增或替换时：
  1. 到 <https://tabler.io/icons> 搜同名图标，确认是 **outline** 版本（24×24、stroke 2、圆头圆角）；
  2. 复制 SVG 里的 `<path d="...">`（跳过 `stroke="none"` 的占位路径），按现有格式加一个 case；
  3. 用 `TablerIcon.某图标.image()` 取模板图，交给 `NSButton.image`，由 `contentTintColor` 着色。
- 文字工具用 `letter-a`（字母 A），马赛克用 `grain`，OCR 用 `text-recognition`，状态栏品牌标志使用 `SnapKit/Resources/StatusBar-Icon.png` 作为 macOS 模板图。
- 配色固定：所有图标默认 `labelColor`（深色模式自动反白）；只有「关闭」是 `systemRed`，「撤销/重做」可用时黑色、不可用 `tertiaryLabelColor`。当前工具选中态只加背景高亮，图标本身不换色，其他按钮也不做状态变色。
- 改完跑 `--icon-test`：所有图标必须能解码成模板图、栅格化墨迹覆盖在 2%–45% 之间，
  同时输出 `/tmp/snapkit-icons.png` 对照图。
- Tabler 里确实没有合适语义时，先换一个 Tabler 同义图标；仍没有再讨论是否引入第二套，不要自行绘制。

## 已知限制

- 没有长截图、录屏、美化、历史记录——这些在 `docs/REFERENCES.md`
  里已经标好参考实现，按需加。
- 直接选字依赖 macOS 实况文本，不能直接修改原图中的文字。未识别到可选文字时仍可使用工具栏 OCR。复杂多栏排版、低对比度、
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
