import CLIKit
import Foundation

/// glance's command line, as the one `CLIKit.Grammar` the family's CLIs share
/// (sill `docs/clikit.md`). glance has one action, so the grammar has no
/// domains. CLIKit derives from it how argv resolves, `--help`, `--version`
/// and every usage error about a flag's shape; `Args.init(_:)` judges what the
/// values mean.
///
/// Lives in GlanceCore, not the executable, with the version, stdin and the
/// panel as parameters, so `GlanceCLITests` can dispatch any argv without a
/// panel.
public enum GlanceCLI {

    /// - Parameters:
    ///   - version: what `--version` prints after the tool's name.
    ///   - readStdin: called once, and only after every flag is judged, so a
    ///     bad flag fails before glance waits for input.
    ///   - present: shows the panel and runs until it is dismissed.
    public static func grammar(
        version: String,
        readStdin: @escaping @MainActor @Sendable () -> Data,
        present: @escaping @MainActor @Sendable (String, Args) -> Void
    ) -> CLIKit.Grammar {
        CLIKit.Grammar(
            tool: "glance", version: version,
            summary: "display stdin in a non-activating macOS popover",
            bare: "show stdin in a floating panel;\nthe source app keeps the keyboard focus",
            modifiers: modifiers,
            exitCodes: [
                CLIKit.ExitCode.ok: "also: stdin is empty, and no panel is shown",
                notUTF8: "stdin is not UTF-8 text",
            ],
            footer: """
            EXAMPLES
              printf 'Hello world' | glance --title 'Greeting'
              curl -s ... | jq -r .text | glance --title 'DeepL' --at 800 500
              claude -p '...' | glance --markdown --title 'Summary'

            See: https://github.com/akira-toriyama/glance
            """,
            run: { invocation in
                let args: Args
                do throws(ArgsError) {
                    args = try Args(invocation)
                } catch {
                    return .fail(CLIKit.ExitCode.usage, "glance: \(error.reason). See `glance --help`.")
                }
                guard let text = String(data: readStdin(), encoding: .utf8) else {
                    return .fail(notUTF8, "glance: stdin is not UTF-8 text. Convert it first: "
                        + "`… | iconv -f <encoding> -t UTF-8 | glance`.")
                }
                log.debug("stdin: \(text.count) chars; markdown=\(args.markdown) "
                    + "title=\(args.title.isEmpty ? "—" : args.title)")
                // Empty input is a silent no-op (when curl fails in a
                // pipeline, an empty panel would just be noise).
                guard !text.isEmpty else {
                    log.debug("stdin empty — silent no-op exit")
                    return .ok()
                }
                present(text, args)
                return .ok()
            })
    }

    private static let notUTF8: Int32 = 1

    /// The numbers come from `Defaults`, so help quotes the ones the panel uses.
    private static var modifiers: [CLIKit.Modifier] {
        let width = Int(Defaults.width)
        let fontSize = Int(Defaults.fontSize)
        let minHeight = Int(Defaults.minHeight)
        let maxHeight = Int(Defaults.maxHeight)
        return [
            CLIKit.Modifier("--title", .takes("TEXT"), "window title"),
            CLIKit.Modifier("--at", .takes("X", "Y"), """
                top left of the panel, in Cocoa screen coordinates
                (Y-up), moved inside the visible screen if needed
                (default: centered on the screen)
                """),
            CLIKit.Modifier("--markdown", """
                render stdin as Markdown (CommonMark + GFM:
                tables, task lists, strikethrough)
                """),
            CLIKit.Modifier("--copy", "also copy stdin to the clipboard"),
            CLIKit.Modifier("--auto-close", .takes("SECONDS"), "dismiss after SECONDS (> 0)"),
            CLIKit.Modifier("--width", .takes("PT"), "panel width (> 0; default: \(width))"),
            CLIKit.Modifier("--height", .takes("PT"), """
                panel height, title bar not included (> 0;
                default: fits the text, within \(minHeight)–\(maxHeight))
                """),
            CLIKit.Modifier("--font-size", .takes("PT"), """
                body font size (> 0; default: \(fontSize));
                Markdown headings scale with it
                """),
            CLIKit.Modifier("--hud", """
                borderless panel with rounded corners and no title
                bar, for short toast-style text
                """),
            CLIKit.Modifier("--sticky", """
                a click outside does not dismiss the panel; its close
                button does, and Esc or ⌘W after a click in the panel
                (not with --hud or --auto-close)
                """),
        ]
    }
}
