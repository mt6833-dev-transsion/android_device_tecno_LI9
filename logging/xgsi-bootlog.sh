#!/system/bin/sh
# XGSI da1adf94cf77
# Continuous logcat capture for early boot debugging. Runs as xgsi_log (root);
# /data/xgsi is primary; /metadata and /cache are fallbacks.

dir=/data/xgsi

logmsg() {
    echo "XGSI: $*" > /dev/kmsg
}

# /data is the primary location. Give it a short head start, then accept
# /metadata or /cache as fallbacks (e.g. when /data fails to mount).
pick_dir() {
    for base in "$@"; do
        [ -d "$base" ] || continue
        mkdir -p "$base/xgsi" 2>/dev/null || continue
        if : > "$base/xgsi/.probe" 2>/dev/null; then
            rm -f "$base/xgsi/.probe"
            echo "$base/xgsi"
            return 0
        fi
    done
    return 1
}

dir=""
i=0
while [ "$i" -lt 120 ]; do
    if [ "$i" -lt 15 ]; then
        dir=$(pick_dir /data)
    else
        dir=$(pick_dir /data /metadata /cache)
    fi
    [ -n "$dir" ] && break
    sleep 1
    i=$((i + 1))
done
if [ -z "$dir" ]; then
    echo "XGSI: bootlog: no writable log directory" > /dev/kmsg
    exit 1
fi

[ -f "$dir/boot.log" ] && mv -f "$dir/boot.log" "$dir/boot.prev.log" 2>/dev/null

{
    echo "===== XGSI continuous boot logcat ====="
    echo "started: $(date)"
    echo "fingerprint: $(getprop ro.build.fingerprint)"
    echo "display_id: $(getprop ro.build.display.id)"
    echo "device: $(getprop ro.product.device) model: $(getprop ro.product.model)"
    echo "build_type: $(getprop ro.build.type) tags: $(getprop ro.build.tags)"
    echo "adb_secure: $(getprop ro.adb.secure) debuggable: $(getprop ro.debuggable)"
    echo "bootreason: sys.boot.reason=$(getprop sys.boot.reason)"
    echo "usb: config=$(getprop sys.usb.config) configfs=$(getprop sys.usb.configfs) state=$(getprop sys.usb.state) adbd=$(getprop init.svc.adbd)"
    echo "kernel: $(cat /proc/version 2>/dev/null)"
    echo "cmdline: $(cat /proc/cmdline 2>/dev/null)"
    echo "----- logcat -b all -----"
} > "$dir/boot.log" 2>/dev/null

logmsg "boot logcat -> $dir/boot.log"

while true; do
    logcat -b all -v threadtime,uid -f "$dir/boot.log" -r 4096 -n 5
    ret=$?
    logmsg "logcat exited (status $ret), restarting in 2s"
    sleep 2
done
