#!/bin/bash
# On another Apple Silicon Mac with Android SDK command-line tools on PATH.
set -eu
[[ "$(uname -m)" == arm64 ]] || exit 1
base="$HOME/Library/Application Support/Orbit15"
mkdir -p "$base/avd" "$base/sdk"
sdkmanager --sdk_root="$base/sdk" "platform-tools" "emulator" "system-images;android-35;google_apis_playstore;arm64-v8a"
"$base/sdk/emulator/emulator" -accel-check
