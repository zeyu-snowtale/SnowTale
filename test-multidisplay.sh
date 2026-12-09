#!/bin/zsh
set -euo pipefail
cd "$(dirname "$0")"
TEST_DIR="$(mktemp -d "${TMPDIR:-/tmp}/snowtale-tests.XXXXXX")"
trap 'rm -rf "$TEST_DIR"' EXIT
SOURCES=(Sources/*.swift)
SOURCES=("${(@)SOURCES:#Sources/main.swift}")
swiftc -O -target arm64-apple-macos13.0 "${SOURCES[@]}" Tests/MultiDisplayTests.swift -o "$TEST_DIR/MultiDisplayTests"
"$TEST_DIR/MultiDisplayTests"
