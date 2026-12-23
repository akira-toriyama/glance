import AppKit
import GlanceAdapterMacOS
import GlanceCore
import XCTest

/// Looks at the panel through AppKit alone, so the tests hold for whatever
/// builds the window and the text in it.
@MainActor
final class ViewerPanelTests: XCTestCase {

    // MARK: - Where the panel goes

    func testTheAnchorIsTheTopLeftOfTheWholePanel() throws {
        let screen = try XCTUnwrap(NSScreen.main).visibleFrame
        let x = screen.minX + 40, y = screen.maxY - 60
        for hud in [false, true] {
            var args = Args()
            args.hud = hud
            args.at = Anchor(x: Double(x), y: Double(y))
            let shown = try panel("one line", args)
            XCTAssertEqual(shown.window.frame.minX, x, "hud \(hud)")
            XCTAssertEqual(shown.window.frame.maxY, y, "hud \(hud): the title bar is part of the panel")
        }
    }

    // MARK: - The auto height

    func testTheAutoHeightIsTheTextAndItsMargins() throws {
        let lines = (1...10).map { "line \($0)" }.joined(separator: "\n")
        for hud in [false, true] {
            for markdown in [false, true] {
                var args = Args()
                args.hud = hud
                args.markdown = markdown
                let shown = try panel(markdown ? lines.replacingOccurrences(of: "\n", with: "\n\n") : lines, args)
                XCTAssertEqual(shown.content.height,
                               shown.textHeight + CGFloat(Defaults.textInsetY) * 2, accuracy: 1,
                               "hud \(hud), markdown \(markdown)")
            }
        }
    }

    /// v2.0.1 measured the text 10pt wider than it laid it out: a line that
    /// wraps only in the panel was not counted, and under `--hud` the last
    /// one was out of sight.
    func testALineThatJustWrapsIsInTheAutoHeight() throws {
        let width = CGFloat(Defaults.width) - CGFloat(Defaults.textInsetX) * 2
        let font = NSFont.systemFont(ofSize: Defaults.fontSize)
        func measured(_ s: String) -> CGFloat {
            (s as NSString).size(withAttributes: [.font: font]).width
        }
        var line = "one two three four five six seven "
        while measured(line + "i") <= width - 2 { line += "i" }
        XCTAssertGreaterThan(measured(line), width - 10, "wraps between the text view's 5pt paddings")

        let text = Array(repeating: line, count: 4).joined(separator: "\n")
        for hud in [false, true] {
            var args = Args()
            args.hud = hud
            let shown = try panel(text, args)
            XCTAssertGreaterThan(shown.textHeight, 8 * font.boundingRectForFont.height * 0.8,
                                 "every line wraps")
            XCTAssertLessThanOrEqual(shown.textHeight, shown.content.height, "hud \(hud)")
            XCTAssertGreaterThanOrEqual(
                shown.content.height, shown.textHeight + CGFloat(Defaults.textInsetY) * 2 - 1,
                "hud \(hud): the last line is above the bottom margin")
        }
    }

    func testTextTallerThanThePanelLaysOutInFullAndScrolls() throws {
        let lines = (1...200).map { "line \($0)" }.joined(separator: "\n")
        for markdown in [false, true] {
            var args = Args()
            args.markdown = markdown
            let shown = try panel(lines, args)
            XCTAssertEqual(shown.content.height, CGFloat(Defaults.maxHeight))
            let layout = try XCTUnwrap(shown.textView.layoutManager)
            let container = try XCTUnwrap(shown.textView.textContainer)
            XCTAssertEqual(layout.glyphRange(for: container).length, layout.numberOfGlyphs,
                           "every glyph is laid out, not the first panel-height")
            let scroll = try XCTUnwrap(shown.textView.enclosingScrollView)
            XCTAssertGreaterThan(try XCTUnwrap(scroll.documentView).frame.height,
                                 scroll.contentView.bounds.height,
                                 "the document outgrows the panel, so there is a range to scroll")
        }
    }

    // MARK: - Where a key or a click goes

