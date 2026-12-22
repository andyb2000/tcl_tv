#!/system/bin/sh
# tcl_tv v0.1.0 - https://github.com/andyb2000/tcl_tv
# Author: Andy Brown (https://github.com/andyb2000) and contributors
# SPDX-License-Identifier: GPL-3.0-or-later
#
# TV Helper, shell-user side (docs/adr/0001-tv-helper-app.md). Runs on the TV as the adb `shell` user:
#   - watches every input device (`getevent`), logs key presses and raw IR scancodes, runs rule actions (keys.awk)
#   - closes chosen apps a set time after you leave them (follows `wm_set_resumed_activity` in the event log)
# It only ever runs the fixed actions below, with checked arguments. It opens no network ports.
#
# Usage (on the TV):  sh /data/local/tmp/tvhelper/tvhelper.sh start|stop|restart|status|action <words>
# From a computer:    android/tv-helper/install.sh ...

set -f   # no filename globbing: action words from the rules file are split, never expanded
DIR=${TVHELPER_DIR:-/data/local/tmp/tvhelper}
RULES="$DIR/rules.conf"
LOG="$DIR/tvhelper.log"
PIDF="$DIR/tvhelper.pid"
APP=io.github.andyb2000.tvhelper
LOG_MAX=262144

log() { printf '%s %s\n' "$(date '+%m-%d %H:%M:%S')" "$*" >> "$LOG"; }
rotate() {
    sz=$(stat -c %s "$LOG" 2>/dev/null || echo 0)
    [ "$sz" -gt "$LOG_MAX" ] && mv -f "$LOG" "$LOG.1"
}
# Package/component names only: letters, digits, . _ / $ -
valid_name() { case "$1" in ''|*[!A-Za-z0-9._/\$-]*) return 1 ;; esac; return 0; }

do_action() {
    case "$1" in
        freely)
            case "$2" in
                guide|live|home) am start -n "$APP/.OpenFreelyActivity" --es action "$2" >/dev/null 2>&1 ;;
                *) log "action refused: freely $2" ;;
            esac ;;
        hdmi)
            case "$2" in
                [1-4]) input keyevent "KEYCODE_TV_INPUT_HDMI_$2" >/dev/null 2>&1 & ;;
                *) log "action refused: hdmi $2" ;;
            esac ;;
        key)
            case "$2" in
                KEYCODE_*) case "$2" in *[!A-Z0-9_]*) log "action refused: key $2" ;;
                                        *) input keyevent "$2" >/dev/null 2>&1 & ;; esac ;;
                *) log "action refused: key $2" ;;
            esac ;;
        sleep) input keyevent KEYCODE_SLEEP >/dev/null 2>&1 & ;;
        start) if valid_name "$2"; then am start -n "$2" >/dev/null 2>&1; else log "action refused: start $2"; fi ;;
        log|none) ;;
        *) log "action refused: $*" ;;
    esac
}

load_config() {
    CLOSE_LIST=""; LOG_KEYS=1
    [ -f "$RULES" ] || { log "no rules file at $RULES"; return; }
    while read -r a b c rest; do
        case "$a" in
            close_after)
                if valid_name "$b"; then
                    case "$c" in ''|*[!0-9]*) log "bad close_after seconds: $c" ;; *) CLOSE_LIST="$CLOSE_LIST $b $c" ;; esac
                fi ;;
            log_keys) LOG_KEYS=$b ;;
        esac
    done < "$RULES"
}

watch_keys() {
    getevent -qt 2>/dev/null | awk -v rules="$RULES" -f "$DIR/keys.awk" | while read -r kind rest; do
        case "$kind" in
            ACT) log "action: $rest"; do_action $rest ;;
            LOG) [ "$LOG_KEYS" = 1 ] && log "$rest" ;;
        esac
        rotate
    done
    log "key watcher ended"
}

# Close apps N seconds after they leave the foreground; cancel if they come back first.
watch_foreground() {
    [ -n "$CLOSE_LIST" ] || return 0
    log "close-after:$CLOSE_LIST"
    last=""
    logcat -b events -v raw -T 1 -s wm_set_resumed_activity:I 2>/dev/null | while read -r line; do
        comp=${line#*,}; comp=${comp%%,*}; pkg=${comp%%/*}
        valid_name "$pkg" || continue
        set -- $CLOSE_LIST
        while [ $# -ge 2 ]; do
            tgt=$1; secs=$2; shift 2
            var=$(printf '%s' "$tgt" | tr -c 'A-Za-z0-9' '_')
            eval "tp=\${timer_$var:-}"
            if [ -n "$tp" ] && ! kill -0 "$tp" 2>/dev/null; then tp=""; fi
            if [ "$pkg" = "$tgt" ]; then
                if [ -n "$tp" ]; then kill "$tp" 2>/dev/null; log "close-after: $tgt back in front, not closing"; fi
                eval "timer_$var="
            elif [ "$last" = "$tgt" ] && [ -z "$tp" ]; then
                ( sleep "$secs"; am force-stop "$tgt"; log "close-after: closed $tgt ($secs s after leaving)" ) &
                eval "timer_$var=$!"
                log "close-after: left $tgt for $pkg, closing in $secs s"
            fi
        done
        last=$pkg
    done
    log "foreground watcher ended"
}

running() { [ -f "$PIDF" ] && kill -0 "$(cat "$PIDF")" 2>/dev/null; }

run() {
    echo $$ > "$PIDF"
    rotate
    load_config
    log "started (pid $$), rules $RULES"
    getevent -i 2>/dev/null | grep -E '^add device|^  name:' | while read -r l; do log "input: $l"; done
    watch_foreground &
    watch_keys
}

case "$1" in
    start)
        if running; then echo "TV Helper already running (pid $(cat "$PIDF"))"; exit 0; fi
        [ -f "$DIR/keys.awk" ] || { echo "missing $DIR/keys.awk" >&2; exit 1; }
        setsid nohup sh "$DIR/tvhelper.sh" run >/dev/null 2>&1 < /dev/null &
        sleep 1
        if running; then echo "TV Helper started (pid $(cat "$PIDF"))"; else echo "TV Helper failed to start; see $LOG" >&2; exit 1; fi ;;
    stop)
        if running; then
            pid=$(cat "$PIDF")
            pkill -s "$pid" 2>/dev/null || kill "$pid"
            log "stopped"; echo "TV Helper stopped"
        else
            echo "TV Helper not running"
        fi
        rm -f "$PIDF" ;;
    restart) sh "$0" stop; sh "$0" start ;;
    status)
        if running; then
            pid=$(cat "$PIDF")
            echo "TV Helper running (pid $pid)"
            ps -A -o PID,RSS,NAME -s "$pid" 2>/dev/null || ps -A | grep -E "^shell +($pid) "
        else
            echo "TV Helper not running"
        fi ;;
    run) run ;;
    action) shift; LOG_KEYS=1; do_action "$@"; echo "done: $*" ;;
    *) echo "usage: $0 start|stop|restart|status|action <words>" >&2; exit 2 ;;
esac
