#!/system/bin/sh
# XGSI da1adf94cf77
# Periodic kernel/log/diagnostic snapshots until boot completes. Runs as
# xgsi_log (root); only /data/xgsi is writable thanks to the xgsi_log policy.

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
    logmsg "snapshots: no writable log directory"
    exit 1
fi

for f in dmesg logcat crash summary diagnostics; do
    [ -f "$dir/$f.log" ] && mv -f "$dir/$f.log" "$dir/$f.prev.log" 2>/dev/null
done

if command -v timeout >/dev/null 2>&1; then
    LIMIT="timeout 5"
else
    LIMIT=""
fi

prop() {
    echo "$1=$(getprop "$1")"
}

write_summary() {
    {
        echo "===== XGSI boot summary ====="
        echo "time: $(date)"
        for p in \
            ro.build.fingerprint ro.build.display.id ro.build.id \
            ro.build.version.release ro.build.version.sdk \
            ro.build.version.security_patch ro.build.date \
            ro.build.type ro.build.tags \
            ro.product.brand ro.product.device ro.product.manufacturer \
            ro.product.model ro.product.name \
            ro.hardware ro.bootloader ro.bootmode ro.baseband \
            ro.boot.hardware ro.boot.bootloader \
            ro.boot.verifiedbootstate \
            ro.adb.secure ro.debuggable ro.secure \
            sys.boot.reason \
            persist.sys.usb.config; do
            prop "$p"
        done
        echo "--- /proc/version ---"
        cat /proc/version 2>/dev/null
        echo "--- /proc/cmdline ---"
        cat /proc/cmdline 2>/dev/null
        echo "--- /proc/bootconfig ---"
        cat /proc/bootconfig 2>/dev/null
    } > "$dir/summary.log" 2>/dev/null
}

write_diagnostics() {
    {
        echo "===== XGSI live diagnostics ====="
        echo "time: $(date)"
        echo "--- /proc/uptime ---"
        cat /proc/uptime 2>/dev/null
        echo "--- /proc/loadavg ---"
        cat /proc/loadavg 2>/dev/null
        echo "--- /proc/meminfo ---"
        cat /proc/meminfo 2>/dev/null
        echo "--- /proc/mounts ---"
        cat /proc/mounts 2>/dev/null
        echo "--- properties ---"
        for p in \
            sys.boot_completed sys.boot.reason \
            init.svc.adbd init.svc.zygote init.svc.surfaceflinger \
            init.svc.bootanim init.svc.servicemanager \
            sys.usb.config sys.usb.configfs sys.usb.controller \
            sys.usb.state sys.usb.ffs.ready sys.usb.ffs.mtp.ready \
            sys.usb.ffs.aio_compat; do
            prop "$p"
        done
    } > "$dir/diagnostics.new" 2>/dev/null && mv -f "$dir/diagnostics.new" "$dir/diagnostics.log"
}

write_summary
logmsg "snapshots -> $dir (dmesg/logcat/crash/summary/diagnostics)"

complained=0
i=0
while [ "$i" -lt 900 ]; do
    if ! $LIMIT dmesg > "$dir/dmesg.new" 2>/dev/null; then
        [ "$complained" -eq 0 ] && logmsg "cannot write $dir - out of space?"
        complained=1
    else
        mv -f "$dir/dmesg.new" "$dir/dmesg.log"
    fi

    if $LIMIT logcat -d -b crash -v threadtime > "$dir/crash.new" 2>/dev/null; then
        mv -f "$dir/crash.new" "$dir/crash.log"
    fi

    # Full logcat snapshot is heavier; refresh every ~5 iterations.
    if [ $((i % 5)) -eq 0 ]; then
        if $LIMIT logcat -d -b all -v threadtime -t 200000 > "$dir/logcat.new" 2>/dev/null; then
            mv -f "$dir/logcat.new" "$dir/logcat.log"
        fi
        write_diagnostics
    fi

    sync
    if [ "$(getprop sys.boot_completed)" = "1" ]; then
        # One last synchronized snapshot after boot completed.
        $LIMIT dmesg > "$dir/dmesg.new" 2>/dev/null && mv -f "$dir/dmesg.new" "$dir/dmesg.log"
        $LIMIT logcat -d -b crash -v threadtime > "$dir/crash.new" 2>/dev/null && mv -f "$dir/crash.new" "$dir/crash.log"
        $LIMIT logcat -d -b all -v threadtime -t 200000 > "$dir/logcat.new" 2>/dev/null && mv -f "$dir/logcat.new" "$dir/logcat.log"
        write_diagnostics
        sync
        logmsg "boot completed; final snapshot saved in $dir"
        break
    fi
    sleep 2
    i=$((i + 1))
done

if [ "$i" -ge 900 ]; then
    logmsg "snapshot loop limit reached without boot_completed"
fi
