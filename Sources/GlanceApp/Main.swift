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
            version: version,
            readStdin: { FileHandle.standardInput.readDataToEndOfFile() },
            present: runViewer)
        if let outcome = CLIKit.dispatch(Array(CommandLine.arguments.dropFirst()), grammar) {
            CLIKit.finish(outcome)
        }
    }

    /// The version that build.sh and the Homebrew formula link into the
    /// binary, as a plist in `__TEXT,__info_plist`. glance has no bundle, so
    /// `Bundle.main` reads that plist. A plain `swift build` links no plist, so
    /// its binary says it is a development build instead of a stale number.
    static var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
            ?? "(development build)"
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
