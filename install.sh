#!/bin/sh
# Install glance to ~/.local/bin/glance. Not a daemon, so no launchd
# registration — just put the single-shot CLI on PATH.
set -e

DIR="$(cd "$(dirname "$0")" && pwd)"
BIN="$HOME/.local/bin/glance"

# Leave any other `glance` in charge: Homebrew's link, or a wrapper that
# builds from source. A copy in ~/.local/bin could hide it.
IFS=:
for dir in $PATH; do
    if [ -x "$dir/glance" ] && [ "$dir/glance" != "$BIN" ]; then
        echo "glance is already installed: $dir/glance (nothing copied)"
        exit 0
    fi
done
unset IFS

"$DIR/build.sh"

mkdir -p "$HOME/.local/bin"
install -m 0755 "$DIR/bin/glance" "$BIN"

echo "installed: $BIN"

case ":$PATH:" in
    *":$HOME/.local/bin:"*) ;;
    *) echo "note: $HOME/.local/bin is not on PATH. Add it in .zshrc / .bashrc:"
       echo "      export PATH=\"\$HOME/.local/bin:\$PATH\"" ;;
esac
