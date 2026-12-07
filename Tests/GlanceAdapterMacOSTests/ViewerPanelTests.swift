import AppKit
import XCTest
@testable import GlanceAdapterMacOS

@MainActor
final class ViewerPanelTests: XCTestCase {

    func testTextTallerThanThePanelLaysOutInFullAndScrolls() throws {
        let lines = (1...200).map { "line \($0)" }.joined(separator: "\n")
        let text = NSAttributedString(string: lines, attributes: [
            .font: NSFont.systemFont(ofSize: 16),
        ])
        let size = NSSize(width: 380, height: 600)
        let scroll = ViewerPanel.makeScroll(
            attributed: text, size: size, fontSize: 16, textColor: .white)
        let textView = try XCTUnwrap(scroll.documentView as? NSTextView)
        let layout = try XCTUnwrap(textView.layoutManager)
        let container = try XCTUnwrap(textView.textContainer)
        layout.ensureLayout(for: container)
        XCTAssertEqual(layout.glyphRange(for: container).length,
                       layout.numberOfGlyphs,
                       "every glyph is laid out, not the first panel-height")
        XCTAssertGreaterThan(textView.frame.height, size.height,
                             "the document view outgrows the panel, so there is a range to scroll")
    }
}
