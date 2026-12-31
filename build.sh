#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p dist
stage=$(mktemp -d)
trap 'rm -rf "$stage"' EXIT
if [[ ${REBUILD:-1} == 1 ]]; then
    (cd bridge && go build -trimpath -buildvcs=false -ldflags="-s -w" -o ../OrbitLink .)
    bash scripts/android.sh
fi
version=$(sed -n '1p' VERSION)
number=$(sed -n '2p' VERSION)
app="$stage/Orbit Play.app/Contents"
mkdir -p "$app/MacOS" "$app/Resources"
swiftc -O -whole-module-optimization -file-prefix-map "$PWD=/src" -debug-prefix-map "$HOME=/build" -parse-as-library -target arm64-apple-macosx14.0 *.swift -o "$app/MacOS/Orbit"
strip -S -x "$app/MacOS/Orbit"
cp OrbitLink "$app/MacOS/"
CGO_ENABLED=0 GOOS=linux GOARCH=arm64 go build -trimpath -buildvcs=false -ldflags="-s -w" -o "$app/Resources/orbit-mounts" maintenance/mounts.go
chmod 644 "$app/Resources/orbit-mounts"
cp launch.sh expand.sh setup.sh Scan.apk Pulse.apk Dash.apk Orbit.icns release.pub "$app/Resources/"
if [[ ! -f SFace.mlmodel ]]; then python3 scripts/face_model.py; fi
xcrun coremlcompiler compile SFace.mlmodel "$app/Resources/" >/dev/null
cp LICENSE "$app/Resources/LICENSE"
cp -R Licenses "$app/Resources/"
chmod -R u+w "$app"
cat > "$app/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>Orbit</string>
<key>CFBundleName</key><string>安卓模拟器 for M系列 Mac</string>
<key>CFBundleDisplayName</key><string>安卓模拟器 for M系列 Mac</string>
<key>CFBundleIdentifier</key><string>local.orbit.play15</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleIconFile</key><string>Orbit</string>
<key>CFBundleVersion</key><string>$number</string>
<key>CFBundleShortVersionString</key><string>$version</string>
<key>LSMinimumSystemVersion</key><string>14.0</string>
<key>NSCameraUsageDescription</key><string>用于主动录入或比对本机人脸，以及查找可供安卓使用的摄像头。</string>
<key>NSHighResolutionCapable</key><true/>
</dict></plist>
PLIST
xattr -cr "$stage/Orbit Play.app"
codesign -fs - "$app/MacOS/OrbitLink"
codesign -fs - "$stage/Orbit Play.app"
codesign --verify --deep --strict "$stage/Orbit Play.app"
if [[ -d 'dist/Orbit Play.app' ]];then mv 'dist/Orbit Play.app' "$stage/previous.app";fi
ditto --noextattr "$stage/Orbit Play.app" "dist/Orbit Play.app"
