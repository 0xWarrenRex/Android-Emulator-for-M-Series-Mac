#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
src="$PWD"
sdk="${ANDROID_HOME:-$HOME/Library/Android/sdk}"
jar="${ANDROID_JAR:-$sdk/platforms/android-35/android.jar}"
export PATH="${BUILD_TOOLS:-$sdk/build-tools/35.0.0}:$PATH"
key="${ORBIT_APP_KEY:-$HOME/Library/Application Support/OrbitPlayPublisher/apps.jks}"
if [[ ! -f "$key" ]]; then
    mkdir -p "$(dirname "$key")"
    (umask 077; keytool -genkeypair -keystore "$key" -storepass android -keypass android -alias debug -keyalg RSA -dname CN=OrbitLocal -validity 3650)
fi
out=$(mktemp -d)
trap 'rm -rf "$out"' EXIT
for module in Catalog Dash Pulse; do
    mkdir -p "$out/$module/classes"
    cd "$out/$module"
    javac --release 8 -g:none -encoding UTF-8 -cp "$jar" -d classes "$src/$module/"*.java
    d8 --release --lib "$jar" --min-api 26 --output . classes/local/orbit/*/*.class
    aapt2 link -I "$jar" --manifest "$src/$module/AndroidManifest.xml" -o app.zip
    zip -Xq app.zip classes.dex
    zipalign -f 4 app.zip app.apk
    name=$module
    if [[ $module == Catalog ]]; then name=Scan; fi
    apksigner sign --ks "$key" --ks-pass pass:android --v4-signing-enabled false --out "$src/$name.apk" app.apk
    apksigner verify "$src/$name.apk"
done
