#!/system/bin/sh
MODDIR=${0%/*}
CFG=/data/adb/unityfix
LOG=/storage/emulated/0/unityfix_log.txt
STEP=15     # seconds between checks

####################################
# UnityFix @modulostk [Telegram]
####################################

log() {
    echo "$(date '+%Y-%m-%d %H:%M:%S') $*" >> "$LOG" 2>/dev/null
}

# Values chosen in the WebUI (defaults if nothing was saved).
# They are read again on every check, so a change made in the WebUI
# while the script is watching is never reverted.
load_cfg() {
    MASK=240
    LIBS="libunity.so, libfb.so"
    [ -f "$CFG/mask" ] && MASK=$(cat "$CFG/mask")
    [ -f "$CFG/libs" ] && LIBS=$(cat "$CFG/libs")
    case "$MASK" in
        ''|*[!0-9]*) MASK=240 ;;
    esac
}

apply_all() {
    #Libs names
    for f in /proc/sys/*/sched_lib_name; do
        [ -f "$f" ] && echo "$LIBS" > "$f"
    done
    #cores for the libs
    for f in /proc/sys/*/sched_lib_mask_force; do
        [ -f "$f" ] && echo "$MASK" > "$f"
    done
}

show_state() {
    for f in /proc/sys/*/sched_lib_name /proc/sys/*/sched_lib_mask_force; do
        [ -f "$f" ] && echo "$1 $f = '$(cat "$f" 2>/dev/null)'"
    done
}

# Compare the kernel values with the WebUI ones and fix what changed
check_fix() {
    for f in /proc/sys/*/sched_lib_mask_force; do
        [ -f "$f" ] || continue
        cur=$(cat "$f" 2>/dev/null)
        if [ "$cur" != "$MASK" ]; then
            echo "$MASK" > "$f"
            log "MISMATCH $f: was '$cur', expected '$MASK' -> re-applied (now '$(cat "$f" 2>/dev/null)')"
        fi
    done
    for f in /proc/sys/*/sched_lib_name; do
        [ -f "$f" ] || continue
        cur=$(cat "$f" 2>/dev/null)
        if [ "$cur" != "$LIBS" ]; then
            echo "$LIBS" > "$f"
            log "MISMATCH $f: was '$cur', expected '$LIBS' -> re-applied (now '$(cat "$f" 2>/dev/null)')"
        fi
    done
}

# Apply first: /proc/sys is available right away, while the internal
# storage can take minutes after boot. The game may be launched during
# that window, so do not delay the write until the log path is ready.
load_cfg
BEFORE=$(show_state "Before apply:")
apply_all
AFTER=$(show_state "After apply:")

# Wait (max 2 min) for the internal storage; if it never shows up the log
# is kept in $CFG instead
n=0
while [ ! -d /storage/emulated/0/Android ] && [ "$n" -lt 24 ]; do
    sleep 5
    n=$((n + 1))
done
if [ ! -d /storage/emulated/0/Android ]; then
    mkdir -p "$CFG"
    LOG="$CFG/unityfix_log.txt"
fi

# New log on every boot
: > "$LOG" 2>/dev/null

log "UnityFix started. Expected: mask='$MASK' libs='$LIBS'"
printf '%s\n' "$BEFORE" | while IFS= read -r line; do [ -n "$line" ] && log "$line"; done
log "Values applied"
printf '%s\n' "$AFTER" | while IFS= read -r line; do [ -n "$line" ] && log "$line"; done

# Keep watching for the whole uptime: the values are plain kernel sysctls
# and anything could overwrite them later.
log "Watching (every ${STEP}s)"
while true; do
    sleep "$STEP"
    load_cfg
    check_fix
done
