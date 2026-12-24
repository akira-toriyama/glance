import CLIKit
import XCTest
@testable import GlanceCore

/// glance's whole command line, dispatched with a stand-in for stdin and for
/// the panel.
@MainActor
final class GlanceCLITests: XCTestCase {

    private struct Run {
        var outcome: CLIKit.Outcome?
        var stdinReads = 0
        /// What the panel was asked to show; nil when it was not.
        var shown: (text: String, args: Args)?
    }

    private final class Recorder {
        var stdinReads = 0
        var shown: (text: String, args: Args)?
    }

    private func dispatch(_ argv: [String], stdin: Data = Data("text".utf8)) -> Run {
        let recorder = Recorder()
        let grammar = GlanceCLI.grammar(
            version: "9.9.9",
            readStdin: {
                recorder.stdinReads += 1
                return stdin
            },
            present: { recorder.shown = ($0, $1) })
        let outcome = CLIKit.dispatch(argv, grammar)
        return Run(outcome: outcome, stdinReads: recorder.stdinReads, shown: recorder.shown)
    }

    /// The `Args` the panel gets for `argv`, which must be accepted.
    private func args(_ argv: String..., line: UInt = #line) throws -> Args {
        let run = dispatch(argv)
        XCTAssertEqual(run.outcome, .ok(), line: line)
        return try XCTUnwrap(run.shown, line: line).args
    }

    /// `argv` is refused with exit 2 before stdin is read. `reason` is the
    /// sentence, for the rules that glance words itself; CLIKit's own wording
    /// is pinned in sill.
    private func assertUsageError(_ argv: [String], _ reason: String? = nil, line: UInt = #line) {
        let run = dispatch(argv)
        XCTAssertEqual(run.outcome?.exitCode, 2, line: line)
        if let reason {
            XCTAssertEqual(run.outcome?.stderr, "glance: \(reason). See `glance --help`.\n", line: line)
        }
        XCTAssertEqual(run.stdinReads, 0, "a bad flag must not wait for stdin", line: line)
        XCTAssertNil(run.shown, line: line)
    }

    // MARK: What the panel is asked for

    func testNoFlagShowsStdinWithTheDefaults() throws {
        let run = dispatch([])
        XCTAssertEqual(run.outcome, .ok())
        XCTAssertEqual(run.stdinReads, 1)
        let shown = try XCTUnwrap(run.shown)
        XCTAssertEqual(shown.text, "text")
        XCTAssertEqual(shown.args, Args())
    }

    func testEveryFlagReachesItsField() throws {
        XCTAssertEqual(try args("--title", "Hello world").title, "Hello world")
        XCTAssertEqual(try args("--at", "800", "500").at, Anchor(x: 800, y: 500))
        XCTAssertEqual(try args("--at", "-1440", "-90").at, Anchor(x: -1440, y: -90))
        XCTAssertTrue(try args("--markdown").markdown)
        XCTAssertTrue(try args("--copy").copy)
        XCTAssertEqual(try args("--auto-close", "3.5").autoCloseSeconds, 3.5)
        XCTAssertEqual(try args("--width", "500").width, 500)
        XCTAssertEqual(try args("--height", "300").height, 300)
        XCTAssertEqual(try args("--font-size", "18").fontSize, 18)
        XCTAssertTrue(try args("--hud").hud)
        XCTAssertTrue(try args("--sticky").sticky)
    }

    func testFlagsCombine() throws {
        var expected = Args()
        expected.title = "T"
        expected.at = Anchor(x: 10, y: 20)
        expected.markdown = true
        XCTAssertEqual(try args("--title", "T", "--at", "10", "20", "--markdown"), expected)
    }

    func testEmptyStdinShowsNothingAndSucceeds() {
        let run = dispatch(["--markdown"], stdin: Data())
        XCTAssertEqual(run.outcome, .ok())
        XCTAssertNil(run.shown)
    }

    func testStdinThatIsNotUTF8IsReportedAndNotShown() {
        // "あ" in Shift_JIS.
        let run = dispatch([], stdin: Data([0x82, 0xA0]))
        XCTAssertEqual(run.outcome, .fail(1, "glance: stdin is not UTF-8 text. Convert it first: "
            + "`… | iconv -f <encoding> -t UTF-8 | glance`."))
        XCTAssertNil(run.shown)
    }

    // MARK: What is refused

    func testArgvThatTheGrammarDoesNotHoldIsRefused() {
        assertUsageError(["--title", "a", "--title", "b"])
        assertUsageError(["--markdwon"])
        assertUsageError(["text"])
        assertUsageError(["--title"])
        assertUsageError(["--at", "100"])
    }

    func testAValueThatIsNotANumberIsRefused() {
        assertUsageError(["--at", "abc", "100"], "'--at' needs a number, got 'abc'")
        assertUsageError(["--at", "100", "y"], "'--at' needs a number, got 'y'")
        assertUsageError(["--at", "nan", "0"], "'--at' needs a number, got 'nan'")
        assertUsageError(["--width", "inf"], "'--width' needs a number, got 'inf'")
        for flag in ["--auto-close", "--width", "--height", "--font-size"] {
            assertUsageError([flag, "wide"], "'\(flag)' needs a number, got 'wide'")
        }
    }

    func testASizeThatIsNotAboveZeroIsRefused() {
        for flag in ["--auto-close", "--width", "--height", "--font-size"] {
            for raw in ["0", "0.0", "-2"] {
                assertUsageError([flag, raw], "'\(flag)' needs a number above 0, got '\(raw)'")
            }
        }
    }

    func testStickyRefusesTheFlagsThatContradictIt() {
        assertUsageError(["--sticky", "--hud"], "'--sticky' needs the close button, and '--hud' has none")
        assertUsageError(["--auto-close", "5", "--sticky"],
                         "'--sticky' and '--auto-close' contradict each other; drop one")
    }

    // MARK: Help and version

    func testHelpAndVersionAnswerWithoutReadingStdin() throws {
        for argv in [["--version"], ["-V"], ["--markdown", "--version"]] {
            let run = dispatch(argv)
            XCTAssertEqual(run.outcome, .ok("glance 9.9.9"), "\(argv)")
            XCTAssertEqual(run.stdinReads, 0, "\(argv)")
        }
        for argv in [["--help"], ["-h"], ["--markdown", "--help"]] {
            let run = dispatch(argv)
            XCTAssertEqual(run.outcome?.exitCode, 0, "\(argv)")
            XCTAssertEqual(run.outcome?.stdout.hasPrefix("glance — "), true, "\(argv)")
            XCTAssertEqual(run.stdinReads, 0, "\(argv)")
        }
    }

    func testHelpQuotesTheDefaults() throws {
        let help = try XCTUnwrap(dispatch(["--help"]).outcome).stdout
        for quoted in ["default: \(Int(Defaults.width)))", "default: \(Int(Defaults.fontSize)))",
                       "\(Int(Defaults.minHeight))–\(Int(Defaults.maxHeight)))"] {
            XCTAssertTrue(help.contains(quoted), "\(quoted) is not in: \(help)")
        }
    }
}
