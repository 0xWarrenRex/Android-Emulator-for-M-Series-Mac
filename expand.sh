#!/bin/bash
# Only called on a private APFS clone. Never start the active AVD here.
set -euo pipefail
umask 077
export PATH=/usr/bin:/bin:/usr/sbin:/sbin LC_ALL=C
base=$1
stage=$2
size=$3
[[ "$stage" == "$base"/avd/* && ${stage##*/} == .growing-* && "$size" =~ ^[0-9]{2,4}$ ]]
(( size>=16 && size<=1024 ))
cd "$stage"
export ANDROID_HOME="$base/sdk" ANDROID_SDK_ROOT="$base/sdk" ANDROID_AVD_HOME="$stage"
sdk="$ANDROID_HOME"
emu="$sdk/emulator/emulator"
adb="$sdk/platform-tools/adb"
q="$sdk/emulator/qemu-img"
dir="$stage/OrbitPlay.avd"
disk="$dir/userdata-qemu.img"
id="OrbitGrow$$"
port=5584
serial=emulator-$port
pid=
step(){ echo "STEP $*"; }
fail(){ echo "ERROR $*"; exit 1; }
dev(){ /usr/bin/perl -e 'alarm 30; exec @ARGV' "$adb" -s "$serial" "$@"; }
ours(){ [[ "$(dev emu avd name 2>/dev/null | tr -d '\r' | head -1)" == "$id" ]]; }
cleanup(){
    if [[ -n "$pid" ]] && kill -0 "$pid" 2>/dev/null;then
        kill -TERM "$pid" 2>/dev/null || true
        wait "$pid" || true
    fi
}
trap cleanup EXIT
trap 'exit 1' INT TERM HUP
stop(){
    ours || fail "测试设备连接中断"
    dev shell sync
    dev emu kill >/dev/null
    for i in {1..45};do
        if ! kill -0 "$pid" 2>/dev/null;then
            wait "$pid" || true
            pid=
            [[ ! -e "$dir/hardware-qemu.ini.lock" ]] || fail "设备未完全关闭"
            return
        fi
        sleep 1
    done
    fail "等待测试设备关闭超时"
}
boot(){
    local mode=$1
    local args=(-no-metrics)
    if [[ "$mode" == userdebug ]];then args+=(-sysdir "$stage/arm64-v8a");fi
    if dev emu avd name >/dev/null 2>&1;then fail "维护端口 5584 已占用";fi
    "$emu" -avd "$id" -port "$port" -grpc 8584 -grpc-use-token -no-window -no-audio \
        -camera-front none -camera-back none -no-snapshot -no-boot-anim -gpu host -accel on \
        -network-user-mode-options restrict=on "${args[@]}" >boot.log 2>&1 &
    pid=$!
    for i in {1..180};do
        kill -0 "$pid" 2>/dev/null || fail "维护设备启动失败，请检查剩余空间和 SDK"
        if [[ "$(dev shell getprop sys.boot_completed 2>/dev/null || true)" == 1 ]];then
            ours || fail "维护设备标识不匹配"
            [[ "$(dev shell getprop ro.build.type)" == "$mode" ]] || fail "维护系统不匹配"
            [[ "$(dev shell getprop sys.boot.reason)" != *factory_reset* ]] || fail "副本被系统重置，已取消"
            return
        fi
        sleep 1
    done
    fail "启动超时，已保留原设备"
}
inventory(){
    local tag=$1
    local aid
    aid=$(dev shell settings get secure android_id)
    [[ "$aid" =~ ^[0-9a-f]{1,16}$ ]] || fail "无法核对设备标识"
    echo "$aid" > "$tag"
    dev shell pm list packages -U --show-versioncode | sort >> "$tag"
    # The package manager must have finished scanning before comparison.
    grep -q '^package:android ' "$tag" || fail "应用清单不完整"
    grep -q '^package:com.android.vending ' "$tag" || fail "Play 系统未就绪"
    dev shell dumpsys package packages | awk '
        /^  Package \[/ {app=$2}
        /User 0: ceDataInode=/ && /installed=true/ {print app,$3,$4}
    ' | sort > "$tag.inodes"
    [[ -s "$tag.inodes" ]] || fail "无法核对应用数据目录"
}
check_chain(){
    local f info
    for f in userdata-qemu.img encryptionkey.img cache.img;do
        [[ -e "$dir/$f.qcow2" ]] || continue
        info=$("$q" info --output=json "$dir/$f.qcow2")
        [[ "$info" == *"\"backing-filename\": \"$f\""* ]] || fail "不支持外部磁盘链"
        "$q" check "$dir/$f.qcow2" >/dev/null || fail "磁盘一致性检查失败"
        info=$("$q" info --output=json "$dir/$f")
        [[ "$info" != *'"backing-filename"'* ]] || fail "数据盘引用了外部镜像"
    done
}
play="$sdk/system-images/android-35/google_apis_playstore/arm64-v8a"
grep -q '^ro.system.build.fingerprint=.*/12592187:user/' "$play/build.prop" || fail "当前仅支持已验证的 Android 15 Play ARM64 r9 镜像"
grep -Eq '^image.sysdir.1 *= *system-images/android-35/google_apis_playstore/arm64-v8a/?$' "$dir/config.ini" || fail "系统镜像配置不匹配"
if grep -Eiq '^(disk\..*\.path|sdcard\.path|image\.sysdir\.[2-9]) *=' "$dir/config.ini";then fail "不支持外接磁盘";fi
step "检查虚拟磁盘与可用空间…"
check_chain
info=$("$q" info --output=json "$disk")
fmt=$(echo "$info"|awk -F'"' '/"format":/{print $4;exit}')
[[ "$fmt" == raw || "$fmt" == qcow2 ]] || fail "数据盘格式不受支持"
old=$(echo "$info"|awk -F'[: ,]+' '/"virtual-size":/{print $3}')
[[ "$old" =~ ^[0-9]+$ ]] && (( old < size*1073741824 )) || fail "所选容量必须大于原容量"
[[ "$("$q" info --output=json "$disk.qcow2")" == *"\"virtual-size\": $old,"* ]] || fail "磁盘层容量不一致"
mkdir -p "$base/maintenance"
archive="$base/maintenance/arm64-v8a-35_r09.zip"
digest=d2e7c6076e5df54d3677605a324daf9edf813b2808c216bdb1687f6b2b6aed99
verify(){ [[ "$(shasum -a 256 "$1" | cut -d' ' -f1)" == "$digest" ]]; }
if [[ ! -f "$archive" ]] || ! verify "$archive";then
    step "正在从 Google 下载维护镜像（约 1.78 GB）…"
    curl -q -fsSL --proto '=https' --proto-redir '=https' --retry 2 --connect-timeout 20 --max-time 1800 \
      https://dl.google.com/android/repository/sys-img/google_apis/arm64-v8a-35_r09.zip -o image.zip || fail "维护镜像下载失败"
    verify image.zip || fail "维护镜像校验失败"
    mv image.zip "$archive"
fi
step "解压已校验的维护镜像…"
unzip -q "$archive" 'arm64-v8a/*' -x '*/data/*'
printf 'avd.ini.encoding=UTF-8\npath=%s\ntarget=android-35\n' "$dir" >"$id.ini"
cp "$dir/config.ini" original.ini
sed -i '' "s/^AvdId=.*/AvdId=$id/" "$dir/config.ini"
step "在正式系统中记录设备与应用清单…"
boot user
inventory before
stop
step "扩大副本的虚拟磁盘…"
[[ "$(df -k "$stage" | awk 'END{print $4}')" -gt $(((3 + size / 32) * 1048576)) ]] || fail "Mac 空间不足，已取消"
"$q" resize -f "$fmt" "$disk" "${size}G" >/dev/null
"$q" resize -f qcow2 "$disk.qcow2" "${size}G" >/dev/null
sed -i '' "s/^disk.dataPartition.size.*/disk.dataPartition.size=${size}G/" "$dir/config.ini"
step "在维护系统中扩展安卓文件系统…"
boot userdebug
ours || fail "维护设备标识不匹配"
dev root >/dev/null
sleep 2
for i in {1..20};do
    if [[ "$(dev shell id -u 2>/dev/null || true)" == 0 ]];then break;fi
    sleep 1
done
ours && [[ "$(dev shell id -u)" == 0 ]] || fail "维护系统未就绪"
block=$(dev shell cat /proc/mounts | awk '$2=="/data" && $3=="ext4" {print $1}')
[[ "$block" =~ ^/dev/block/dm-[0-9]+$ ]] || fail "不支持此安卓文件系统"
[[ "$(dev shell blockdev --getsize64 "$block")" == "$((size*1073741824))" ]] || fail "安卓分区大小异常"
dev shell /system/bin/resize2fs "$block" >/dev/null || fail "文件系统扩容失败"
dev shell sync
dev unroot >/dev/null
sleep 3
stop
step "切回正式系统，核对容量、应用和数据目录…"
boot user
inventory after
cmp -s before after && cmp -s before.inodes after.inodes || fail "应用、数据目录或设备标识变化，已取消切换"
total=$(dev shell df -k /data | awk 'END{print $2}')
[[ "$total" =~ ^[0-9]+$ ]] && (( total >= size*1048576*94/100 && total <= size*1048576 )) || fail "安卓实际容量不达标"
stop
check_chain
sed "s/^disk.dataPartition.size.*/disk.dataPartition.size=${size}G/" original.ini >"$dir/config.ini"
touch verified
