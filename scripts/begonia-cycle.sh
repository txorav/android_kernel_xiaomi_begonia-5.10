#!/bin/sh
# SPDX-License-Identifier: GPL-2.0
here=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd) || exit 1
root=$(CDPATH= cd -- "$here/../.." && pwd) || exit 1
checker="$here/begonia-pstore.py"
z=$1
boot_wait=${2:-40}
if [ -z "$z" ] || [ ! -f "$z" ]; then
    echo "Usage: $0 /path/to/kernel.zip [boot-window-seconds]"
    exit 2
fi
case "$boot_wait" in ''|*[!0-9]*) echo "Invalid boot window"; exit 2;; esac
case "$(basename "$z")" in *[!a-zA-Z0-9._-]*) echo "Unsafe ZIP basename"; exit 2;; esac
kernel_bytes=$(unzip -p "$z" Image.gz-dtb 2>/dev/null | wc -c | tr -d ' ')
zip_hash=$(unzip -p "$z" Image.gz-dtb 2>/dev/null | sha256sum | awk '{print $1}')
if [ "$kernel_bytes" -le 0 ] || [ -z "$zip_hash" ]; then
    echo ">>> ZIP has no readable Image.gz-dtb"
    exit 2
fi
log_dir="$root/boot-attempt-logs/$(basename "$z" .zip)-$(date +%Y%m%d-%H%M%S)"
mkdir -p "$root/boot-attempt-logs" && mkdir "$log_dir" || exit 1
echo ">>> saving boot-attempt logs to $log_dir"
echo ">>> waiting for recovery"
adb wait-for-recovery || exit 1
adb pull /sys/fs/pstore "$log_dir/before" || exit 1
python3 "$checker" "$z" "$log_dir/before" > "$log_dir/expected.txt" || exit 1
adb push "$z" /tmp/ >/dev/null || exit 1
# OrangeFox can mount a firmware tmpfs beneath the vendor partition.
# Release that child before recovery tries to unmount its parent.
adb shell 'if grep -q " /vendor/firmware tmpfs " /proc/mounts; then umount /vendor/firmware; fi' || exit 1
adb shell "twrp install /tmp/$(basename "$z")"
boot_bytes=$(adb exec-out 'dd if=/dev/block/platform/bootdevice/by-name/boot bs=1 skip=8 count=4 2>/dev/null' | od -A n -t u4 | tr -d ' ')
boot_hash=$(adb exec-out "dd if=/dev/block/platform/bootdevice/by-name/boot bs=1 skip=2048 count=$kernel_bytes 2>/dev/null" | sha256sum | awk '{print $1}')
if [ "$boot_bytes" = "$kernel_bytes" ] && [ "$boot_hash" = "$zip_hash" ]; then
    echo ">>> FLASHED OK ($boot_bytes bytes, SHA-256 $boot_hash)"
else
    adb pull /tmp/recovery.log "$log_dir/recovery.log" >/dev/null
    echo ">>> FLASH CHECK FAILED (boot=$boot_bytes zip=$kernel_bytes hash=$boot_hash expected=$zip_hash)"
    exit 1
fi
adb reboot || exit 1
echo ">>> boot window: wait $boot_wait s"
sleep "$boot_wait" || exit 1
echo ">>> If stuck, return to OrangeFox via Power and Vol+. Leave Android running if it opens."
while :; do
    case "$(adb get-state 2>/dev/null)" in
        recovery) break ;;
        device)
            if [ "$(adb shell getprop sys.boot_completed | tr -d '\r')" = 1 ]; then
                adb shell cat /proc/version > "$log_dir/android-version.txt" || exit 1
                expected=$(sed 's/^Expected //' "$log_dir/expected.txt")
                if [ -z "$expected" ] || [ "$(tr -d '\r' < "$log_dir/android-version.txt")" != "$expected" ]; then
                    echo ">>> Android booted but the running build did not match"
                    exit 3
                fi
                echo ">>> Android reports boot complete on the matching build"
                exit 0
            fi ;;
    esac
    sleep 4
done
for i in 1 2 3 4 5 6 7 8; do sleep 4; adb shell true 2>/dev/null && break; done
adb shell 'ls -la /sys/fs/pstore' > "$log_dir/pstore-list.txt" 2>&1
adb pull /sys/fs/pstore "$log_dir/pstore" || exit 1
python3 "$checker" "$z" "$log_dir/before" "$log_dir/pstore" > "$log_dir/comparison.txt"
result=$?
cat "$log_dir/comparison.txt"
exit "$result"
