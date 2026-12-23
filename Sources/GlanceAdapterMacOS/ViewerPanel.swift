import AppKit
import GlanceCore
import Palette
import PaletteKit
import SwiftUI
import ThemeKit

/// The panel that shows the input text: sill's window shell around
/// `ViewerContent`. **Never stealing focus** is the design core: the shell is
/// non-activating, takes key only on demand (a click on the text), and comes
/// to the front without `makeKey`.
///
/// Every dismiss path (Esc / ⌘W / click outside / `--auto-close` / the X
/// button) fades the panel out and calls `onDismiss`; the App layer ends the
/// process there — the adapter never terminates NSApp.
@MainActor
public final class ViewerPanel {
    private let panel: ShellPanel
    private let args: Args
    private let text: String
    private let onDismiss: @MainActor () -> Void
    private let monitor = ShellDismissMonitor()
    /// Esc alone, because it closes an open find bar before the panel.
    private let escMonitor = ShellDismissMonitor()

    /// Fade-in/out duration. Too short looks like a pop; too long collides
    /// with mousing. Matched to Notification Center's ~0.15s.
    private static let fade = ShellFade(duration: 0.14)

    /// One fixed dark sill preset and no theme switching: glance is a
    /// transient result-view popover, not a themed surface.
    ///
    /// A typed `Theme`, not a name string: `paletteFor` is total over
    /// strings and silently falls back to `terminal` when a theme leaves
    /// the catalog (how sill v1.36.0's removal of `catppuccin-latte` broke
    /// wand). A removed case is a compile error instead.
    private static let theme = Theme.catppuccinMocha

    public init(text: String, args: Args,
                onDismiss: @escaping @MainActor () -> Void) {
        self.args = args
        self.text = text
        self.onDismiss = onDismiss
        let palette = resolve(Self.theme.spec, forceDark: true)
        let background = palette.background ?? .black
        let viewerText = ViewerText(
            text: text, markdown: args.markdown,
            fontSize: CGFloat(args.fontSize ?? Defaults.fontSize),
            palette: palette)
        panel = Self.makePanel(args: args, background: background)
        let content = ViewerHostingView(rootView: ViewerContent(
            text: viewerText, background: background, hud: args.hud))
        // The panel's size is set below and by the user's resize, never by
        // the content.
        content.sizingOptions = []
        panel.contentView = content
        panel.setFrame(Self.frame(of: panel, showing: viewerText, args: args),
                       display: false)
        // Else the first click gives the panel key and leaves the focus
        // nowhere, and the arrow, page, Home and End keys scroll nothing.
        content.layoutSubtreeIfNeeded()
        panel.makeFirstResponder(content.textView)
    }

    private static func makePanel(args: Args, background: NSColor) -> ShellPanel {
        let panel = makeWindowShell(WindowShellSpec(
            keyMode: .onDemand,
            chrome: args.hud ? .borderless
                             : .titled(resizable: true, closable: true),
            level: .popUpMenu,
            collectionBehavior: [.canJoinAllSpaces, .fullScreenAuxiliary, .transient],
            isOpaque: !args.hud,
            backgroundColor: args.hud ? .clear : background))
        if !args.hud {
            panel.title = args.title
        }
        // The shell leaves the appearance to the system. In a light one the
        // find bar, the selection and the scroller would be light on the
        // dark panel.
        panel.appearance = NSAppearance(named: .darkAqua)
        return panel
    }

    /// SwiftUI lays the text out at the panel's width, and PanelGeometry
    /// (GlanceCore, tested) decides everything after that. The anchor is the
    /// top left of the whole panel, title bar included.
    private static func frame(of panel: NSPanel, showing text: ViewerText,
                              args: Args) -> NSRect {
        let width = CGFloat(args.width ?? Defaults.width)
        let height = PanelGeometry.height(
            contentHeight: NSHostingView(rootView: text.frame(width: width))
                .fittingSize.height,
            requested: args.height.map { CGFloat($0) },
            hud: args.hud)
        let content = NSRect(x: 0, y: 0, width: width, height: height)
        return PanelGeometry.frame(
            size: panel.frameRect(forContentRect: content).size,
            anchor: args.at,
            visibleFrame: NSScreen.main?.visibleFrame)
    }

    /// Show the panel. It orders front without `makeKey`, so the original
    /// app keeps keyboard focus. Under `--copy` the shown text also goes to
    /// the pasteboard (for the paste-the-translation-later flow).
    public func present() {
        log.debug("present: frame=\(panel.frame) sticky=\(args.sticky) "
            + "autoClose=\(args.autoCloseSeconds.map { String($0) } ?? "off") copy=\(args.copy)")
        if args.copy {
            let pb = NSPasteboard.general
            pb.clearContents()
            pb.setString(text, forType: .string)
        }
        Self.fade.fadeIn(panel)

        // Under `--sticky` a click outside does nothing: Esc / ⌘W / the X
        // button are the only dismiss paths.
        monitor.onOtherAppClick = !args.sticky
        monitor.onCommandW = true
        monitor.onCloseButton = true
        // `onOutsideClick` is a click in another window of glance, and those
        // are the text's own menus and share sheets.
        monitor.start(panel: panel, onEscape: false, onOutsideClick: false) {
            [weak self] in self?.dismiss()
        }
        escMonitor.start(panel: panel, onOutsideClick: false) {
            [weak self] in self?.escape()
        }

        // GlanceCLI refuses --sticky with --auto-close, so no second guard.
        if let seconds = args.autoCloseSeconds {
            DispatchQueue.main.asyncAfter(deadline: .now() + seconds) {
                [weak self] in self?.dismiss()
            }
        }
    }

    private func escape() {
        guard let text = (panel.contentView as? ViewerHostingView)?.textView,
              let scrollView = text.enclosingScrollView, scrollView.isFindBarVisible
        else { return dismiss() }
        scrollView.isFindBarVisible = false
        // The bar had the focus, and AppKit leaves it nowhere.
        panel.makeFirstResponder(text)
    }

    private func dismiss() {
        log.debug("dismiss")
        monitor.stop()
        escMonitor.stop()
        Self.fade.fadeOut(panel)
        // `ShellFade` reports no end, so the hand-off waits as long as the
        // fade on a timer of its own. The panel leaves the screen here too:
        // nothing says which of the two timers runs first.
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.fade.duration) {
            [panel, onDismiss] in
            panel.orderOut(nil)
            onDismiss()
        }
    }
}

/// Hands a click beside the text to the text: it takes key, so Esc works, and
/// a drag from the margin selects. sill's text view ends where the text does,
/// and what the margin and the space below it hit takes no click.
private final class ViewerHostingView: NSHostingView<ViewerContent> {
    /// nil until the first layout.
    var textView: NSText? { subtree.lazy.compactMap { $0 as? NSText }.first }

    override func mouseDown(with event: NSEvent) {
        guard let textView else { return super.mouseDown(with: event) }
        window?.makeKey()
        window?.makeFirstResponder(textView)
        textView.mouseDown(with: event)
    }
}

private extension NSView {
    /// This view and every view in it, depth first.
    var subtree: [NSView] { [self] + subviews.flatMap(\.subtree) }
}
