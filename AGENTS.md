# SnapKit project rules

## Icons

- All UI icons come from **Tabler Icons** (MIT). Do not draw icons by hand, edit their path data, or mix in another icon library.
- The only icon source file is `SnapKit/Support/TablerIcon.swift`: each case embeds the original Tabler **outline** SVG (24×24, stroke 2, round caps/joins) and `image(pointSize:)` returns a template image that follows `contentTintColor`.
- Tool mapping in `AnnotationTool.tablerIcon`: `select→pointer-2`, `rectangle→square`, `ellipse→circle`, `line→slash`, `arrow→arrow-up-right`, `pen→pencil`, `highlighter→highlight`, `text→letter-a`, `mosaic→grain`.
- Color rules: every icon uses `labelColor` by default; only close is `systemRed`, and undo/redo switch between `labelColor` and `tertiaryLabelColor` based on availability. The active tool is indicated by background only — never recolor icons for state.
- Other icons: OCR `text-recognition`, undo `arrow-back-up`, redo `arrow-forward-up`, save `device-floppy`, copy `copy`, close `x`, menu bar `screenshot`.
- To add an icon: pick the outline icon on <https://tabler.io/icons>, copy its `<path d="...">` entries (skip the `stroke="none"` placeholder path), add a case, then run `./.build/release/SnapKit --icon-test` and inspect `/tmp/snapkit-icons.png`.
- If Tabler genuinely lacks the semantic, choose the closest Tabler synonym first; discuss a second library with the user only if that fails.

## Other conventions

- Native Swift + AppKit + ScreenCaptureKit + CoreImage only, no third-party runtime dependencies, minimum macOS 14.0.
- Sign with the fixed certificate `SnapKit Local Signing`; never ad-hoc.
- The live editor is `InlineEditorController` / `InlineCanvasView`; `EditorWindowController` / `AnnotationCanvasView` are legacy.
- Every UI change must keep the diagnostics green: `--annotation-test`, `--editor-persistence-test`, `--pin-window-test`, `--fast-capture-test`, `--pin-clipboard-test`, `--icon-test`, `--snapshot-mosaic`.
