#!/system/bin/sh
# XGSI da1adf94cf77
# Continuous logcat capture for early boot debugging. Runs as xgsi_log (root);
# only /data/xgsi is writable thanks to the xgsi_log SELinux policy.

dir=/data/xgsi

logmsg() {
    echo "XGSI: $*" > /dev/kmsg
}

i=0
while [ ! -d "$dir" ] || [ ! -w "$dir" ]; do
    if [ "$i" -ge 120 ]; then
        echo "XGSI: bootlog waiting: $dir not ready after 120s" > /dev/kmsg
        exit 1
    fi
    sleep 1
    i=$((i + 1))
done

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
