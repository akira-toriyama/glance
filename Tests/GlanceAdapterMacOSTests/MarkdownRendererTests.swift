import AppKit
import XCTest
@testable import GlanceAdapterMacOS

/// MarkdownRenderer's minimal behavior contract. The visual side relies on
/// manual checks, but AST → attribute-mapping regressions are pinned in XCTest.
@MainActor
final class MarkdownRendererTests: XCTestCase {

    /// The tests' shared Style. Values are deliberately independent of the
    /// ViewerPanel defaults / sill presets so a production color change cannot
    /// break the tests. Each role gets a distinct color for identification
    /// (the link=primary / blockquote=tertiary asserts can catch role mix-ups).
    private static let testStyle = MarkdownRenderer.Style(
        baseFontSize: 14,
        bodyLineSpacing: 2,
        foreground: NSColor(white: 0.95, alpha: 1),
        tertiary: NSColor(white: 0.50, alpha: 1),
        primary: NSColor(srgbRed: 0.60, green: 0.40, blue: 0.90, alpha: 1),
        border: NSColor(white: 1, alpha: 0.10),
        inlineCodeBackground: NSColor(white: 1, alpha: 0.2),
        codeBlockBackground:  NSColor(white: 1, alpha: 0.15),
        tableHeaderBackground: NSColor(white: 1, alpha: 0.15),
        tableOuterBorder: NSColor(white: 1, alpha: 0.28),
        blockquoteBar: NSColor(white: 0.55, alpha: 1),
        headingUnderline: NSColor(white: 1, alpha: 0.18),
        codeBlockIndent: 8,
        blockquoteIndent: 12,
        codeBlockParagraphSpacing: 4)

    private func render(_ text: String) -> NSAttributedString {
        MarkdownRenderer(style: Self.testStyle).render(text)
    }

    func testPlainParagraphPreservesText() {
        let out = render("hello world")
        XCTAssertTrue(out.string.contains("hello world"))
    }

    func testHeadingUsesBoldFont() {
        let out = render("# Title")
        XCTAssertTrue(out.string.contains("Title"))
        let f = out.attribute(.font, at: 0, effectiveRange: nil) as? NSFont
        XCTAssertNotNil(f)
        XCTAssertTrue(f!.fontDescriptor.symbolicTraits.contains(.bold))
    }

    func testStrongRunIsBold() {
        let out = render("**bold**")
        XCTAssertTrue(out.string.contains("bold"))
        let nsString = out.string as NSString
        let r = nsString.range(of: "bold")
        let f = out.attribute(.font, at: r.location, effectiveRange: nil) as? NSFont
        XCTAssertNotNil(f)
        XCTAssertTrue(f!.fontDescriptor.symbolicTraits.contains(.bold))
    }

    func testInlineCodeIsMonospace() {
        let out = render("text `code` more")
        let nsString = out.string as NSString
        let r = nsString.range(of: "code")
        let f = out.attribute(.font, at: r.location, effectiveRange: nil) as? NSFont
        XCTAssertNotNil(f)
        XCTAssertTrue(f!.fontDescriptor.symbolicTraits.contains(.monoSpace))
    }

    func testTaskListUsesCheckboxGlyphs() {
        let out = render("""
        - [x] done
        - [ ] todo
        """)
        XCTAssertTrue(out.string.contains("☑"),
                      "checked task should render as ☑")
        XCTAssertTrue(out.string.contains("☐"),
                      "unchecked task should render as ☐")
    }

    func testStrikethroughAppliesStrikethroughStyle() {
        let out = render("~~deleted~~")
        let nsString = out.string as NSString
        let r = nsString.range(of: "deleted")
        XCTAssertGreaterThan(r.length, 0, "strike text should appear in output")
        let style = out.attribute(.strikethroughStyle,
                                  at: r.location, effectiveRange: nil) as? Int
        XCTAssertEqual(style, NSUnderlineStyle.single.rawValue)
    }

    func testTableContainsAllCellValues() {
        let out = render("""
        | A | B |
        |---|---|
        | foo | bar |
        | baz | qux |
        """)
        for cell in ["A", "B", "foo", "bar", "baz", "qux"] {
            XCTAssertTrue(out.string.contains(cell),
                          "table output missing cell: \(cell)")
        }
    }

    func testCodeBlockBodyHasMonospaceFont() {
        let out = render("```\nlet x = 1\n```")
        let nsString = out.string as NSString
        let r = nsString.range(of: "let x = 1")
        XCTAssertGreaterThan(r.length, 0)
        let f = out.attribute(.font, at: r.location, effectiveRange: nil) as? NSFont
        XCTAssertNotNil(f)
        XCTAssertTrue(f!.fontDescriptor.symbolicTraits.contains(.monoSpace))
    }

    func testCodeBlockWithLanguageHasLabel() {
        let out = render("```swift\nlet x = 1\n```")
        XCTAssertTrue(out.string.contains("swift"),
                      "language label 'swift' should appear in code block")
        XCTAssertTrue(out.string.contains("let x = 1"))
    }

