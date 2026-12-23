import CLIKit
import Foundation

/// The `--at` point: the panel's top-left in Cocoa screen coordinates
/// (Y-up, across all screens). One value, not two optionals, so "x without
/// y" cannot exist past the command line. Either coordinate may be negative (a
/// screen left of / below the main one).
public struct Anchor: Equatable, Sendable {
    public var x: Double
    public var y: Double

    public init(x: Double, y: Double) {
        self.x = x
        self.y = y
    }
}

/// What the flags ask of the panel. `nil` on a sized option means "the
/// `Defaults` value" (auto-sized height for `--height`).
public struct Args: Equatable, Sendable {
    public var title = ""
    public var at: Anchor?
    public var markdown = false
    /// Always > 0 when set, as every sized option is.
    public var autoCloseSeconds: Double?
    public var width: Double?
    public var height: Double?
    public var copy = false
    public var fontSize: Double?
    /// Borderless HUD mode. Drops titleBar / closable / resizable for a
    /// rounded "notification-like" rectangle. For short toasts.
    public var hud = false
    /// The "clicking outside the panel does not close it" mode. The **X
    /// button** becomes the primary dismiss path. Esc / ⌘W stay **as-is** so a
    /// mis-click can never wedge you (the keyboard safety valve). Never set
    /// together with `hud` (no X button) or `autoCloseSeconds` (contradictory).
    public var sticky = false

    public init() {}
}

/// Why `Args.init(_:)` refuses a value or a pair of flags. The rest of a usage
/// error's line (`glance: …. See …`) is `GlanceCLI`'s.
struct ArgsError: Error {
    let reason: String
}

extension Args {

    /// Judges what CLIKit does not: what a value means, and which flags
    /// contradict each other. CLIKit has already counted the values.
    init(_ invocation: CLIKit.Invocation) throws(ArgsError) {
        title = invocation.value("--title") ?? ""
        markdown = invocation.has("--markdown")
        copy = invocation.has("--copy")
        hud = invocation.has("--hud")
        sticky = invocation.has("--sticky")

        let point = try invocation.numbers("--at")
        at = point.isEmpty ? nil : Anchor(x: point[0], y: point[1])
        autoCloseSeconds = try invocation.size("--auto-close")
        width = try invocation.size("--width")
        height = try invocation.size("--height")
        fontSize = try invocation.size("--font-size")

        if sticky && hud {
            throw ArgsError(reason: "'--sticky' needs the close button, and '--hud' has none")
        }
        if sticky && autoCloseSeconds != nil {
            throw ArgsError(reason: "'--sticky' and '--auto-close' contradict each other; drop one")
        }
    }
}

private extension CLIKit.Invocation {

    /// Every value of `flag` as a number, `[]` if the flag was not given.
    func numbers(_ flag: String) throws(ArgsError) -> [Double] {
        var numbers: [Double] = []
        for raw in values(flag) {
            // `Double` also reads "nan" and "inf", which place or size nothing.
            guard let number = Double(raw), number.isFinite else {
                throw ArgsError(reason: "'\(flag)' needs a number, got '\(raw)'")
            }
            numbers.append(number)
        }
        return numbers
    }

    /// The value of a sized option. 0 seconds would dismiss the panel before it
    /// is seen and 0pt has no meaning, so both are refused, never read as "off".
    func size(_ flag: String) throws(ArgsError) -> Double? {
        guard let size = try numbers(flag).first else { return nil }
        guard size > 0 else {
            throw ArgsError(reason: "'\(flag)' needs a number above 0, got '\(value(flag) ?? "")'")
        }
        return size
    }
}
