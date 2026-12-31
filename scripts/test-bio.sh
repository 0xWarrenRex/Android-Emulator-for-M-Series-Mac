#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
stage=$(mktemp -d)
trap 'rm -rf "$stage"' EXIT
sed '/^@main struct OrbitPlay/,$d' OrbitPlay.swift > "$stage/Views.swift"
swiftc -parse-as-library "$stage/Views.swift" Biometrics.swift Face.swift Clipboard.swift Input.swift VolumeEngine.swift ImageTransfer.swift Player.swift Release.swift Updates.swift Link.swift Windows.swift scripts/BioTests.swift -o "$stage/BioTests"
"$stage/BioTests"
