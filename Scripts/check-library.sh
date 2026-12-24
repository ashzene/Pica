#!/bin/bash
# Two separate processes per screen size. All images are synthetic.
set -euo pipefail
cd "$(dirname "$0")/.."
work="$(mktemp -d "${TMPDIR:-/tmp}/pica-library.XXXXXXXX")"
trap 'rm -rf "$work"' EXIT

# Keep the app's views and commands, but give this program its own entry point.
sources=()
while IFS= read -r -d '' source; do
    sources+=("$source")
done < <(find Pica -type f -name '*.swift' ! -path 'Pica/App/PicaApp.swift' -print0)
sed '/^@main$/d' Pica/App/PicaApp.swift >"$work/PicaApp.swift"
xcrun swiftc -whole-module-optimization -Onone -swift-version 6 -parse-as-library \
    -module-name Pica "${sources[@]}" "$work/PicaApp.swift" Scripts/CheckLibrary.swift -o "$work/Check"

# Use the same isolated preferences and shortcut handling as the XCTest suite.
export XCTestConfigurationFilePath="$work/Isolated"
for width in 1920 3456 5120; do
    mkdir "$work/$width"
    "$work/Check" write "$work/$width" "$width"
    "$work/Check" read "$work/$width" "$width"
    cmp "$work/$width/Before.png" "$work/$width/Export.png"
done
