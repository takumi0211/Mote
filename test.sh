#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p build
target="$(uname -m)-apple-macosx15.0"
clang -Wall -Wextra -Werror -target "$target" -c Sources/Temperature.c -o build/Temperature.o
swiftc -swift-version 5 -target "$target" -parse-as-library -import-objc-header Sources/Temperature.h \
    -framework IOKit Sources/[A-Z]*.swift Tests/Checks.swift build/Temperature.o -o build/Checks
build/Checks "$@"
