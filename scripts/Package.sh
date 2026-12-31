#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
cmp LICENSE "dist/Orbit Play.app/Contents/Resources/LICENSE"
mkdir -p dist
bin=$(mktemp -d)
trap 'rm -rf "$bin"' EXIT
swiftc -parse-as-library Release.swift scripts/Sign.swift -o "$bin/sign"
COPYFILE_DISABLE=1 ditto -c -k --norsrc --noextattr --keepParent "dist/Orbit Play.app" "$bin/OrbitPlay-arm64.zip"
mv "$bin/OrbitPlay-arm64.zip" dist/
"$bin/sign"
