# CLAUDE.md

Structure, constraints, and house style for Claude / agents working in this
repository. The human README is [README.md](README.md) (English-only — the
fleet [doc-consistency-policy](https://github.com/akira-toriyama/.github/blob/main/docs/doc-consistency-policy.md)).

## Vocabulary

Names across UI / config / code follow [`docs/glossary.md`](docs/glossary.md)
— use only the canonical names (`ViewerPanel`, `non-activating panel`,
`dismiss paths`, `stdin pipeline`, `--auto-close`, `GLANCE_DEBUG`,
`one-shot CLI`, …), never the `Don't call it:` synonyms. Term additions and
renames land in this file **in the same PR** as the code change.

## What this is

**glance** is a one-shot CLI that shows the string received on stdin in a
**non-activating macOS NSPanel** — the "result display end" of a pipeline.

```
some-cmd | glance --title "Result" --at 800 500
```

The design core is "**never steal focus**". With the `.nonactivatingPanel`
style mask + `becomesKeyOnlyIfNeeded`, you keep typing in the original app
while looking at the panel (toolbar-like UX preserving the source app's
focus).

The intended chain (the canonical diagram is README § Pipeline; the
glossary and docs/pipeline.md link there):

```
trigger (detection) → wand (action choice via menu) → shell action (curl/jq …) → glance (display)
```

## Architecture (SwiftPM 3-layer)

The same hexagonal split as `facet` / `chord` / `perch`:

```
Sources/
  GlanceCore/             pure logic: the argv parser (Args / parseArgs /
                          errors), Defaults + HelpText, PanelGeometry
                          (auto-height clamp / anchor → frame / screen
                          clamp), GlanceVersion, the `log` instance (sill
                          LogKit). Foundation only — no AppKit.
                          Unit-testable under XCTest.
  GlanceAdapterMacOS/     ViewerPanel: creates the NSPanel / mounts the
                          NSTextView / dismisses via NSEvent monitors
                          (click-outside, Esc). MarkdownRenderer (the
                          swift-markdown → NSAttributedString visitor)
                          and GlanceLayoutManager (inline-code pills).
                          AppKit lives only here.
  GlanceApp/              @main: parse argv → read stdin → boot NSApp →
                          ViewerPanel.present. Lifecycle.
Tests/GlanceCoreTests/    ArgsTests / HelpTextTests / PanelGeometryTests.
Tests/GlanceAdapterMacOSTests/
                          MarkdownRendererTests: AST → attributed-string
                          contracts. ViewerPanelTests: text taller than
                          the panel lays out in full.
```

## Build / Run

Builds are SwiftPM (`swift build -c release`). `build.sh` wraps it: places
`bin/glance` + codesigns.

| script | Purpose |
|---|---|
| `./build.sh` | swift build → cp to `bin/glance` → codesign (persistent / ad-hoc) |
| `./run.sh` (bare) / `--demo` | build + verbose demo (`GLANCE_DEBUG=1`; panel + stderr + `/tmp/glance.log`). The analogue of other apps' `./run.sh` (launch) |
| `./run.sh --install` / `-i` | delegates to `install.sh` (place into `~/.local/bin/glance`, quiet). The analogue of other apps' brew install |
| `./stop.sh` | For a stuck panel: stop every running glance. Normally user dismiss self-terminates |
| `./install.sh` | build → place into `~/.local/bin/glance` |
| `./setup-signing-cert.sh` | create the persistent self-signed identity (`glance-dev`) and let `codesign` use its key; asks for the login password once, on a terminal, only when the key still needs it |
| `./scripts/build-icon.sh` | generate `AppIcon.icns` from an SF Symbol (`text.viewfinder` / amber) |

`setup-signing-cert.sh` widens the key's partition list to
`apple-tool:,apple:,codesign:` only when the key lacks `apple:`, asking for
the login password on the terminal. `security import -A` leaves it at
`apple-tool:`, which keeps `codesign` out (`errSecInternalComponent` over
ssh, a SecurityAgent dialog in a GUI session, an unattended rebuild hanging
there). A usable key is a silent exit 0; a key that needs the list exits 1
with a message when stdin or stderr is not a terminal — the family contract
for unattended callers (capsule's `verify.sh`, the tap formulas), of which
glance has none today (no capsule profile; the tap's `glance.rb` does not
call it). It uses `/usr/bin/openssl` (LibreSSL) without `-legacy`, so it
does not depend on Homebrew's openssl. Read the list back with
`security dump-keychain -a` with the keychain unlocked (a locked one shows
no `partition_id` entry). Measured in a Tart VM (macOS 26.5, 2026-11-08);
on this Mac the facet / halo / perch / wand keys already carry `apple:`.

Production placement is also `~/.local/bin/glance` (not a daemon, so no
LaunchAgent), or Homebrew via `akira-toriyama/tap/glance` (the formula
builds the release tag's tarball with plain `swift build`; `update-tap.yml`
bumps it).

`swift test` needs the full Xcode (XCTest is not in the Command Line
Tools); `swift build` / `./build.sh` do not. On a Tools-only machine,
verify with `swift build` + binary probes and read the test result off CI.

## Architecture (constraints)

- **macOS 26+ (Tahoe+)** — because sill's `Palette` / `PaletteKit` carry a
  macOS 26 floor (t-tbar). `.nonactivatingPanel` + the `swift-markdown`
  rendering also run inside this floor.
- **One-shot CLI**: finish reading stdin → NSApp.run() → user dismiss →
  ViewerPanel's `onDismiss` → NSApp.terminate(nil) in GlanceApp → process
  exit. The adapter closes its panel and never terminates NSApp itself.
- **Never steal focus**: the `.nonactivatingPanel` style mask,
  `becomesKeyOnlyIfNeeded`, and `orderFrontRegardless()` to order front
  (never makeKey).
- **Dismiss paths**: (1) a click outside the panel (global mouse monitor),
  (2) Esc / ⌘W (a local key monitor while the panel is transiently key),
  (3) the `--auto-close N` timer, (4) the standard panel close button.
  `--sticky` disables (1)(3), promoting the X button + Esc/⌘W;
  `--hud` is borderless and lacks (4).
- **Markdown rendering**: a hand-rolled visitor (`MarkdownRenderer`'s
  `MarkupVisitor`) lowers the `swift-markdown` AST to `NSAttributedString`
  (hand-rolled rather than the stock API, for tables / task lists /
  strikethrough). A code block is one mono font in `foreground`, with no
  syntax highlighting; its fence language shows only as a label in the
  top-right corner of the block. Colors ride the sill roles (`foreground` /
  `tertiary` / `primary` / `border`) for dark-mode tracking (never
  `labelColor`).
- **The binary runs alone**: `install.sh`, the tap formula and the release
  asset each place the `glance` binary and nothing else, so glance reads
  no file from beside it at run time. A SwiftPM dependency that carries
  resources builds a `.bundle`, and the dependency's generated accessor
  looks for that bundle next to the binary. When the bundle is absent, the
  process traps: v1.0.0 exited 133 on every input that shows a panel,
  because Highlightr's bundle was absent (measured 2026-12-07). build.yml's
  "Binary alone shows a panel" step runs the binary from an empty directory
  with `.build` moved away.
- **Empty stdin is a no-op**: never show an empty panel when the pipeline
  upstream produced nothing (= quiet exit 0).
- **No network calls**: HTTP is the pipeline upstream's job; glance only
  displays.

### Settled scope (do not re-propose)

- **Multiple panels**: 1 process = 1 panel. A multi-panel UI is a different
  tool.
- **Editing**: display only. stdin is the source of truth; glance is a
  read-only viewer.
- **Interaction**: a link click is acceptable; anything beyond belongs in a
  Raycast extension or similar.
- **Syntax highlighting**: code blocks have no syntax highlighting until
  the user asks for it (user decision 2026-12-07; the two candidate ways to
  add it are recorded in furrow t-ma6k).

## CLI surface

The flag reference is `glance --help`, rendered by `HelpText.render` in
GlanceCore from `Defaults` (panel width / body font size / auto-height
clamp / title-bar slack / text inset live there and nowhere else).
README § CLI is that output pasted verbatim; build.yml diffs the two, so a
help change is a README change in the same PR. This file carries no
third copy — only the rules the text cannot show:

`--sticky` is mutually exclusive with `--hud` (no X button) and
`--auto-close` (contradictory); combining makes `parseArgs` throw
`invalidCombination`, exit 2. The sized options (`--auto-close` /
`--width` / `--height` / `--font-size`) reject 0 and negatives
(`nonPositive`, exit 2) — there is no "0 = off" spelling; omit the flag.
`parseArgs` is `throws(ArgsParseError)`; every case carries its stderr
line in `message`.

**atelier Phase 3 (the family CLI-grammar unification): glance is OUT.** As
data-processing (stdin→panel one-shot; 0 domains / 1 verb) it is outside
the yabai-style domain-verb grammar, and it **already conforms** to the
cross-cutting sub-conventions — no further migration:

- canonical-only — the only short aliases are the family carve-outs `-h` /
  `-V` (no other bare-flag aliases). `--at <x> <y>` is already
  space-separated.
- unknown flags are loud: `ArgsParseError.unknownFlag` → stderr + **exit 2**
  (no silent fallback).
- **The defended exception**: empty stdin is a **silent exit 0** (never an
  empty panel when the upstream returns nothing = the Unix filter tail;
  the guard in `Main.swift`).

Canon: [cli-grammar.md](https://github.com/akira-toriyama/atelier/blob/main/docs/cli-grammar.md).

## Debugging

| Log sink | Condition |
|---|---|
| stderr | parse errors / launch failures, or the `GLANCE_DEBUG=1` debug mirror |
| `/tmp/glance.log` | the verbose trace under `GLANCE_DEBUG=1` (args / stdin size / panel frame / dismiss) |
| (none) | silent in normal operation. "No result shows" → suspect the upstream pipeline |

Fast paths for investigation:

- `printf 'x' | glance --title test` for the minimal display check
  (prepend `GLANCE_DEBUG=1` for the trace:
  `printf 'x' | GLANCE_DEBUG=1 glance --title test`)
- `./run.sh` (bare) / `--demo` launch with `GLANCE_DEBUG=1` (stderr +
  /tmp/glance.log)
- For upstream problems, `... | tee /tmp/glance-in.txt | glance ...` lets
  you inspect the input

**The only verbose trigger is the `GLANCE_DEBUG` environment variable**
(there is no `--debug` flag — unified with the facet/chord/wand/perch
family). A normal pipe launch never sets it and stays quiet. The logger
is sill's `LogKit` (`Log(app: "glance")`, the `log` instance in
`GlanceCore`; always-on `log.line` + gated `log.debug`) — glance carries
no Log.swift of its own.

## Conventions

- **Commits**: gitmoji-driven — `<:gitmoji:>[(<scope>)][!] <subject>`. The
  leading `:code:` IS the type (the Conventional `<type>` word is retired;
  legacy `<type>(scope):` tokens are accept-and-ignored by the lint, so old
  history passes). The machine canon is `glyph rules`; install the local
  hook with `glyph hook install`
- **PRs**: titles use the same format (`commit-lint.yml` checks).
- **Comments**: write the WHY. The WHAT is told by identifiers. No stacked
  docstrings.
- **Dependencies**: additions via SwiftPM are fine; licenses limited to
  MIT / Apache-2 compatible. Justify `Package.swift` additions in the PR
  description (e.g. "swift-markdown: for GFM tables / task lists /
  strikethrough"). Mind build time and binary size.

## CI (.github/workflows)

| File | Role |
|---|---|
| `build.yml` | on PR: `./build.sh` + `swift test` + a `--version` sanity check + README § CLI ≡ `--help` diff + a panel shown by the binary alone, on a macos runner |
| `shellcheck.yml` | lint the shell scripts |
| `commit-lint.yml` | commit / PR titles follow the convention (delegated to the reusable) |
| `glossary.yml` | build the glossary SPA from `docs/glossary.md` and deploy to GitHub Pages (PRs build only) |
| `taplo.yml` | TOML lint over `**/*.toml` (delegated to the reusable) |
| `release.yml` | delegates to glyph's reusable (binary mode) — semver/notes derived from gitmoji, rolling draft upserted. Its `version-sync` job fails when `GlanceVersion.current` (`Sources/GlanceCore/Version.swift`) ≠ the draft's tag: the PR that moves the verdict bumps the constant (glyph never rewrites source; the tap formula's `brew test` asserts `--version`) |
| `update-tap.yml` | auto-bump `akira-toriyama/homebrew-tap` after a release publishes |

The other five (`actionlint.yml` / `repo-policy.yml` / `task-status.yml` /
`version-preview.yml` / `zizmor.yml`), plus `commit-lint.yml` and
`taplo.yml` above, are fleet-synced canonicals: never edit the per-repo
copy — change the source in `akira-toriyama/.github` and let fleet-sync
propagate it.

`update-tap.yml` needs `HOMEBREW_TAP_DEPLOY_KEY` (the private half of the
tap's write deploy key; fleet-sync fans it out — t-6bhz). With neither it nor
the deprecated `HOMEBREW_TAP_TOKEN` set, the run fails loudly with the
remediation — there is no silent skip.

## References (house-style sources)

glance's style deliberately aligns with:

- [facet](https://github.com/akira-toriyama/facet) — workspace + window manager
- [chord](https://github.com/akira-toriyama/chord) — hotkey daemon
- [perch](https://github.com/akira-toriyama/perch) — keyboard-driven UI navigator
- [wand](https://github.com/akira-toriyama/wand) — gesture + launcher

Shared: the SwiftPM 3-layer split / English-only docs (the fleet
doc-consistency policy) / `run.sh` `stop.sh` / `scripts/build-icon.sh` /
SF Symbol icons / `--help` `--version` CLI / the commit-msg hook /
multi-workflow CI / the Homebrew tap kept out-of-repo.

Integration partners (from glance's viewpoint):

- The trigger (a chord hotkey, text-selection watching, …) — streams the
  selected text into the pipeline as `$SELECTION`.
- [wand](https://github.com/akira-toriyama/wand) — `wand tome --open` shows
  the action-choice UI; the clicked item's action-cmd calls glance at the
  pipeline's tail.

## Shared libraries (atelier)

This app rides the swift app family's shared libraries (plan:
[atelier](https://github.com/akira-toriyama/atelier)). A responsibility a
shared lib owns is **extended on the library side, never reimplemented**
(the north star: never again say "imitate facet's theme"). The exact
module → target wiring: [Package.swift](Package.swift) is the truth.

- **[sill](https://github.com/akira-toriyama/sill)** — the shared theming
  foundation; design →
  [`docs/DESIGN.md`](https://github.com/akira-toriyama/sill/blob/main/docs/DESIGN.md).
  glance uses: `Palette` / `PaletteKit` (theming) and `LogKit` (the
  `/tmp/glance.log` + `GLANCE_DEBUG` logger, from `GlanceCore`).
- **[swift-toml-edit](https://github.com/akira-toriyama/swift-toml-edit)**
  (the family's only TOML implementation) is **unused** in glance (a
  data-processing app with no config.toml).

## Roadmap board (GitHub Projects)

Issue operations (the aggregate Project "roadmap" #5, Inbox default /
Status flow / `Closes #N`) are family-wide policy. Canon →
https://github.com/akira-toriyama/atelier/blob/main/docs/roadmap-board.md
