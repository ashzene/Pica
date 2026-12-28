#!/bin/bash
# Package the committed bilingual project. The optional English archive uses
# the immutable source revision of Build 8, including its original disclosure.
set -euo pipefail
cd "$(dirname "$0")/.."
root="$(pwd)"
archive="Pica-Local.zip"
revision=""
if [[ "${1:-}" == "--english-review" ]]; then
    revision=98d6a490e3f67d9c3daacada4f7827ba7cd45505
    archive="Pica-SSC-Review.zip"
    shift
fi
destination="${1:-$root/Deliverables/$archive}"
case "$destination" in
    *.zip) ;;
    *) echo "Choose a .zip destination." >&2; exit 2 ;;
esac
project=(Info.plist Pica.entitlements Pica.xcodeproj/project.pbxproj
          Pica.xcodeproj/xcshareddata/xcschemes/Pica.xcscheme README.md AI-Usage.md)
art=(Pica/Artwork/Pica.icon/icon.json Pica/Artwork/Pica.icon/Assets/Ruler.svg
          Pica/Artwork/Pica.icon/Assets/Span.svg)
if [[ -z "$revision" ]]; then project+=(README.zh-Hans.md Guide.md Notes/Release/toss-demo.webp); fi
paths=("${project[@]}" Pica PicaTests)
# Changes to the local guide or QA scripts should leave the ZIP byte-identical.
# Xcode automatically builds untracked Swift files in its synchronized folders,
# while git archive omits them. Tell a new contributor exactly what is missing.
if [[ -z "$revision" ]]; then
    revision="$(git log -1 --format=%H -- "${paths[@]}")"
    untracked="$(git ls-files --others --exclude-standard -- "${paths[@]}")"
    if [[ -n "$untracked" ]]; then
        printf 'The following project files are not in Git. Review and commit the intended files before packaging.\n%s\n' "$untracked" >&2
        exit 2
    fi
    if ! git diff --quiet "$revision" -- "${paths[@]}" || ! git diff --cached --quiet "$revision" -- "${paths[@]}"; then
        echo "Uncommitted changes in the local project. Inspect them before packaging." >&2
        exit 2
    fi
    for f in Pica/{Localizable,InfoPlist}.xcstrings; do git cat-file -e "$revision:$f"; done
fi
for f in "${project[@]}" "${art[@]}"; do git cat-file -e "$revision:$f"; done
while IFS= read -r -d '' file; do
    case "$file" in
        Pica/*.swift|PicaTests/*.swift|Pica/Artwork/Pica.icon/icon.json|Pica/Artwork/Pica.icon/Assets/*.svg) ;;
        Pica/Localizable.xcstrings|Pica/InfoPlist.xcstrings) ;;
        *) echo "Unexpected project resource $file" >&2; exit 2 ;;
    esac
done < <(git ls-tree -r --name-only -z "$revision" -- Pica PicaTests)
if git ls-tree -r "$revision" -- "${paths[@]}" | grep -E '^(120000|160000) '; then
    echo "The review project must be self-contained." >&2
    exit 2
fi
tmp="$(mktemp -d "${TMPDIR:-/tmp}/pica-review.XXXXXX")"
trap 'rm -rf "$tmp"' EXIT
git archive --format=zip -9 --prefix=Pica/ -o "$tmp/review.zip" "$revision" -- "${paths[@]}"
unzip -tq "$tmp/review.zip"
bytes="$(stat -f '%z' "$tmp/review.zip")"
test "$bytes" -le 500000000
mkdir -p "$(dirname "$destination")"
mv "$tmp/review.zip" "$destination"
printf '%s · %s · %s bytes\n%s\n' "$archive" "$revision" "$bytes" "$destination"
shasum -a 256 "$destination"
