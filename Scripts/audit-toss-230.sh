#!/bin/bash
# Read-only offscreen AppKit checks for the existing iPhone+iPad Toss checkout.
# Use an empty output directory. None of these resources go into the Pica app.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
repo="$(cd "${1:?Supply the Toss Source Codes directory}" && pwd)"
out="${2:?Supply a new output directory}"
mkdir "$out"
out="$(cd "$out" && pwd)"
work="$(mktemp -d "${TMPDIR:-/tmp}/pica-dimensions.XXXXXX")"
trap 'rm -rf "$work"' EXIT
git -C "$repo" rev-parse HEAD >"$out/source.txt"
git -C "$repo" status --short >>"$out/source.txt"
cd "$repo"
/bin/sh scripts/test-log-export-ui.sh "$out/simple" > "$out/panel.log"
/bin/sh scripts/test-uninstall-ui.sh "$out/settings" > "$out/settings.log"
xcrun swiftc -swift-version 5 -parse-as-library -D TOSS_RENDER -target arm64-apple-macosx14.0 \
    -framework AppKit -framework ApplicationServices -framework CryptoKit -framework ServiceManagement \
    -framework QuartzCore -framework ImageIO -framework ScreenCaptureKit -framework CoreText \
    Sources/*.swift "$root/Scripts/TossLayouts.swift" -o "$work/layout"
"$work/layout" "$out/extended" > "$out/Layouts.csv"
cp "$out/extended/windows.csv" "$out/Windows.csv"
cd "$root"
function check_dimensions() {
    xcrun swiftc -O -swift-version 6 Pica/Core/*.swift "Scripts/$1.swift" -o "$work/$1"
    "$work/$1" "$out/$2" > "$out/$3.csv"
}
check_dimensions InspectToss simple Insets
check_dimensions CheckPopover extended Popovers
check_dimensions CheckSettings settings Settings
xcrun swiftc -O -swift-version 6 Pica/Core/*.swift Scripts/CheckWindowEdges.swift -o "$work/CheckWindowEdges"
"$work/CheckWindowEdges" "$out/extended"
xcrun swiftc -O -swift-version 6 Pica/Core/*.swift Scripts/MakeTossReview.swift -o "$work/MakeTossReview"
"$work/MakeTossReview" "$out" "$out/Toss 230.picaset"
awk -F, 'NR>1 {total+=$8; if ($9!="\"\"") n++} END {print NR-1,"layouts,",total,"control visits,",n+0,"flagged";exit (n || NR!=375)}' "$out/Layouts.csv"
awk -F, 'NR>1 {a+=$15; b+=$16; c+=$17; if ($5!=26 || $6!=26 || $7!=20 || $8!=20 || $9!=20 || $10!=20 || $11!=1 || $12!=1 || $18!="") n++} END {print NR-1,"images,",a,"edges,",b,"gaps,",c,"midpoints,",n+0,"flagged";exit (n || NR!=661 || a!=15840 || b!=15840 || c!=5280)}' "$out/Popovers.csv"
awk -F, 'NR>1 {m+=$28; g+=$29} END {print NR-1,"settings images,",m,"midpoints,",g,"gaps";exit (NR!=9 || m!=576 || g!=288)}' "$out/Settings.csv"
