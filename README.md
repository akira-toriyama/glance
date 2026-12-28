# glance

![Platform](https://img.shields.io/badge/platform-macOS%2026%2B-blue)
![Swift](https://img.shields.io/badge/Swift-orange?logo=swift&logoColor=white)
[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](LICENSE)

A macOS one-shot CLI that **displays stdin in a non-activating NSPanel**.
The panel does NOT steal keyboard focus from the source app — you can keep
typing while the result is visible. Use as the result-display end of
selection-driven pipelines.

```sh
some-cmd | glance --title "Result" --at 800 500
```

<!-- Screenshots
Add panel screenshots to docs/img/ and reference them here, e.g.:

![markdown demo](docs/img/markdown-demo.png)
![hud toast](docs/img/hud-toast.png)

(Capture: ./bin/glance --markdown ... and Cmd+Shift+4 + Space + click the panel.)
-->

> See also: [Pipeline cookbook](docs/pipeline.md) ·
> [Glossary](docs/glossary.md) ·
> [Commit convention](https://github.com/akira-toriyama/.github/blob/main/CONTRIBUTING.md)

## Highlights

- **Non-activating panel.** `.nonactivatingPanel` + `becomesKeyOnlyIfNeeded`
  → source app keeps keyboard focus (never steals focus)
- **Soft dark chrome** — the panel + Markdown role colours derive from a
  fixed [sill](https://github.com/akira-toriyama/sill) preset
  (`catppuccin-mocha`, the app family's shared theming library), forced
  `darkAqua` for predictable contrast. Fixed look (no theme switching)
- **Full GFM Markdown** with `--markdown`: headings, bold/italic,
  inline & block code, blockquote (left bar), nested lists, **tables**
  with column alignment, **task lists** (`- [x]`), **strikethrough**,
  links — drawn by sill's `MarkdownKitUI`
- **Code blocks** in one monospace font and one color (no syntax
  highlighting). The fence language (` ```swift `) shows as a
  VSCode-style label in the top-right corner of the block
- **Anchor + sizing** via `--at <x> <y>` (Cocoa coords, the top left of
  the whole panel) + `--width` / `--height`. Anchors are auto-clamped to
  `visibleFrame`
- **Auto-size height** to content (clamped 80–600pt) when `--height`
  is omitted
- **Fade in / out** (~0.14s) matching macOS notification timing
- **Select, copy (⌘C) and find (⌘F)** in the panel, once a click gave it
  the keyboard
- **Copy on display** via `--copy` (`pbcopy` the stdin alongside the
  panel)
- **HUD mode** via `--hud` (borderless rounded panel, ideal for short
  toast-style notifications)
- **Sticky mode** via `--sticky` (only the title-bar X button dismisses;
  click-outside and `--auto-close` are disabled; Esc / ⌘W stay as a
  keyboard safety valve). Mutually exclusive with `--hud` /
  `--auto-close`.
- **Tunable typography** via `--font-size <pt>` (markdown headings scale
  relative to this)
- **Auto-close** via `--auto-close <seconds>`
- **No network**. Reads stdin only; upstream pipeline does the fetching
- **No Accessibility permission**. Just AppKit / stdin

## Pipeline

The intended composition (this diagram is the canonical one; the glossary
and the cookbook link here rather than redraw it):

```mermaid
flowchart LR
  TRIGGER["trigger<br/>(a chord hotkey, a text-selection observer)"]
  WAND["wand<br/>tome --open (action choice)"]
  SHELL["action shell<br/>(curl / jq / claude -p / your script)"]
  GLANCE["glance<br/>(display end: non-activating NSPanel)"]
  USER["user"]
  TRIGGER -->|"$SELECTION"| WAND
  WAND -->|"action-cmd"| SHELL
  SHELL -->|"stdout = stdin"| GLANCE
  GLANCE -.panel.-> USER
```

glance is intentionally thin: stdin in, panel out. Translation, AI calls,
dictionary lookup etc. live in the action shell (curl, jq, your scripts).
The structure inside the glance process (layers, dismiss paths) is drawn
in the [glossary](docs/glossary.md#where-glance-sits).

## Requirements

- macOS 26+ (Tahoe)
- Xcode Command Line Tools (`swift`), except for the prebuilt binary
- No special permissions

## Install

Homebrew:

```sh
brew install akira-toriyama/tap/glance
```

Or take the prebuilt `glance` from the
[latest release](https://github.com/akira-toriyama/glance/releases/latest). It is
signed ad-hoc and not notarized, so the release notes give the two commands that
make it run.

Or from source:

```sh
git clone https://github.com/akira-toriyama/glance.git ~/dev/glance
cd ~/dev/glance
./install.sh   # → ~/.local/bin/glance, unless another glance is on PATH
```

## CLI

```
glance — display stdin in a non-activating macOS popover

USAGE
  glance [--<flag> …]   show stdin in a floating panel;
                        the source app keeps the keyboard focus
  glance --help, -h     this help
  glance --version, -V  print the version

FLAGS
  --title TEXT          window title
  --at X Y              top left of the panel, in Cocoa screen coordinates
                        (Y-up), moved inside the visible screen if needed
                        (default: centered on the screen)
  --markdown            render stdin as Markdown (CommonMark + GFM:
                        tables, task lists, strikethrough)
  --copy                also copy stdin to the clipboard
  --auto-close SECONDS  dismiss after SECONDS (> 0)
  --width PT            panel width (> 0; default: 380)
  --height PT           panel height, title bar not included (> 0;
                        default: fits the text, within 80–600)
  --font-size PT        body font size (> 0; default: 16);
                        Markdown headings scale with it
  --hud                 borderless panel with rounded corners and no title
                        bar, for short toast-style text
  --sticky              a click outside does not dismiss the panel; its close
                        button does, and Esc or ⌘W after a click in the panel
                        (not with --hud or --auto-close)

EXIT CODES
  0   success
      also: stdin is empty, and no panel is shown
  1   stdin is not UTF-8 text
  2   usage error (stderr says why)

EXAMPLES
  printf 'Hello world' | glance --title 'Greeting'
  curl -s ... | jq -r .text | glance --title 'DeepL' --at 800 500
  claude -p '...' | glance --markdown --title 'Summary'

See: https://github.com/akira-toriyama/glance
```

## Examples

```sh
# plain text popover
printf 'Hello world' | glance --title 'Greeting'

# DeepL pipeline (assumes $DEEPL_KEY)
printf '%s' "$SELECTION" |
  curl -s -X POST 'https://api-free.deepl.com/v2/translate' \
       -H "Authorization: DeepL-Auth-Key $DEEPL_KEY" \
       --data-urlencode "text@-" -d 'target_lang=JA' |
  jq -r '.translations[0].text' |
  glance --title 'DeepL' --at "$CURSOR_X" "$CURSOR_Y"

# AI summary with markdown
echo "$LONG_TEXT" |
  claude -p 'Summarize this in 3 bullets:' |
  glance --markdown --title 'Summary' --width 480

# Auto-close after 4s
date | glance --auto-close 4 --title 'Now'
```

## Dismiss behaviors

The panel goes away when:

- You click outside, unless `--sticky` is set
- You press **Esc** or **⌘W** after a click in the panel (it has no
  keyboard focus before). With the find bar open, the first Esc closes
  that
- The standard close button (red dot) is clicked
- `--auto-close N` timer expires

## Troubleshooting

- **Panel doesn't appear**: check `./bin/glance --version` builds & runs, then
  pipe non-empty text. Empty stdin is a deliberate no-op. Text that is not
  UTF-8 is refused with a line on stderr and exit 1.
- **Panel steals focus**: shouldn't happen by design (`.nonactivatingPanel`).
  If it does, file a bug with reproduction.
- **Long code line doesn't wrap nicely**: code blocks wrap at the
  character (not word) boundary, which is intentional — code rarely has
  meaningful word boundaries. If you want no wrap, pre-format upstream.
- **Want to see what glance is doing**: set `GLANCE_DEBUG=1`
  (e.g. `… | GLANCE_DEBUG=1 glance …`) to trace argument parsing, stdin
  size, the final (clamped) panel frame, and dismissal — to stderr and
  `/tmp/glance.log`. A normal invocation sets nothing and stays quiet.
  There is no `--debug` flag.

## Development

```sh
./build.sh                 # swift build + codesign + cp to bin/
./run.sh                   # build + run a verbose demo (GLANCE_DEBUG=1; panel + /tmp/glance.log)
./run.sh --install         # deploy to ~/.local/bin (= ./install.sh, quiet)
./stop.sh                  # kill any stuck glance panels (rare)
./setup-signing-cert.sh    # one-time: persistent self-signed identity (asks for your login password once)
swift test                 # XCTest (GlanceCoreTests + GlanceAdapterMacOSTests); needs full Xcode, see below
```

- SwiftPM project, hexagonal 3-layer:
  `Sources/GlanceCore` (`GlanceCLI` / `Args`, the `log` instance
  from sill `LogKit`; Foundation only) /
  `Sources/GlanceAdapterMacOS` (`ViewerPanel`, `ViewerContent`; AppKit
  and SwiftUI live only here) /
  `Sources/GlanceApp` (`@main`: argv → stdin → NSApp lifecycle)
- Dependencies (SwiftPM, MIT / Apache-2 compatible only; a new one is
  justified in the PR that adds it):
  - [sill](https://github.com/akira-toriyama/sill) (MIT) — the app
    family's shared parts: the command line (`CLIKit`), the panel
    (`ThemeKit`), the text (`MarkdownKitUI`), the colors (`Palette` /
    `PaletteKit`, one fixed preset) and the logger (`LogKit`)
- Commit convention: the patterns in [glyph.toml](glyph.toml)
  (`glyph hook install` writes a local commit-msg hook that validates it)
- Release:
  [Releasing a family app](https://github.com/akira-toriyama/.github/blob/main/docs/app-release.md)
  is the procedure and lists what differs in glance
- Version: `build.sh` and the tap formula link it into the binary, and
  `--version` reads it from there; no source file holds it. `build.sh`
  takes it from `RELEASE_TAG`, else from `git describe`. A plain
  `swift build` links no version, and its binary prints
  `glance (development build)`

### `swift test` needs full Xcode

If `swift test` fails with `no such module 'XCTest'`, it ran on the Command
Line Tools, which have no XCTest. The family's
[Swift toolchain page](https://github.com/akira-toriyama/.github/blob/main/docs/swift-toolchain.md#no-such-module-xctest)
gives the command that runs the tests on an installed Xcode.

`swift build` and `./build.sh` work with the Command Line Tools alone.
CI (`build.yml`, a macOS runner with Xcode) runs the suite on every PR, so
a Tools-only machine still gets the full test pass there.

## License

[MIT](LICENSE) © 2026 akira-toriyama
