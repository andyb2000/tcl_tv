#!/usr/bin/env bash
# tcl_tv v0.1.0 - https://github.com/andyb2000/tcl_tv
# Author: Andy Brown (https://github.com/andyb2000) and contributors
# SPDX-License-Identifier: GPL-3.0-or-later
# Remote-control press test (read-only). Records, for a fixed window:
#   - kernel key events from the BLE remote (getevent on its input node)
#   - Bluetooth HID reports as logged by the BT stack (bt_btif bta_hh_le_input_rpt_notify)
#   - signs of late handling: Choreographer skipped frames, input ANRs, InputDispatcher warnings, memory-killer kills
# Then prints a summary (scripts/remote_test_summary.py).
#
# Usage: scripts/remote-test.sh [seconds=90] [label=remote-test]
set -euo pipefail

dur="${1:-90}"
label="${2:-remote-test}"
serial="${ADB_SERIAL:-192.168.55.241:5555}"
repo_root=$(cd "$(dirname "$0")/.." && pwd)
out="$repo_root/local/captures/$(date +%F)/$label-$(date +%H%M%S)"
mkdir -p "$out"
adb_() { adb -s "$serial" "$@"; }

node=$(adb_ shell 'getevent -pl 2>/dev/null' | awk '/add device/{d=$4} /name:.*Fire TV Remote/{print d; exit}' | tr -d '\r')
node="${node:-/dev/input/event5}"

adb_ shell 'date "+%m-%d %H:%M:%S.000"; date +%s; date +%z; cat /proc/uptime' > "$out/clock.txt"
start=$(sed -n 1p "$out/clock.txt" | tr -d '\r')
echo "Recording $dur s from $node (started $start). Press buttons now."

# -tt forces a pty so getevent's output is line-buffered and survives the timeout.
timeout "$dur" adb -s "$serial" shell -tt getevent -lt "$node" > "$out/getevent.txt" 2>/dev/null || true

adb_ shell "logcat -d -v threadtime -T '$start'" \
  | grep -E 'bta_hh_le_input_rpt_notify|Choreographer|InputDispatcher|ANR|Input dispatching timed out|lowmemorykiller|KeyEvent|not responding' \
  > "$out/logcat.txt" || true
adb_ shell "logcat -b events -d -v threadtime -T '$start'" | grep -E 'am_kill|am_anr|am_proc_died' > "$out/events.txt" || true
adb_ shell 'dumpsys activity activities | grep -m1 mResumedActivity' > "$out/foreground.txt" || true

python3 -I "$repo_root/scripts/remote_test_summary.py" "$out"
