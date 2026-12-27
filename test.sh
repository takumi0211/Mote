#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p build
target="$(uname -m)-apple-macosx15.0"
clang -Wall -Wextra -Werror -target "$target" -c Sources/Temperature.c -o build/Temperature.o
sources=()
for source in Sources/*.swift; do
    if [[ "$source" != Sources/main.swift ]]; then
        sources+=("$source")
    fi
done
swiftc -swift-version 5 -target "$target" -parse-as-library -import-objc-header Sources/Temperature.h \
    -framework IOKit "${sources[@]}" Tests/Checks.swift build/Temperature.o -o build/Checks
build/Checks "$@"
