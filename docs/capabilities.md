# glance — capability table (the sill-migration baseline)

What glance could do before its panel and its Markdown renderer moved onto
[sill](https://github.com/akira-toriyama/sill), and what the move changed. The rule it
serves: **a migration never removes a capability.** A row leaves this table only by a
decision of the maintainer, recorded on the row.

The move shipped in glance 3.0.0, on sill `13.2.0`. Sections 1 to 5 are the state before
it. [Section 6](#6-where-the-app-and-its-documents-disagreed) says which side won where
the app and its documents disagreed, and [section 7](#7-after-the-move) holds what was
measured on the new build.

- **Measured at:** glance `6676a20`, whose sources are those of release `v2.0.0`,
  with sill `8.9.1`. The sill column was checked against sill `d8224f2`
  (`v10.4.0` plus CI and docs commits).
- **How:** a row marked **VM** was exercised on 2026-12-22 in a macOS 26 virtual
  machine cloned from [capsule](https://github.com/akira-toriyama/capsule)'s base,
  with synthetic pointer and key events. The sill parts ran there too, in a test
  panel made of `makeWindowShell`, a SwiftUI `ScrollView` and `MarkdownView`. A row
  marked **test** names the test that pins it (`MarkdownRendererTests` now lives in
  sill, with the renderer). Any other row was read from the
  source and not exercised, except where it says **offscreen**: run in a window
  that was never shown.
- **Who reads it:** each task that replaces a part copies the rows of that part into
  its acceptance list, and checks them again in the virtual machine. A task that
  proves a row wrong corrects the row in its own pull request.

Terms follow [glossary.md](glossary.md).

## 1. AppKit in glance, and where each part went

| Before | Role | Went to |
|---|---|---|
| `NSPanel` in `ViewerPanel.makePanel` | the non-activating panel | sill `makeWindowShell`: `.titled(resizable: true, closable: true)`, and `.borderless` for `--hud`. sill's `Chrome.hud` is a system HUD window with a title bar, a different thing |
| root `NSView` with a `CALayer` | the background, and the HUD's rounded corners | SwiftUI |
| `NSScrollView` | scrolling | SwiftUI `ScrollView` (section 3) |
| `NSTextView` on a TextKit 1 stack | selectable text | sill `MarkdownView`, which owns the selectable-rich-text floor. It has no form for plain text |
| `GlanceLayoutManager` (`NSLayoutManager` subclass) | the inline-code pill | deleted. sill's `InlineCodePillLayoutManager` is a port of it |
| `MarkdownRenderer` and the direct `swift-markdown` dependency | Markdown to `NSAttributedString` | deleted. sill's `MarkdownRenderer` is a port of it |
| `NSEvent` monitors in `ViewerPanel.present` | click-outside, Esc, ⌘W | sill `ShellDismissMonitor`, which has Esc and clicks in glance's own windows (section 2) |
| `NSAnimationContext` fades | fade in and out | sill `ShellFade` |
| `NSPasteboard`, `NSApplication` | `--copy`, the process lifecycle | stay |
| `PanelGeometry`, `Defaults` (`GlanceCore`) | placement and size | stay |

## 2. The panel

| Capability | Evidence | sill parts |
|---|---|---|
| Showing the panel leaves the source app frontmost, and typed keys still reach it | VM | VM: the source app stays frontmost, and the panel is not key |
| Floats above other windows (`.popUpMenu`, layer 101), on every Space and over full-screen apps | VM for the layer | knobs of `WindowShellSpec` |
| Title bar with `--title`, a close button and a zoom button | VM | yes |
| Dragging the title bar moves the panel, under `--sticky`. Without it the press itself dismisses the panel (section 7). A drag that starts on the text does not move it, although `isMovableByWindowBackground` is set | VM | VM: same |
| Dragging an edge or a corner resizes the panel | VM | `resizable: true` |
| Once the panel is key, the arrow, Page Up/Down, Home and End keys scroll the text. At a new panel width the text wraps again | offscreen, without Up and Page Up | offscreen: same |
| The wheel scrolls the text while the source app keeps key | VM | VM: yes |
| The first click or drag on the text only makes the panel key. The second drag selects | VM, 3 of 3 | VM: same, 3 of 3 |
| Dismiss: a left, right or middle click in another app | VM | VM: **missing**. The monitor sees clicks in glance's own windows only |
| Dismiss: Esc, once the text was clicked. A click on the title bar does not give the panel key | VM, corrected 2026-12-23 | VM: yes, 3 of 3 |
| Dismiss: ⌘W, under the same condition | VM | VM: **missing** |
| Dismiss: `--auto-close` | VM | stays in glance |
| Dismiss: the close button, also under `--sticky`. The process ends | test `CloseButtonTests`, VM with the 2.0.1 build, 6 of 6 | VM: **missing**. The panel closes and the process stays: the shell reports no close to its host |
| `--sticky`: a click outside does not dismiss, and Esc still does | VM | `onOutsideClick: false` |
| `--hud`: no title bar, rounded corners (10 pt), at least 40 pt high | VM for the title bar, test `PanelGeometryTests` for the height | `.borderless` with a SwiftUI clip |
| Fades in and out in 0.14 s. A timer, not the animation's completion, ends the process, so it also ends with the display asleep (comment in `ViewerPanel.dismiss`) | read | `ShellFade` waits for the completion. Its duration is a knob (default 0.16 s) |
| Auto height: the text height plus insets, clamped to 80–600 pt | test `PanelGeometryTests` | `NSHostingView.fittingSize` gives the height before a window exists (measured) |
| Without `--at` the panel is centered on the visible screen. `--height` is taken as it is, with no clamp | test `PanelGeometryTests` | stays in glance |
| `--at` is pulled inside the visible screen | test `PanelGeometryTests` | stays in glance |

## 3. The text

| Capability | Evidence | sill parts |
|---|---|---|
| Plain text by default: stdin as it is, line spacing 4 pt | VM, read for the spacing | **missing**. `MarkdownView` parses every string as Markdown |
| Selection by drag, and word selection by double-click | VM | VM: yes |
| A selection drag past the panel's edge scrolls the text | VM | VM: yes, through SwiftUI's `ScrollView` |
| Right-click menu with Copy, Share, Speech and Services | VM. Only Copy was chosen | same text view |
| A click on a link opens it in the browser, and the panel stays | VM, under `--sticky` | same text view |
| Headings (6 sizes, h1 and h2 underlined), bold, italic, strikethrough, inline-code pill, links | test `MarkdownRendererTests`, VM for italic and the pill, read for the underline | yes |
| Code block with its language as a label, one font and one colour | test `MarkdownRendererTests` | yes, with no highlighter passed |
| Tables, task lists, block quotes, lists, thematic break | test `MarkdownRendererTests` | yes, and a table also follows the column alignment (`:---:`), which glance ignores |
| Images show as `[image: alt]`, HTML shows as source | VM | yes |
| `--font-size` scales the body and the headings | read | `MarkdownStyle.baseFontSize` |
| Fixed dark palette, `catppuccin-mocha` | VM | the same `ResolvedPalette` |

The same Markdown looks different in three ways, measured on 2026-12-22 by rendering
both offscreen at 380 pt wide with a 16 pt font:

- **Taller.** sill gives the line after a table, a quote or a code block the body
  font, so the gap there grows. The demo text in `run.sh` is 1138 pt high in sill and
  1105 pt in glance. A sample of lists is 260 pt in both.
- **Wider.** sill sets the text container's `lineFragmentPadding` to 0, and glance
  leaves AppKit's 5 pt on each side. With the same 18 pt inset, lines wrap 10 pt
  later. An inset of 23 pt keeps glance's wrapping.
- **Cut at the sides.** A code block, a table and a quote bar are drawn 3 pt past the
  text on each side. With no padding, that part falls outside sill's text view and is
  clipped, also when the view has a SwiftUI padding around it.

## 4. CLI

`glance --help` lists the flags, and README § CLI is a copy that CI compares. glance
has no config file. `GLANCE_DEBUG=1` is its only environment variable.

| Capability | Evidence | sill `CLIKit` 10.4 |
|---|---|---|
| Flags with no domain and no verb: `glance --markdown --title T` | VM | **missing**. A flag before a domain is a usage error |
| A usage error exits 2 with one reason on stderr | VM | exits 2 as well |
| Empty stdin exits 0 and shows nothing | VM | stays in glance |
| `--at` takes negative numbers | test `GlanceCLITests` | yes, values are taken verbatim |
| `--width`, `--height`, `--font-size` and `--auto-close` refuse 0 and below | test `GlanceCLITests` | stays in glance: a rule on a value |
| `--sticky` refuses `--hud` and `--auto-close` | test `GlanceCLITests` | stays in glance |
| A flag given twice: the last one wins | VM | a usage error |
| `--help` and `--version` work after other flags | VM for `--help` | only alone |
| `--copy` puts stdin on the clipboard | VM | stays in glance |

## 5. Distribution

Every path ships the bare binary. There is no `.app` and no `package.sh`.

| Path | What it does |
|---|---|
| Homebrew `akira-toriyama/tap/glance` | builds the release tag's tarball with `swift build` and installs the binary |
| `./install.sh` | runs `build.sh`, then copies `bin/glance` to `~/.local/bin`; does nothing when another `glance` is on PATH |
| The GitHub release | carries `glance` and `glance.sha256` |

The binary has to work with no file beside it (`build.yml`, "Binary alone shows a
panel"). sill keeps to that from `v9.0.0`, which holds the icon files in source: a
test binary linked with `ThemeKit` and `MarkdownKitUI` showed its panel in the
virtual machine with nothing beside it.

## 6. Where the app and its documents disagreed

The app column was observed on 2026-12-22, before the move.

| The documents said | The app did | Since 3.0.0 |
|---|---|---|
| Esc and ⌘W are the safety valve | Not under `--hud`: a borderless `NSPanel` never becomes key. Elsewhere they work only after a click on the panel | The documents: both also work under `--hud`, after a click on the panel |
| The text view has a find bar (`usesFindBar`) | ⌘F shows nothing: glance has no menu to send the action | The documents: ⌘F opens it. Esc closes the find bar first, then the panel |
| ⌘C copies (comment in `ViewerPanel.present`) | It copies nothing, for the same reason. Copy in the right-click menu works | The documents |
| `--at` is the panel's top left | It is the top left of the content. The title bar sits above it, 32 pt high. Under `--hud` the point is exact | The documents: the whole panel starts at the point, so a titled one is 32 pt lower than before |
| Auto height adds the title bar's height | The 28 pt are added to the content, which excludes the title bar, so a blank band stays under the text | The panel ends one margin below the text. Below the minimum of 80 pt (one or two lines) the rest stays blank |
| Auto height fits the text | The text is measured 10 pt wider than it is laid out, so a line that wraps only in the panel is not counted. Under `--hud` that last line is out of sight until scrolled (offscreen) | The documents: the panel measures the view it shows |
| Links have the palette's `primary` colour, `#CBA6F7` | They are `#419CFF`: `NSTextView.linkTextAttributes` wins | The documents |
| Table rules are 0.5 pt and 1.2 pt, and the quote bar is 4 pt | The vertical rules are drawn 7 pt and 8 pt wide and the bar 10 pt | The documents |
| Nested lists align under their parent | Every level from the second on has the same 18 pt indent and the same bullet | The documents: each level steps in, and the bullet changes up to the third |

Not measured: several displays, full-screen Spaces, VoiceOver, and the fade with the
display asleep.

## 7. After the move

Measured on 2026-12-23 in the same kind of virtual machine, with 2.0.1 and the new build
side by side.

- **The VM gate.** capsule's `glance` profile holds the rows on focus, `--at`, the auto
  height, the wheel, the End key, the title-bar drag, `--sticky` and every dismiss path.
- **A click beside the text.** sill's text view ends where the text does, and the space
  around it took no click: Esc did nothing after a click there, and a selection could not
  start there. glance hands such a click to the text (`ViewerHostingView`), as 2.0.1 did
  with a text view as large as the panel.
- **The keys.** The window had no first responder, so the arrow, page, Home and End keys
  scrolled only after a second click. glance gives the text the focus before the panel is
  shown.
- **A press on the title bar dismisses the panel** unless `--sticky` is set, in 2.0.1 and
  on sill before `11.2.1`. The window server also reports it as a press in another app.
  Unverified with a real mouse: the measurement used synthetic events.
- **The look.** The same Markdown takes the same lines at the same width. The gap after a
  table, a quote or a code block is wider, as section 3 says. A text that fits the panel
  shows no scroll bar, where 2.0.1 kept an empty one.
- **The command line** is a `CLIKit` grammar without domains, which sill has from
  `13.1.0`. One row of section 4 changed: a flag given twice is a usage error. `--help`
  and `--version` still work after other flags. Numbers that are not finite (`nan`,
  `inf`) are refused as well, and stdin that is not UTF-8 is an error with exit 1, where
  2.0.1 showed nothing and exited 0. Test `GlanceCLITests` pins these.
