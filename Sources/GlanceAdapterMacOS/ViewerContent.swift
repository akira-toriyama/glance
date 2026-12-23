import AppKit
import GlanceCore
import MarkdownKitUI
import PaletteKit
import SwiftUI

/// The text and the margins around it. ViewerPanel measures this same view
/// for the auto height, so a line cannot wrap in the panel and not in the
/// measurement.
struct ViewerText: View {
    let text: String
    let markdown: Bool
    let fontSize: CGFloat
    let palette: ResolvedPalette

    var body: some View {
        let style = MarkdownStyle(baseFontSize: fontSize)
        Group {
            if markdown {
                MarkdownView(palette: palette, source: text, style: style)
            } else {
                PlainTextView(palette: palette, text: text, style: style)
            }
        }
        .padding(.horizontal, Defaults.textInsetX)
        .padding(.vertical, Defaults.textInsetY)
    }
}

/// Everything inside the panel: the text, scrolling once it is taller than
/// the panel. `--hud` has no window background, so this draws the panel's
/// rounded shape.
struct ViewerContent: View {
    let text: ViewerText
    let background: NSColor
    let hud: Bool

    /// About a macOS notification banner's.
    private static let hudCornerRadius: CGFloat = 10

    var body: some View {
        ScrollView { text }
            .background(Color(nsColor: background))
            .clipShape(RoundedRectangle(cornerRadius: hud ? Self.hudCornerRadius : 0))
    }
}
