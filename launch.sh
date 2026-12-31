#!/bin/bash
set -eu
base="$HOME/Library/Application Support/Orbit15"
if [[ ${ORBIT_DEVICE_LOCK:-} != held ]]; then
    export ORBIT_DEVICE_LOCK=held
    exec /usr/bin/lockf -k -t 0 "$base/device.lock" /bin/bash "$0" "$@"
fi
export ANDROID_HOME="$base/sdk" ANDROID_SDK_ROOT="$base/sdk" ANDROID_AVD_HOME="$base/avd"
export PATH="$ANDROID_HOME/platform-tools:$PATH"
cd "$base"
volume="${7:-original}"
disk=16G
if [[ "$volume" != original ]]; then
    [[ "$volume" =~ ^[1-9][0-9]{1,3}G$ ]] || exit 64
    gb=${volume%G}
    (( gb >= 16 && gb <= 1024 )) || exit 64
    export ANDROID_AVD_HOME="$ANDROID_AVD_HOME/$volume"
    disk=$volume
fi
dir="$ANDROID_AVD_HOME/OrbitPlay.avd"
if [[ -f "$dir/orbit-capacity" ]]; then
    actual=$(cat "$dir/orbit-capacity")
    [[ "$actual" =~ ^[1-9][0-9]{1,3}$ ]] && (( actual >= 16 && actual <= 1024 )) || exit 65
    disk="${actual}G"
fi
# Never initialize over a partial disk chain or modify an existing encrypted image.
if [[ "$volume" != original && ! -e "$dir/userdata-qemu.img" ]]; then
    [[ ! -e "$dir" ]] || { echo "Incomplete device directory"; exit 65; }
    free=$(df -k "$base" | awk 'END{print $4}')
    (( free > (5 + gb / 32) * 1048576 )) || exit 72
    mkdir -p "$ANDROID_AVD_HOME"
    stage=$(mktemp -d "$ANDROID_AVD_HOME/new.XXXXXX")
    trap 'rm -f "$stage/userdata-qemu.img"; rmdir "$stage" 2>/dev/null || true' EXIT
    "$ANDROID_HOME/emulator/bin64/mkfs.ext4" -F -m 0 -b 4096 -E lazy_itable_init=1,lazy_journal_init=1 "$stage/userdata-qemu.img" "$((gb * 262144))"
    mkdir "$dir"
    mv "$stage/userdata-qemu.img" "$dir/"
    rmdir "$stage"
    trap - EXIT
fi
mkdir -p "$dir"
printf 'avd.ini.encoding=UTF-8\npath=%s\ntarget=android-35\n' "$dir" > "$ANDROID_AVD_HOME/OrbitPlay.ini"
case "${1:-720}" in
1080) w=1080; h=1920; dpi=420;;
*) w=720; h=1280; dpi=280;;
esac
camera=none
if [[ "${6:-}" =~ ^webcam[0-9]+$ ]]; then camera="$6"; fi
gpu_flags=(-gpu host -feature GuestAngle)
gpu_mode=host
case "${2:-angle}" in
host) gpu_flags=(-gpu host); gpu_mode=host;;
gles) gpu_flags=(-gpu host -feature -Vulkan); gpu_mode=host;;
software|swangle) gpu_flags=(-gpu swangle); gpu_mode=swiftshader_indirect;;
*) gpu_flags=(-gpu host -feature GuestAngle); gpu_mode=host;;
esac
ram="${3:-4096}"
if [[ ! "$ram" =~ ^[0-9]+$ ]]; then ram=4096; fi
heap=512
if (( ram >= 6144 )); then heap=768; fi
cat > "$dir/config.ini" <<CFG
AvdId=OrbitPlay
avd.ini.displayname=安卓模拟器 for M系列 Mac
abi.type=arm64-v8a
hw.cpu.arch=arm64
hw.cpu.ncore=${4:-4}
hw.ramSize=$ram
hw.gpu.enabled=yes
hw.gpu.mode=$gpu_mode
hw.keyboard=yes
hw.dPad=no
hw.mainKeys=no
hw.lcd.width=$w
hw.lcd.height=$h
hw.lcd.density=$dpi
hw.camera.back=none
hw.camera.front=$camera
hw.fingerprint=yes
hw.audioInput=no
hw.initialOrientation=portrait
hw.accelerometer=yes
hw.sensors.orientation=yes
hw.device.name=OrbitPlay
hw.device.manufacturer=Orbit
disk.dataPartition.size=$disk
vm.heapSize=$heap
showDeviceFrame=no
skin.name=${w}x${h}
skin.path=_no_skin
image.sysdir.1=system-images/android-35/google_apis_playstore/arm64-v8a/
tag.id=google_apis_playstore
tag.display=Google Play
PlayStore.enabled=true
fastboot.forceColdBoot=yes
CFG
adb start-server
if [[ -n "${5:-}" ]]; then export http_proxy="$5"; fi
exec "$ANDROID_HOME/emulator/emulator" -avd OrbitPlay -port 5582 -no-window -grpc 8582 -grpc-use-token "${gpu_flags[@]}" -accel on -no-snapshot -no-boot-anim -no-metrics -netdelay none -netspeed full