    func testCodeBlockWithLanguageIsOneFontInForeground() {
        // The fence language feeds the label only: the body is one mono
        // font in `foreground`, with no per-token runs.
        let code = "let x = \"s\" // note"
        let out = render("```swift\n\(code)\n```")
        let body = (out.string as NSString).range(of: code)
        XCTAssertEqual(body.length, (code as NSString).length)
        var colorRun = NSRange()
        let fg = out.attribute(.foregroundColor, at: body.location,
                               longestEffectiveRange: &colorRun,
                               in: body) as? NSColor
        XCTAssertEqual(fg, Self.testStyle.foreground)
        XCTAssertEqual(colorRun, body)
        var fontRun = NSRange()
        let font = out.attribute(.font, at: body.location,
                                 longestEffectiveRange: &fontRun,
                                 in: body) as? NSFont
        XCTAssertEqual(font, NSFont.monospacedSystemFont(
            ofSize: Self.testStyle.baseFontSize, weight: .regular))
        XCTAssertEqual(fontRun, body)
    }

    func testCodeBlockWithoutLanguageHasNoLabel() {
        // No language → no label paragraph: the output is the code alone.
        let out = render("```\nplain code\n```")
        XCTAssertEqual(out.string, "plain code\n")
    }

    func testLinkRunHasURLAttribute() {
        let out = render("[Apple](https://apple.com)")
        let nsString = out.string as NSString
        let r = nsString.range(of: "Apple")
        let url = out.attribute(.link, at: r.location, effectiveRange: nil) as? URL
        XCTAssertEqual(url?.absoluteString, "https://apple.com")
    }

    func testLinkRunHasPrimaryForeground() {
        // Links use sill's `primary` role color (full authorship).
        let out = render("[link](https://x.com)")
        let nsString = out.string as NSString
        let r = nsString.range(of: "link")
        let fg = out.attribute(.foregroundColor,
                               at: r.location, effectiveRange: nil) as? NSColor
        XCTAssertEqual(fg, Self.testStyle.primary)
    }

    func testLinkRunHasSingleUnderline() {
        let out = render("[link](https://x.com)")
        let nsString = out.string as NSString
        let r = nsString.range(of: "link")
        let style = out.attribute(.underlineStyle,
                                  at: r.location, effectiveRange: nil) as? Int
        XCTAssertEqual(style, NSUnderlineStyle.single.rawValue)
    }

    func testHeadingLevelDrivesFontSize() {
        // h1's font size should exceed h3's. Exact values depend on the
        // scales array; the ordering is what the test pins.
        let h1Out = render("# size")
        let h3Out = render("### size")
        let h1NSStr = h1Out.string as NSString
        let h3NSStr = h3Out.string as NSString
        let h1R = h1NSStr.range(of: "size")
        let h3R = h3NSStr.range(of: "size")
        let h1f = h1Out.attribute(.font, at: h1R.location,
                                  effectiveRange: nil) as? NSFont
        let h3f = h3Out.attribute(.font, at: h3R.location,
                                  effectiveRange: nil) as? NSFont
        XCTAssertNotNil(h1f)
        XCTAssertNotNil(h3f)
        XCTAssertGreaterThan(h1f!.pointSize, h3f!.pointSize)
    }

    func testUnorderedListUsesBulletGlyph() {
        let out = render("- one\n- two")
        XCTAssertTrue(out.string.contains("•"),
                      "unordered list should use • bullet")
    }

    func testOrderedListNumbers() {
        let out = render("1. one\n2. two")
        XCTAssertTrue(out.string.contains("1."))
        XCTAssertTrue(out.string.contains("2."))
    }

    func testEmptyInputProducesEmptyOutput() {
        let out = render("")
        XCTAssertEqual(out.length, 0)
    }

    func testParagraphsConcatenateWithNewline() {
        let out = render("first\n\nsecond")
        XCTAssertTrue(out.string.contains("first"))
        XCTAssertTrue(out.string.contains("second"))
        XCTAssertTrue(out.string.contains("\n"))
    }

    func testBlockQuoteUsesTertiaryColor() {
        // Blockquote bodies draw in sill `tertiary` (foreground@0.55). Was
        // secondaryLabelColor, then muted — but mocha's muted misses AA on
        // #1E1E2E, so it moved to the readable tertiary (adversarial-review
        // finding).
        let out = render("> quoted")
        let nsString = out.string as NSString
        let r = nsString.range(of: "quoted")
        let fg = out.attribute(.foregroundColor,
                               at: r.location, effectiveRange: nil) as? NSColor
        XCTAssertEqual(fg, Self.testStyle.tertiary)
    }

    func testThematicBreakRendersHorizontalRule() {
        let out = render("before\n\n---\n\nafter")
        XCTAssertTrue(out.string.contains("─"),
                      "thematic break should produce ─ glyph row")
    }
}
