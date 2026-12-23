// swift-tools-version:6.0
//
// glance — display stdin in a native non-activating macOS popover (NSPanel).
//
// Pipe text in, glance pops a floating panel that does NOT steal focus from
// the source app. Used as the "result view" end of selection-driven
// pipelines (an upstream trigger → wand → action shell → glance).
//
// Architecture is hexagonal (Ports & Adapters), mirroring facet / chord /
// perch:
//
//   GlanceCore         pure logic: the command line (sill CLIKit), the
//                      panel defaults, panel geometry, the version constant,
//                      the process logger (sill LogKit). Foundation only.
//   GlanceAdapterMacOS the panel (sill's window shell) and the text in it
//                      (sill's MarkdownKitUI). The one target with AppKit
//                      and SwiftUI.
//   GlanceApp          executable: @main, stdin read, app lifecycle.

import PackageDescription

let package = Package(
    name: "glance",
    // macOS 26 floor (t-tbar): sill's Palette / PaletteKit require macOS 26
    // since sill v2.0.0, so a .v13 consumer no longer links. The string form
    // is the only spelling both toolchains parse — CLT PackageDescription 6.1
    // has no .v26 case.
    platforms: [.macOS("26.0")],
    products: [
        .executable(name: "glance", targets: ["GlanceApp"]),
        .library(name: "GlanceCore", targets: ["GlanceCore"]),
    ],
    dependencies: [
        // sill — the swift app family's shared library (plan atelier).
        // glance consumes `CLIKit` (the command-line grammar) and `LogKit`
        // (the `/tmp/glance.log` + `GLANCE_DEBUG` logger), both pure and
        // linked from GlanceCore, `ThemeKit` (the window shell: the panel,
        // its fades, the ways to dismiss it), `MarkdownKitUI` (the
        // selectable text, Markdown or plain) and
        // `Palette` + `PaletteKit`: ONE fixed dark preset
        // (catppuccin-mocha) colours the panel and the text. No catalog
        // switching (glance is a transient result-view popover, not a
        // themed surface) and no Effects (no border / line-pets).
        //
        // Local dev: swap to `.package(path: "../sill")` for atomic
        // sill+glance editing; the committed form pins the published tag.
        //
        // `.upToNextMinor`, not `from:`: sill minors have moved API before
        // (6.0.0 made `paletteFor` failable), so a minor lands here as a
        // reviewed Dependabot PR that bumps this floor, never as a silent
        // resolve. glance's one theme reference is the typed
        // `Theme.catppuccinMocha`, so a catalog cut breaks the build rather
        // than repainting.
        .package(url: "https://github.com/akira-toriyama/sill", .upToNextMinor(from: "13.1.0")),
    ],
    targets: [
        .target(
            name: "GlanceCore",
            dependencies: [
                .product(name: "CLIKit", package: "sill"),
                .product(name: "LogKit", package: "sill"),
            ]),
        .target(
            name: "GlanceAdapterMacOS",
            dependencies: [
                "GlanceCore",
                .product(name: "MarkdownKitUI", package: "sill"),
                .product(name: "Palette", package: "sill"),
                .product(name: "PaletteKit", package: "sill"),
                .product(name: "ThemeKit", package: "sill"),
            ]),
        .executableTarget(
            name: "GlanceApp",
            dependencies: [
                "GlanceCore",
                "GlanceAdapterMacOS",
                .product(name: "CLIKit", package: "sill"),
            ]),
        .testTarget(
            name: "GlanceCoreTests",
            dependencies: [
                "GlanceCore",
                .product(name: "CLIKit", package: "sill"),
            ]),
        .testTarget(
            name: "GlanceAdapterMacOSTests",
            dependencies: ["GlanceAdapterMacOS"]),
    ]
)
