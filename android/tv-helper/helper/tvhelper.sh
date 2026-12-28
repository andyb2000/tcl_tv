#!/system/bin/sh
# tcl_tv v0.1.0 - https://github.com/andyb2000/tcl_tv
# Author: Andy Brown (https://github.com/andyb2000) and contributors
# SPDX-License-Identifier: GPL-3.0-or-later
#
# TV Helper, shell-user side (docs/adr/0001-tv-helper-app.md). Runs on the TV as the adb `shell` user:
#   - watches every input device (`getevent`), logs key presses and raw IR scancodes, runs rule actions (keys.awk)
#   - closes chosen apps a set time after you leave them (follows `wm_set_resumed_activity` in the event log)
#   - keeps chosen apps' background services running (`keep_alive` rules): starts them again when they're gone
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

# True when the TV is showing an HDMI input.
on_hdmi() {
    dumpsys activity activities 2>/dev/null | grep -m1 mResumedActivity \
        | grep -q 'inputpreference.player.PassthroughPlayerActivity'
}
awake() { dumpsys power 2>/dev/null | grep -q 'mWakefulness=Awake'; }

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
        toggle)
            # On an HDMI input → Freely live TV; anywhere else → HDMI n. One remote key flips between the two.
            case "$2" in
                [1-4]) if on_hdmi; then
                           log "toggle: on HDMI, to Freely"; do_action freely live
                       else
                           log "toggle: to HDMI $2"; do_action hdmi "$2"
                       fi ;;
                *) log "action refused: toggle $2" ;;
            esac ;;
        key)
            case "$2" in
                KEYCODE_*) case "$2" in *[!A-Z0-9_]*) log "action refused: key $2" ;;
                                        *) input keyevent "$2" >/dev/null 2>&1 & ;; esac ;;
                *) log "action refused: key $2" ;;
            esac ;;
        sleep) input keyevent KEYCODE_SLEEP >/dev/null 2>&1 & ;;
        start)
            # start <pkg/.Activity> [key=value ...]: each key=value is passed to the app as a text extra
            if valid_name "$2"; then
                comp=$2; shift 2; ex=""
                for kv in "$@"; do
                    if [ "${kv#*=}" != "$kv" ] && valid_name "${kv%%=*}" && valid_name "${kv#*=}"; then
                        ex="$ex --es ${kv%%=*} ${kv#*=}"
                    else log "action refused: start $comp $kv"; return; fi
                done
                am start -n "$comp" $ex >/dev/null 2>&1
            else log "action refused: start $2"; fi ;;
        stop) if valid_name "$2" && [ "${2#*/}" = "$2" ]; then am force-stop "$2" >/dev/null 2>&1
              else log "action refused: stop $2"; fi ;;
        log|none) ;;
        *) log "action refused: $*" ;;
    esac
}

# Run a chain of actions separated by " + ". "after N <action>" waits N seconds (1-30) first, without holding up the rest.
run_actions() {
    cur=""
    for w in "$@" +; do
        if [ "$w" = + ]; then
            if [ -n "$cur" ]; then
                set -- $cur
                if [ "$1" = after ]; then
                    case "$2" in [1-9]|[12][0-9]|30) n=$2; shift 2; ( sleep "$n"; do_action "$@" ) & ;;
                                 *) log "action refused: after $2" ;; esac
                else
                    do_action "$@"
                fi
            fi
            cur=""
        else
            cur="$cur $w"
        fi
    done
}

load_config() {
    CLOSE_LIST=""; LOG_KEYS=1; KEEP_EVERY=240
    [ -f "$RULES" ] || { log "no rules file at $RULES"; return; }
    while read -r a b c rest; do
        case "$a" in
            close_after)
                if valid_name "$b"; then
                    case "$c" in ''|*[!0-9]*) log "bad close_after seconds: $c" ;; *) CLOSE_LIST="$CLOSE_LIST $b $c" ;; esac
                fi ;;
            log_keys) LOG_KEYS=$b ;;
            keep_every) case "$b" in [1-9][0-9]|[1-9][0-9][0-9]) KEEP_EVERY=$b ;; *) log "bad keep_every (10-999): $b" ;; esac ;;
            keep_alive) if ! valid_name "$b" || ! valid_name "$c" || [ -z "$rest" ]; then log "bad keep_alive rule: $b $c"; fi ;;
        esac
    done < "$RULES"
}

