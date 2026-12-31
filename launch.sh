#!/bin/bash
set -eu
base="$HOME/Library/Application Support/Orbit15"
export ANDROID_HOME="$base/sdk" ANDROID_SDK_ROOT="$base/sdk" ANDROID_AVD_HOME="$base/avd"
export PATH="$ANDROID_HOME/platform-tools:$PATH"
cd "$base"
dir="$ANDROID_AVD_HOME/OrbitPlay.avd"
mkdir -p "$dir"
printf 'avd.ini.encoding=UTF-8\npath=%s\ntarget=android-35\n' "$dir" > "$ANDROID_AVD_HOME/OrbitPlay.ini"
case "${1:-720}" in
1080) w=1080; h=1920; dpi=420;;
*) w=720; h=1280; dpi=280;;
esac
gpu=host
if [[ "${2:-host}" == software ]]; then gpu=software; fi
raw_disk="${6:-64G}"
raw_gb="${raw_disk%[Gg]}"
if [[ "$raw_gb" =~ ^[0-9]+$ ]]; then
    disk_gb=$((10#$raw_gb))
    if (( disk_gb < 16 )); then disk_gb=16; fi
    if (( disk_gb > 1024 )); then disk_gb=1024; fi
else
    disk_gb=64
fi
disk="${disk_gb}G"
target_bytes=$((disk_gb * 1073741824))
qimg="$ANDROID_HOME/emulator/qemu-img"
raw="$dir/userdata-qemu.img"
qcow="$dir/userdata-qemu.img.qcow2"
if [[ -x "$qimg" && ( -f "$qcow" || -f "$raw" ) ]]; then
    probe="$raw"
    [[ -f "$qcow" ]] && probe="$qcow"
    info=$("$qimg" info "$probe" 2>/dev/null || true)
    cur_bytes=$(printf '%s\n' "$info" | sed -n 's/.*virtual size:.*(\([0-9]*\) bytes).*/\1/p' | head -n1)
    if [[ -n "$cur_bytes" ]]; then
        if (( cur_bytes > target_bytes )); then
            disk="$(((cur_bytes + 1073741823) / 1073741824))G"
        elif (( target_bytes > cur_bytes )); then
            if [[ -f "$qcow" && -f "$raw" ]] && printf '%s\n' "$info" | grep -q 'backing file:.*userdata-qemu\.img'; then
                if "$qimg" commit "$qcow" 2>/dev/null; then
                    rm -f "$qcow"
                fi
            fi
        fi
    fi
fi
cat > "$dir/config.ini" <<CFG
AvdId=OrbitPlay
avd.ini.displayname=Orbit Play
abi.type=arm64-v8a
hw.cpu.arch=arm64
hw.cpu.ncore=${4:-4}
hw.ramSize=${3:-4096}
hw.gpu.enabled=yes
hw.gpu.mode=$gpu
hw.keyboard=yes
hw.dPad=no
hw.mainKeys=no
hw.lcd.width=$w
hw.lcd.height=$h
hw.lcd.density=$dpi
hw.camera.back=none
hw.camera.front=none
hw.audioInput=no
hw.initialOrientation=portrait
hw.accelerometer=yes
hw.sensors.orientation=yes
hw.device.name=OrbitPlay
hw.device.manufacturer=Orbit
disk.dataPartition.size=$disk
vm.heapSize=512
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
exec "$ANDROID_HOME/emulator/emulator" -avd OrbitPlay -port 5582 -no-window -grpc 8582 -grpc-use-token -gpu "$gpu" -accel on -no-snapshot -no-boot-anim -no-metrics -netdelay none -netspeed full
