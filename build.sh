#!/bin/bash
set -euo pipefail

root="$(cd "$(dirname "$0")" && pwd -P)"
mkdir -p "${1:-$root/build}"
dest="$(cd "${1:-$root/build}" && pwd -P)"
if ps -ax -o comm= | grep -Fx "$dest/Mote.app/Contents/MacOS/Mote" >/dev/null; then
    echo "Quit the copy of Mote running in $dest before upgrading." >&2
    exit 1
fi
cd "$root"
stage="$(mktemp -d "$dest/.mote.XXXXXXXX")"
trap 'rm -rf "$stage"' EXIT
app="$stage/Mote.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
target="$(uname -m)-apple-macosx15.0"
clang -O2 -Wall -Wextra -Werror -target "$target" -c Sources/Temperature.c -o "$stage/Temperature.o"
swiftc -O -swift-version 5 -target "$target" -import-objc-header Sources/Temperature.h \
    -framework IOKit Sources/*.swift "$stage/Temperature.o" -o "$app/Contents/MacOS/Mote"
cp Info.plist "$app/Contents/"
cp LICENSE "$app/Contents/Resources/"
plutil -lint "$app/Contents/Info.plist"
codesign --force --sign - "$app"
codesign --verify --deep --strict "$app"

swift Scripts/Install.swift "$app" "$dest/Mote.app"
if ! codesign --verify --deep --strict "$dest/Mote.app"; then
    if [[ -d "$app" ]]; then
        trap - EXIT
        echo "Verification failed. Restoring previous version from $stage." >&2
        swift Scripts/Install.swift "$app" "$dest/Mote.app"
        rm -rf "$stage"
    fi
    exit 1
fi
echo "Built $dest/Mote.app"
