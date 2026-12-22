# The source of this formula is packaging/homebrew/glance.rb in
# akira-toriyama/glance. Edit that file, not Formula/glance.rb in
# akira-toriyama/homebrew-tap. At every published release of glance that is
# not a prerelease, the update-tap workflow copies the file from the release
# tag over the tap's formula and fills in `url` and `sha256`, which hold
# placeholders in the source. The workflow refuses to overwrite an edit made
# in the tap unless the file at the release tag holds the same edit.
class Glance < Formula
  desc "One-shot CLI that shows stdin in a non-activating macOS popover"
  homepage "https://github.com/akira-toriyama/glance"
  url "https://github.com/akira-toriyama/glance/archive/refs/tags/v0.0.0.tar.gz"
  sha256 "0000000000000000000000000000000000000000000000000000000000000000"
  license "MIT"
  head "https://github.com/akira-toriyama/glance.git", branch: "main"

  # Builds with the Swift toolchain from Xcode *or* the Command Line Tools
  # (full Xcode.app not required). macOS 26 (Tahoe) is the floor: glance's
  # Package.swift declares `platforms: [.macOS("26.0")]`.
  depends_on macos: :tahoe

  def install
    # A plist that holds only the version, for the linker to put into the
    # binary. glance has no .app, so this is the plist that Bundle.main reads.
    system "/usr/libexec/PlistBuddy", "-c",
           "Add :CFBundleShortVersionString string #{version}", buildpath/"version.plist"

    # Homebrew sets CC to its compiler shim, which exits 1 when the HOMEBREW_*
    # variables are missing. SwiftPM 6.4.4 (Xcode 27.3) hands CC to Swift Build,
    # which runs it without them, so a C source such as swift-cmark's fails to
    # compile (homebrew-tap#44). With CC unset, SwiftPM uses the clang of the
    # toolchain that swift comes from.
    ENV.delete "CC"

    # SwiftPM resolves glance's dependencies at build time;
    # --disable-sandbox lets swiftpm write its cache under brew's
    # restricted HOME.
    system "swift", "build", "--disable-sandbox", "-c", "release",
           "-Xlinker", "-sectcreate", "-Xlinker", "__TEXT",
           "-Xlinker", "__info_plist", "-Xlinker", buildpath/"version.plist"
    bin.install ".build/release/glance"
  end

  test do
    assert_match version.to_s, shell_output("#{bin}/glance --version")
    # glance --version prints a constant from glance's source, so the plist
    # that install puts into the binary has a check of its own.
    assert_match "\"CFBundleShortVersionString\" = \"#{version}\";",
                 shell_output("launchctl plist __TEXT,__info_plist #{bin}/glance")
  end
end
