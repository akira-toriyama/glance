import AppKit
import GlanceAdapterMacOS
import GlanceCore
import XCTest

/// Finds the window through AppKit and presses its own close button, so the
/// test holds for whatever builds the window: it names `ViewerPanel` only to
/// show it.
@MainActor
final class CloseButtonTests: XCTestCase {

    func testTheCloseButtonHandsOffToTheHost() throws {
        try assertTheCloseButtonHandsOff(sticky: false)
    }

    func testTheCloseButtonHandsOffToTheHostUnderSticky() throws {
        try assertTheCloseButtonHandsOff(sticky: true)
    }

    private func assertTheCloseButtonHandsOff(sticky: Bool) throws {
        _ = NSApplication.shared
        var args = Args()
        args.title = "close button, sticky \(sticky)"
        args.sticky = sticky
        let dismissed = expectation(description: "onDismiss is called")
        let viewer = ViewerPanel(text: "x", args: args) { dismissed.fulfill() }
        viewer.present()

        let window = try XCTUnwrap(
            NSApp.windows.first { $0.title == args.title })
        let button = try XCTUnwrap(window.standardWindowButton(.closeButton))
        button.performClick(nil)

        withExtendedLifetime(viewer) { wait(for: [dismissed], timeout: 5) }
        XCTAssertFalse(window.isVisible)
    }
}
