# SnapKit 开发进度

> 当前版本：**0.2.0**  
> 更新时间：**2026-12-15**  
> 详细变更记录见 [CHANGELOG.md](CHANGELOG.md)，功能与技术框架见 [README.md](README.md)。

## 总体状态

SnapKit 已形成可用的原生 macOS 截图工具闭环：

**菜单栏启动 → 区域/窗口/全屏截图 → 原位标注 → 复制/保存/OCR/贴图**

当前重点不再是补基础功能，而是设置页与 demo 的逐项对齐、交互可靠性、快捷键状态和回归验证。

## 已完成

### 截图与选区

- 菜单栏常驻，支持区域、窗口、全屏截图
- 多屏、Retina 原生像素、冻结首帧
- 区域/OCR 模式下窗口高亮吸附，单击截窗口，拖拽自由选区
- 选区尺寸提示、Esc 取消、首次点击直接落入选区
- 取色器：HEX/RGB 切换，按 `C` 复制色值并退出

### 原位编辑与标注

- 截图原位冻结，不打开居中编辑窗口；工具条默认隐藏，鼠标进入截图/工具条显示
- 矩形、椭圆、直线、箭头、铅笔、马克笔、文字、马赛克
- 马赛克/高斯模糊、密度调节；文字字号、阴影/描边/底色
- 标注悬停、单击编辑、拖动、8 点缩放、旋转、删除、复制/粘贴、按住 `⌃` 克隆
- 文字双击重新编辑；四角等比缩放字号；Shift 拖角恢复水平
- 撤销/重做、复制、另存为、取消
- 非编辑区域鼠标穿透，不影响其他应用

### OCR 与贴图

- 整图 OCR：Vision 离线识别，结果复制为纯文本
- 快速 OCR：`⌃⌥O`，区域/窗口选择后直接识别复制
- 快捷贴图：`⌃⌥P`，剪贴板图像或纯文字转贴图并置顶

### 设置与快捷键

- 设置窗口三段导航：通用 / 快捷键 / 关于；与 `snapkit-settings-mock.html` 对齐
- 通用页：保存位置、保存格式（PNG/JPEG/TIFF）、Retina 降采样、快捷截图、登录启动、Dock 图标、切换应用取消、屏幕录制权限
- 所有可见设置均有实际行为落点，不使用占位开关：
  - 保存位置 → `NSOpenPanel` + `Prefs.saveDirectory` + 自动保存
  - 保存格式 → `Prefs.saveFormat` + `ImageExporter`
  - Retina → `Prefs.retinaDownscale` + 导出 `targetPointSize`
  - 快捷截图 → `Prefs.fastCapture` + `CaptureCoordinator.deliverCapture`
  - 登录启动 → `SMAppService.mainApp`
  - Dock 图标 → `NSApp.setActivationPolicy`
  - 切换应用 → `Prefs.cancelOnAppSwitch` + `SelectionSession`
  - 屏幕录制 → 打开系统「隐私与安全性 → 屏幕录制」
- 快捷键：五个槽位录制/清除/取消，Carbon 注册，状态显示已注册/系统占用/注册失败/按下无响应
- 占用检测：
  - 同一 App 重复组合立即提示
  - macOS 符号快捷键通过 `CopySymbolicHotKeys` 立即提示
  - 第三方应用占用：macOS 无跨进程预查询接口，通过 Input Monitoring 全局监听，在按下后标记「按下无响应」
- 关于页：版本、副标题、项目地址、作者、许可证；项目地址可点击打开 GitHub

### 工程质量

- 原生 Swift + AppKit + ScreenCaptureKit + CoreImage，无第三方运行时依赖
- 固定本地代码签名 `SnapKit Local Signing`
- 设置页/工具条/标注均有快照或行为自检
- README、CHANGELOG、`docs/REFERENCES.md` 与代码同步维护

## 本轮完成（2026-12-15）

- 设置页下拉框改为 demo 风格自绘 `SettingsPopUpButton`
- 修复「保存格式」点击无反应：`hitTest` 父坐标/本地坐标混用
- 修复屏幕录制已授权时「打开系统设置」只刷新、不打开面板
- 下拉、按钮补首次点击直接响应
- 设置页说明文字统一为 demo 次级色
- 「快捷截图」改为单开关，App 与 demo 两边同步
- 关于页删除技术栈，文案与 demo 一致

## 当前验证

在安装后的 `/Applications/SnapKit.app` 上执行：

```text
--settings-test            OK
--hotkey-test              OK
--fast-capture-test        OK
--shortcut-recorder-test   OK
--icon-test                OK
--selftest                 OK
```

`--settings-test` 额外验证：

- 保存格式、选择目录、权限按钮和全部开关的实际命中测试
- action 链路（格式写回、Retina 切换、快捷截图、切换应用、打开系统设置）
- 快捷键重复、系统占用、无法注册三条校验路径
- 三页高度、无布局溢出
- 格式/Retina/自动保存的实际文件结果

当前快捷键配置的五个组合均能真实注册；输入监控授权状态下，第三方占用会在按下后通过 `HotKeyConflictMonitor` 标记「按下无响应」。

## 后续可做

- 长截图 / 滚动截图（尚未实现）
- 录屏与 GIF（尚未实现）
- 截图历史、缩略图索引（尚未实现）
- 第三方快捷键的注册前检测：受 macOS 公开 API 限制，目前只能在按下后判定
- 正式分发：Developer ID 签名 + notarization；当前使用本地自签名证书
- 更多 OCR 版式、旋转文字与低对比度场景优化

## 目录索引

- `SnapKit/App`：应用入口、菜单栏、热键注册
- `SnapKit/Capture`：ScreenCaptureKit 采集、窗口命中、裁剪与交付
- `SnapKit/Selection`：全屏选区、取色、窗口高亮
- `SnapKit/Editor`：标注模型、渲染、原位画布、工具条、OCR、导出
- `SnapKit/Settings`：设置窗口、快捷键录制、自绘控件
- `SnapKit/Support`：偏好、快捷键、权限、Tabler 图标、诊断工具
- `docs/REFERENCES.md`：能力与参考实现索引
- `scripts/`：构建、签名、安装
