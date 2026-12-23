---
title: glance glossary
tags: [glossary, macos, cli, panel]
repo: glance
aliases: []
---

# Glossary — glance's ubiquitous language

The normative document collecting the **canonical names** of every part of
glance. **Code, documentation, commit messages, PR titles, and prompts to
Claude Code use only the names listed here.** Synonyms breed drift: pick
one name, use it everywhere.

Canonical names stay **in English**, 1:1 with code identifiers, CLI flags,
and environment variables (`ViewerPanel`, `--auto-close`, `GLANCE_DEBUG`,
…).

When a term is missing, add it to this file in the same PR that introduces
it. When renaming a term, rewrite code, docs, and this file **in one PR**.

> Entry format: **canonical name**, a 1-2 line definition, where it lives
> in config / code, and a `Don't call it:` line — the list of wrong names
> this entry replaces.

---

## Where glance sits

glance is **the pipeline's "result display end"**: trigger → wand → shell
action → glance. The chain is drawn once, in
[README § Pipeline](../README.md#pipeline).

The diagram below is the structure inside the glance process (3 layers +
lifecycle / dismiss paths).

```mermaid
flowchart TB
  subgraph CORE["GlanceCore — pure logic"]
    ARGS["GlanceCLI (sill CLIKit grammar) / Args"]
    DEFAULTS["Defaults"]
    GEOM["PanelGeometry (height / anchor → frame / clamp)"]
    LOG["log (sill LogKit: line / debug)"]
    VERSION["GlanceVersion"]
  end
  subgraph ADAPTER["GlanceAdapterMacOS — AppKit and SwiftUI only here"]
    PANEL["ViewerPanel (sill window shell)"]
    CONTENT["ViewerContent (sill MarkdownKitUI in a ScrollView)"]
    MON["sill ShellDismissMonitor (click-outside / Esc / ⌘W / X)"]
    TIMER["--auto-close timer"]
  end
  subgraph APP["GlanceApp — @main"]
    MAIN["argv → stdin → NSApp.run → present"]
  end
  MAIN --> ARGS
  ARGS --> DEFAULTS
  ARGS --> VERSION
  MAIN --> PANEL
  PANEL --> DEFAULTS
  PANEL --> GEOM
  PANEL --> CONTENT
  PANEL --> MON
  PANEL --> TIMER
  MON -->|dismiss| PANEL
  TIMER -->|dismiss| PANEL
```

---

## Layers / modules

### GlanceCore
The **pure-logic layer**. `GlanceCLI` / `Args` / `Defaults` /
`PanelGeometry` / `GlanceVersion` / the `log` instance (sill `LogKit`) live here. Foundation only — no AppKit. The unit-testable range under
XCTest.
- Location: [`Sources/GlanceCore/`](../Sources/GlanceCore/)
- **Don't call it:** parser module, domain layer

### GlanceAdapterMacOS
The **AppKit and SwiftUI layer** — the only target that imports either:
`ViewerPanel` (builds, places, fades and dismisses sill's window shell) and
`ViewerContent` (what the shell shows).
- Location: [`Sources/GlanceAdapterMacOS/`](../Sources/GlanceAdapterMacOS/)
- **Don't call it:** ui module, view layer

### GlanceApp
The `@main` entry. Owns only the lifecycle: parse argv → read stdin →
`ViewerPanel.present` → `NSApp.run()` → `onDismiss` → `NSApp.terminate`.
- Location: [`Sources/GlanceApp/`](../Sources/GlanceApp/)
- **Don't call it:** main module, entry

---

## UI / display

### ViewerPanel
glance's **sole UI surface**: sill's window shell (`makeWindowShell`), a
panel that **never steals the source app's focus** (toolbar-like UX
preserving the source app's focus).
- Code: [`Sources/GlanceAdapterMacOS/ViewerPanel.swift`](../Sources/GlanceAdapterMacOS/ViewerPanel.swift)
- **Don't call it:** modal, popup, window, dialog, viewer window

### non-activating panel
The root of `ViewerPanel`'s behavior — the canonical name for **never
stealing focus**. Achieved by the combination of the `.nonactivatingPanel`
style mask + `becomesKeyOnlyIfNeeded` + `orderFrontRegardless()` (never
`makeKey()`).
- **Don't call it:** floating window, tool window, hud

### markdown rendering
The display processing under `--markdown`, done by sill's `MarkdownView`;
text without the flag goes through its `PlainTextView`. A code block is one
mono font in `foreground`, with no syntax highlighting; its fence language
shows only as a label in the top-right corner of the block.
- Code: [`Sources/GlanceAdapterMacOS/ViewerContent.swift`](../Sources/GlanceAdapterMacOS/ViewerContent.swift)
- **Don't call it:** rich text, html render, `NSAttributedString(markdown:)`

### dismiss paths
The **4 paths** by which the panel closes:
(1) a click outside the panel /
(2) Esc / ⌘W while the panel is transiently key (an open find bar takes the
first Esc) /
(3) the `--auto-close N` N-second timer /
(4) the standard panel close button.
`--sticky` disables (1)(3); `--hud` is borderless and lacks (4).
- **Don't call it:** close routes, exit paths (confusable with the whole
  pipeline's exit)

---

## CLI / I/O

### GlanceCLI
glance's command line as one table: a sill `CLIKit.Grammar` **without
domains**, because glance has one action. The flags, `--help`, `--version`
and the usage errors come from it. What a value means is judged by
`Args.init(_:)`, not by the table.
- Code: [`Sources/GlanceCore/GlanceCLI.swift`](../Sources/GlanceCore/GlanceCLI.swift)
- **Don't call it:** argument parser, options, HelpText

### stdin pipeline
glance's **only input path**. HTTP calls etc. are the **upstream's job**;
glance just displays the received string. Empty stdin is a **no-op** (quiet
exit 0, never an empty panel). Stdin that is not UTF-8 is an error: one line
on stderr and exit 1.
- **Don't call it:** input, source, data feed

### `--auto-close`
The CLI flag auto-dismissing the panel after `<seconds>`. Unset = no
timer; the value must be > 0 (0 or a negative is a usage error,
exit 2 — there is no "0 = off" spelling).
- **Don't call it:** ttl, timeout, auto-dismiss

### `--at <x> <y>`
The flag placing the top left of the whole panel, title bar included, in
**Cocoa coordinates**
(Y-up, across all screens; either may be negative). Directly consistent
with the coordinates the trigger passes (a chord hotkey, text-selection
watching, …) — the same shape as the wand `tome --open --at` contract.
Parsed into one `Anchor(x:y:)` value, so half an anchor cannot exist.
- Code: [`Sources/GlanceCore/Args.swift`](../Sources/GlanceCore/Args.swift) (`Anchor`)
- **Don't call it:** position, location, coords, atX / atY

### `--copy`
The CLI flag that pbcopies the body **alongside** displaying it. Display
is the lead role, so the clipboard write happens after the panel shows.
For the paste-the-translation-later flow.
- Code: [`Sources/GlanceApp/Main.swift`](../Sources/GlanceApp/Main.swift) / `ViewerPanel.present(copy:)`
- **Don't call it:** clipboard mode, pbcopy flag

### `--font-size <pt>`
The base body font size (default 16pt). Markdown headings are specified as
multipliers, so the whole hierarchy scales while keeping its relative
steps.
- **Don't call it:** text size, scale

### `--hud`
Borderless HUD mode. Drops the title bar / close button / resize for a
rounded "notification-like" rectangle. For short toasts. Mutually
exclusive with `--sticky`.
- Code: [`Sources/GlanceAdapterMacOS/ViewerPanel.swift`](../Sources/GlanceAdapterMacOS/ViewerPanel.swift) (the `.borderless` style mask)
- **Don't call it:** toast, notification, banner

### `--sticky`
The strict "clicking outside the panel does not close it" mode. The
**title bar's X button** is the primary dismiss path; click-outside and
`--auto-close` are disabled. Esc / ⌘W remain as the safety valve so a
mis-press can never wedge you. For long-lived references. Mutually
exclusive with `--hud` (no X button) / `--auto-close` (contradictory):
together they are a usage error, exit 2.
- Code: [`Sources/GlanceCore/Args.swift`](../Sources/GlanceCore/Args.swift) (`Args.init(_:)`)
- **Don't call it:** pinned, persistent panel, modal

### one-shot CLI
glance's lifecycle contract. **1 process = 1 panel**; after stdin is read,
`NSApp.run()` → user dismiss → `NSApp.terminate(nil)` → process exit. No
residency / no multiple panels.
- **Don't call it:** daemon, server, persistent process

---

## Debugging / logging

### `GLANCE_DEBUG`
**The only verbose trigger.** Setting the environment variable to `1`
enables the `/tmp/glance.log` trace + the stderr mirror. **There is no
`--debug` flag** (unified with the facet / chord / wand / perch family).
- **Don't call it:** --debug, --verbose

### `/tmp/glance.log`
The verbose-trace sink under `GLANCE_DEBUG=1` (args / stdin size / panel
frame / dismiss, …). **Silent** in normal operation ("no result shows" →
suspect the upstream pipeline).
- **Don't call it:** debug log, trace file

### `log.line` / `log.debug`
The 2 methods of the `log` instance in `GlanceCore` — sill `LogKit`'s
`Log(app: "glance")`, the family shape lifted once (facet / wand / perch /
chord / halo carry the same). `log.line` is always ON; `log.debug` is
gated by `GLANCE_DEBUG`. glance has no Log.swift of its own.
- **Don't call it:** Log.line / Log.debug (the old static enum), info / verbose log

---

## Entry addition rules

- One canonical name per concept. When several names circulate, this file
  picks the winner and the losers line up on the `Don't call it:` row.
- Canonical names are written **in English**, keeping the exact spelling
  of CLI flags (`--auto-close`, `--at`, `--markdown`).
- Definitions stay within **1-2 sentences**. Behavioral detail links to
  the config sections or source files — never re-explained here.
- Check for collisions with the vocabulary of pipeline-partner repos
  (wand, …). On a collision, either **glance takes a different name** or
  the split is made explicit on the `Don't call it:` row.
- **Never let it detach from the code.** A PR adding / renaming / removing
  a CLI flag, module name, or environment variable updates the matching
  entry **in the same PR** (a new concept-bearing flag adds an entry; a
  rename swaps the canonical name and moves the old one to
  `Don't call it:`; a removal deletes the entry). Code leads; a glossary
  lagging behind is treated as drift.
