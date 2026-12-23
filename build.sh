#!/bin/sh
# Build glance via SwiftPM and place the release binary at bin/glance.
#
#   RELEASE_TAG   the release this build is for; without it, git describe answers
#   CODESIGN_ID   the signing identity, "-" for ad-hoc; without it, the name in
#                 .signing-id (setup-signing-cert.sh writes it), else ad-hoc
#
# The version and the signature follow package.sh, which fleet-sync
# (akira-toriyama/.github) keeps in the apps that ship a bundle. glance ships a
# bare binary, so it has this script instead.
set -e
DIR="$(cd "$(dirname "$0")" && pwd)"
cd "$DIR"

# CI builds a draft release before its tag exists in git, and there git describe
# names the previous release. A tree without tags gives no version, and its
# binary then carries none.
version="${RELEASE_TAG:-$(git describe --tags --dirty 2>/dev/null || true)}"
version="${version#v}"

# glance has no bundle, so Bundle.main reads the plist inside the binary. The
# version is in the file's name because SwiftPM's native build system links again
# only when the arguments change, not when the file does.
set -- -c release
rm -rf .build/version
if [ -n "$version" ]; then
  embedded="$DIR/.build/version/$version.plist"
  mkdir -p .build/version
  plutil -create xml1 "$embedded"
  plutil -insert CFBundleShortVersionString -string "$version" "$embedded"
  set -- "$@" -Xlinker -sectcreate -Xlinker __TEXT -Xlinker __info_plist -Xlinker "$embedded"
fi
swift build "$@"

mkdir -p bin
cp -f .build/release/glance bin/glance

identity="${CODESIGN_ID:-}"
if [ -z "$identity" ] && [ -f .signing-id ]; then identity="$(cat .signing-id)"; fi
identity="${identity:--}"
if ! codesign --force --sign "$identity" bin/glance; then
  if [ "$identity" != - ]; then
    echo "build.sh: cannot sign bin/glance as \"$identity\". Run ./setup-signing-cert.sh in a terminal, or build with CODESIGN_ID=- to sign ad-hoc." >&2
  fi
  exit 1
fi

echo "built: $DIR/bin/glance ${version:-without a version} (signed: $identity)"
