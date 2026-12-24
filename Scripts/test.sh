#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
sources=()
for file in Sources/*.swift; do
  if [[ "$file" != Sources/main.swift ]]; then sources+=("$file"); fi
done
temp="$(mktemp -d)"
swiftc -swift-version 5 -target arm64-apple-macos13.0 "${sources[@]}" Tests/main.swift -o "$temp/tests"
"$temp/tests"
