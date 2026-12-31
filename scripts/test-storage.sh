#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
stage=$(mktemp -d)
trap 'rm -rf "$stage"' EXIT
bash -n expand.sh
bash -n launch.sh
swiftc VolumeEngine.swift scripts/StorageTests.swift -o "$stage/test"
"$stage/test"
