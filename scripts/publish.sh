#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
repo=0xWarrenRex/Android-Emulator-for-M-Series-Mac
version=$(sed -n '1p' VERSION)
build=$(sed -n '2p' VERSION)
check="${ORBIT_SANITIZE_SCRIPT:-scripts/sanitize-check.sh}"
[[ -f "$check" ]] || { echo "Missing local sanitization check"; exit 1; }
[[ -z "$(git status --porcelain)" ]] || { echo "Commit your reviewed changes first"; exit 1; }
[[ "$(git rev-parse HEAD)" == "$(gh api "repos/$repo/commits/main" --jq .sha)" ]] || { echo "Publish from the reviewed main commit"; exit 1; }
if gh release view "v$version" -R "$repo" >/dev/null 2>&1; then echo "Release already exists";exit 1;fi
[[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ && "$build" =~ ^[1-9][0-9]*$ ]]
grep -Fq "v$version" RELEASE.md
[[ $(grep -c '^- ' RELEASE.md) == 2 ]]
if [[ "${1:-}" != "--prepared" ]]; then bash build.sh;fi
for binary in "dist/Orbit Play.app/Contents/MacOS/"*;do
    test -x "$binary"
    bash "$check" "$binary"
done
bash "$check" "dist/Orbit Play.app/Contents/Resources/orbit-mounts"
bash scripts/Package.sh
temp=$(mktemp -d)
trap 'rm -rf "$temp"' EXIT
swiftc -parse-as-library Release.swift scripts/Verify.swift -o "$temp/verify"
"$temp/verify"
bash scripts/screenshots.sh > "$temp/notes.md"
gh release create "v$version" -R "$repo" --target "$(git rev-parse HEAD)" --draft --title "安卓模拟器 for M系列 Mac v$version" --notes-file "$temp/notes.md" dist/OrbitPlay-arm64.zip dist/orbit.json setup.sh
gh release edit "v$version" -R "$repo" --draft=false --latest
"$temp/verify" --remote