watch_keys() {
    getevent -qt 2>/dev/null | awk -v rules="$RULES" -f "$DIR/keys.awk" | while read -r kind rest; do
        case "$kind" in
            ACT) log "action: $rest"; ( run_actions $rest ) & ;;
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
    # Timers are never killed (killing a sleeping timer subshell took the whole helper down when its sleep ended).
    # Each timer has a ticket; coming back changes the ticket, and a timer whose ticket has changed does nothing.
    last=""; n=0
    logcat -b events -v raw -T 1 -s wm_set_resumed_activity:I 2>/dev/null | while read -r line; do
        comp=${line#*,}; comp=${comp%%,*}; pkg=${comp%%/*}
        valid_name "$pkg" || continue
        set -- $CLOSE_LIST
        while [ $# -ge 2 ]; do
            tgt=$1; secs=$2; shift 2
            tf="$DIR/.timer_$(printf '%s' "$tgt" | tr -c 'A-Za-z0-9' '_')"
            if [ "$pkg" = "$tgt" ]; then
                if [ -s "$tf" ]; then : > "$tf"; log "close-after: $tgt back in front, not closing"; fi
            elif [ "$last" = "$tgt" ] && [ ! -s "$tf" ]; then
                n=$((n + 1)); ticket="$$.$n"; echo "$ticket" > "$tf"
                ( sleep "$secs"
                  if [ "$(cat "$tf" 2>/dev/null)" = "$ticket" ]; then
                      : > "$tf"; am force-stop "$tgt"; log "close-after: closed $tgt ($secs s after leaving)"
                  fi ) &
                log "close-after: left $tgt for $pkg, closing in $secs s"
            fi
        done
        last=$pkg
    done
    log "foreground watcher ended"
}

# Act on HDMI-CEC messages from other devices. Rule: cec <source logical address> <opcode> <action...>
# e.g. "cec 4 0d hdmi 1": a Fire TV Cube (playback device 4) sends <Text View On> (0x0D) when it gets a Home press
# and wants the TV; the TV itself refuses to switch (it reclaims active source), so the helper switches instead.
# Amazon's CEC agent logs every received message (main buffer). grep passes on only the messages that have a rule: each
# one the shell handles costs ~0.2 s, and the burst of 40+ when the TV and a device wake put this loop ~27 s behind.
# Don't use logcat's own -e regex: it costs 1.5-3 ms per log line on this TV, so it fell ~11 s behind a busy wake-up log.
# Skipped when the TV isn't awake or is already on an HDMI input; at most once per 5 s.
cec_regex() {
    alt=""
    while read -r k rsrc rop act; do
        [ "$k" = cec ] || continue
        case "$rsrc" in [0-9A-Fa-f]) ;; *) log "bad cec source: $rsrc"; continue ;; esac
        case "$rop" in [0-9A-Fa-f]|[0-9A-Fa-f][0-9A-Fa-f]) ;; *) log "bad cec opcode: $rop"; continue ;; esac
        alt="$alt${alt:+|}$(printf '0x0?(%x|%X); Destination: 0x0[0Ff]; Opcode: 0x(%02x|%02X);' "0x$rsrc" "0x$rsrc" "0x$rop" "0x$rop")"
    done < "$RULES"
    [ -n "$alt" ] && printf 'Received message: Source: (%s)' "$alt"
}
watch_cec() {
    grep -q '^cec ' "$RULES" 2>/dev/null || return 0
    log "cec rules: $(grep '^cec ' "$RULES" | tr '\n' ';')"
    regex=$(cec_regex)
    [ -n "$regex" ] || return 0
    lastfire=0
    logcat -b main -v raw -T 1 2>/dev/null | grep --line-buffered -E "$regex" \
    | while read -r line; do
        src=${line#*Source: 0x}; src=${src%%;*}
        op=${line#*Opcode: 0x}; op=${op%%;*}
        case "$src$op" in *[!0-9A-Fa-f]*) continue ;; esac
        src=$(printf '%x' "0x$src"); op=$(printf '%02x' "0x$op")
        grep '^cec ' "$RULES" | while read -r _ rsrc rop act; do
            [ "$(printf '%x' "0x$rsrc" 2>/dev/null)" = "$src" ] || continue
            [ "$(printf '%02x' "0x$rop" 2>/dev/null)" = "$op" ] || continue
            now=$(date +%s)
            if [ $((now - lastfire)) -lt 5 ]; then continue; fi
            if ! awake; then log "cec $src $op: TV not awake, ignored"; continue; fi
            if on_hdmi; then log "cec $src $op: already on HDMI, ignored"; continue; fi
            log "cec $src $op: action: $act"
            ( run_actions $act ) &
            echo "$now" > "$DIR/.cec_last"
        done
        [ -f "$DIR/.cec_last" ] && lastfire=$(cat "$DIR/.cec_last")
    done
    log "cec watcher ended"
}

# True when the app's service is really running. A live process isn't enough: it can be there with its service stopped.
# Service "-" checks the process only.
keep_up() {
    [ -n "$(pidof "$1")" ] || return 1
    [ "$2" = - ] && return 0
    dumpsys activity services "$1" 2>/dev/null | awk -v a="/$2}" -v b="/${2#"$1"}}" '
        /ServiceRecord\{/ { p = index($0, a) || index($0, b) }
        p && /app=ProcessRecord/ { f = 1 }
        END { exit !f }'
}

# Rule: keep_alive <package> <service class|-> <action...>. The shell user can't change an app's memory priority, so an
# app can still be killed; this notices and runs the action to start it again. Android usually restarts a killed service
# by itself within seconds, so a missing one is checked again after 15 s first.
# At most 3 starts per app in any hour, working or not: reloading an app the TV has no memory for makes things worse.
# State file per app: the times of its last 3 starts (oldest first), its last pid (0 = none), the last note logged.
watch_keep() {
    grep -q '^keep_alive ' "$RULES" 2>/dev/null || return 0
    log "keep_alive: checking every $KEEP_EVERY s: $(grep '^keep_alive ' "$RULES" | while read -r _ p _; do printf '%s ' "$p"; done)"
    while :; do
        if awake; then
            grep '^keep_alive ' "$RULES" | while read -r _ pkg svc act; do
                if ! valid_name "$pkg" || ! valid_name "$svc" || [ -z "$act" ]; then continue; fi
                kf="$DIR/.keep_$pkg"; t1=0; t2=0; t3=0; old=0; note=-
                [ -f "$kf" ] && read -r t1 t2 t3 old note < "$kf"
                if keep_up "$pkg" "$svc"; then
                    pid=$(pidof "$pkg"); pid=${pid%% *}
                    [ "$pid" = "$old" ] || log "keep_alive: $pkg running (pid $pid, was $old)"
                    echo "$t1 $t2 $t3 $pid -" > "$kf"; continue
                fi
                now=$(date +%s)
                if [ $((now - t1)) -lt 3600 ]; then
                    [ "$note" = limit ] || log "keep_alive: $pkg not running, but started 3 times in the last hour; waiting"
                    echo "$t1 $t2 $t3 $old limit" > "$kf"; continue
                fi
                if pm list packages -d "$pkg" 2>/dev/null | grep -qx "package:$pkg"; then
                    [ "$note" = disabled ] || log "keep_alive: $pkg is disabled, leaving it alone"
                    echo "$t1 $t2 $t3 $old disabled" > "$kf"; continue
                fi
                sleep 15
                if keep_up "$pkg" "$svc" || ! awake; then continue; fi
                log "keep_alive: $pkg not running, starting it"
                echo "$t2 $t3 $(date +%s) $old -" > "$kf"
                run_actions $act < /dev/null
            done
        fi
        rotate
        sleep "$KEEP_EVERY"
    done
}

# Running = the saved pid is alive *and* is this script (after a reboot the old pid can belong to something else).
running() {
    [ -f "$PIDF" ] || return 1
    p=$(cat "$PIDF")
    kill -0 "$p" 2>/dev/null || return 1
    case "$(tr '\0' ' ' < "/proc/$p/cmdline" 2>/dev/null)" in *tvhelper.sh*) return 0 ;; esac
    return 1
}

run() {
    echo $$ > "$PIDF"
    set +f; rm -f "$DIR"/.timer_* "$DIR"/.cec_last "$DIR"/.keep_*; set -f   # drop timer tickets left by an earlier run
    for s in HUP INT TERM PIPE QUIT USR1 USR2; do trap "log 'got SIG$s, exiting'; exit 1" "$s"; done
    trap 'log "helper exiting"' EXIT
    rotate
    load_config
    log "started (pid $$), rules $RULES"
    getevent -i 2>/dev/null | grep -E '^add device|^  name:' | while read -r l; do log "input: $l"; done
    watch_foreground &
    watch_cec &
    watch_keep &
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
        fi
        grep '^keep_alive ' "$RULES" 2>/dev/null | while read -r _ pkg svc _; do
            if keep_up "$pkg" "$svc" < /dev/null; then
                p=$(pidof "$pkg"); p=${p%% *}
                echo "keep_alive: $pkg running (pid $p, memory priority $(cat "/proc/$p/oom_score_adj"); lower is safer, 900+ goes first)"
            else echo "keep_alive: $pkg NOT running"; fi
        done ;;
    run) run ;;
    action) shift; LOG_KEYS=1; run_actions "$@"; wait; echo "done: $*" ;;
    *) echo "usage: $0 start|stop|restart|status|action <words>" >&2; exit 2 ;;
esac
