#!/bin/zsh
# Install only the CLI. Leave the running app, its permissions and login agent alone.
set -euo pipefail
cd "$(dirname "$0")/.."
bin_dir="${FOKUS_BIN_DIR:-$HOME/.local/bin}"
target="$bin_dir/fokus"
if [[ -L "$target" || ( -e "$target" && ! -f "$target" ) ]]; then
    print -u2 "Refusing to replace $target. Choose another FOKUS_BIN_DIR."
    exit 1
fi
swift build -c release --product fokus-cli
binary="$(swift build -c release --show-bin-path)/fokus-cli"
mkdir -p "$bin_dir"
stage="$(mktemp "$bin_dir/.fokus.XXXXXXXX")"
trap 'rm -f -- "$stage"' EXIT
install -m 755 "$binary" "$stage"
"$stage" --version >/dev/null
mv -f "$stage" "$target"
print "Installed $target"
