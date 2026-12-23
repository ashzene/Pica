#!/bin/bash
# Optional local QA. Requires the author's existing Toss checkout, never ships with Pica.
set -euo pipefail
project="$(cd "$(dirname "$0")/.." && pwd)"
source_dir="${1:?Supply a Toss Source Codes directory containing scripts/test-log-export-ui.sh}"
source_dir="$(cd "$source_dir" && pwd)"
work="$(mktemp -d "${TMPDIR:-/tmp}/pica-offscreen.XXXXXXXX")"
trap 'rm -rf "$work"' EXIT
test -f "$source_dir/scripts/test-log-export-ui.sh"
/bin/sh "$source_dir/scripts/test-log-export-ui.sh" "$work/panels" >&2
xcrun swiftc -O -swift-version 6 "$project"/Pica/Core/*.swift "$project/Scripts/InspectToss.swift" -o "$work/measure"
"$work/measure" "$work/panels"