    func testTheTextHasTheFocusBeforeAnyClick() throws {
        let shown = try panel("words", Args())
        XCTAssertIdentical(shown.window.firstResponder, shown.textView,
                           "the first click gives the panel key, and the arrow keys then scroll")
    }

    // MARK: - What the text looks like

    func testMarkdownIsRenderedOnlyWhenAskedFor() throws {
        let source = "**bold** and `code`"
        var args = Args()
        XCTAssertEqual(try panel(source, args).textView.string, source)
        args.markdown = true
        XCTAssertEqual(try panel(source, args).textView.string, "bold and code")
    }

    func testTheFontSizeReachesBothForms() throws {
        for markdown in [false, true] {
            var args = Args()
            args.markdown = markdown
            args.fontSize = 22
            let storage = try XCTUnwrap(try panel("words", args).textView.textStorage)
            XCTAssertEqual(storage.attribute(.font, at: 0, effectiveRange: nil) as? NSFont,
                           .systemFont(ofSize: 22), "markdown \(markdown)")
        }
    }

    // MARK: - Dismissing

    /// v2.0.1 had no find bar to close: ⌘F did nothing.
    func testEscClosesTheFindBarBeforeThePanel() throws {
        var args = Args()
        args.title = "find bar"
        args.sticky = true
        let dismissed = expectation(description: "onDismiss is called")
        var dismissals = 0
        let shown = try panel("alpha beta", args) { dismissals += 1; dismissed.fulfill() }
        shown.viewer.present()
        let scroll = try XCTUnwrap(shown.textView.enclosingScrollView)

        let commandF = try key("f", 3, .command, in: shown.window)
        XCTAssertTrue(shown.window.performKeyEquivalent(with: commandF))
        XCTAssertTrue(scroll.isFindBarVisible)

        NSApp.sendEvent(try key("\u{1b}", 53, [], in: shown.window))
        XCTAssertFalse(scroll.isFindBarVisible)
        XCTAssertIdentical(shown.window.firstResponder, shown.textView, "the arrow keys scroll again")
        RunLoop.main.run(until: Date().addingTimeInterval(0.4))
        XCTAssertEqual(dismissals, 0)
        XCTAssertTrue(shown.window.isVisible)

        NSApp.sendEvent(try key("\u{1b}", 53, [], in: shown.window))
        withExtendedLifetime(shown.viewer) { wait(for: [dismissed], timeout: 5) }
        XCTAssertFalse(shown.window.isVisible)
    }

    // MARK: - Helpers

    private struct Shown {
        let viewer: ViewerPanel
        let window: NSWindow
        let textView: NSTextView
        /// The panel without its title bar.
        @MainActor var content: NSRect { window.contentRect(forFrameRect: window.frame) }
        @MainActor var textHeight: CGFloat {
            guard let layout = textView.layoutManager, let container = textView.textContainer
            else { return 0 }
            layout.ensureLayout(for: container)
            return layout.usedRect(for: container).height
        }
    }

    /// A panel laid out and not on screen: only `present` shows it.
    private func panel(_ text: String, _ args: Args,
                       onDismiss: @escaping @MainActor () -> Void = {}) throws -> Shown {
        _ = NSApplication.shared
        let before = Set(NSApp.windows.map(ObjectIdentifier.init))
        let viewer = ViewerPanel(text: text, args: args, onDismiss: onDismiss)
        let window = try XCTUnwrap(NSApp.windows.first {
            $0 is NSPanel && !before.contains(ObjectIdentifier($0))
        })
        window.contentView?.layoutSubtreeIfNeeded()
        let textView = try XCTUnwrap(window.contentView.flatMap(textView(in:)))
        return Shown(viewer: viewer, window: window, textView: textView)
    }

    private func textView(in view: NSView) -> NSTextView? {
        if let textView = view as? NSTextView { return textView }
        return view.subviews.lazy.compactMap { self.textView(in: $0) }.first
    }

    private func key(_ characters: String, _ code: UInt16, _ modifiers: NSEvent.ModifierFlags,
                     in window: NSWindow) throws -> NSEvent {
        try XCTUnwrap(NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: modifiers,
            timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
            context: nil, characters: characters, charactersIgnoringModifiers: characters,
            isARepeat: false, keyCode: code))
    }
}
