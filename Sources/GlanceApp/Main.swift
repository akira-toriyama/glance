import AppKit
import CLIKit
import Foundation
import GlanceAdapterMacOS
import GlanceCore

/// `@main enum`, not a top-level main.swift: an executable target with
/// top-level code cannot be `@testable import`ed. Same pattern as facet /
/// chord / perch.
@main
enum GlanceApp {
    @MainActor
    static func main() {
        let grammar = GlanceCLI.grammar(
            readStdin: { FileHandle.standardInput.readDataToEndOfFile() },
            present: runViewer)
        if let outcome = CLIKit.dispatch(Array(CommandLine.arguments.dropFirst()), grammar) {
            CLIKit.finish(outcome)
        }
    }

    /// Returns only if AppKit's run loop does: `terminate` exits the process.
    /// `.accessory`: a transient popover gets no Dock icon and no menu bar.
    @MainActor
    static func runViewer(text: String, args: Args) {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        let viewer = ViewerPanel(text: text, args: args) {
            // One-shot: the panel is gone, so is the process. The adapter
            // only closes its panel; the lifecycle stays here.
            app.terminate(nil)
        }
        viewer.present()
        log.debug("panel presented — entering run loop")
        app.run()
    }
}
