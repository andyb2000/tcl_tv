#!/usr/bin/env bash
# tcl_tv v0.1.0 - https://github.com/andyb2000/tcl_tv
# Author: Andy Brown (https://github.com/andyb2000) and contributors
# SPDX-License-Identifier: GPL-3.0-or-later
# Input probe (read-only). Records raw key events from one input device on an adb target, so you can see
# exactly what an IR remote, USB IR receiver (FLIRC etc.) or HDMI-CEC delivers, then prints a summary:
# each scancode (MSC_SCAN, the raw IR code) and each key, with counts.
#
# Usage: scripts/input-probe.sh [device-name-regex] [seconds=60] [label=probe]
#   TV IR receiver (default):  scripts/input-probe.sh 'MTK Smart TV IR Receiver' 60 harmony-jvc
#   TV HDMI-CEC keys:          scripts/input-probe.sh 'mediatek,cec' 60 cec
#   Cube USB IR receiver:      ADB_SERIAL=<cube-ip>:5555 scripts/input-probe.sh 'flirc|IR|Receiver' 60 cube-ir
# List device names first with: adb -s <serial> shell getevent -i | grep name
#
# Output: local/captures/<date>/<label>-<time>/getevent.txt (git-ignored).
set -euo pipefail

regex="${1:-MTK Smart TV IR Receiver}"
dur="${2:-60}"
label="${3:-probe}"
serial="${ADB_SERIAL:-192.168.55.241:5555}"
repo_root=$(cd "$(dirname "$0")/.." && pwd)
out="$repo_root/local/captures/$(date +%F)/$label-$(date +%H%M%S)"
mkdir -p "$out"

node=$(adb -s "$serial" shell 'getevent -i 2>/dev/null' | tr -d '\r' \
  | awk -v re="$regex" '/^add device/{d=$4} /^  name:/{n=$0; sub(/^  name: *"/,"",n); sub(/"$/,"",n); if (n ~ re) {print d; exit}}')
if [ -z "$node" ]; then
  echo "No input device matching /$regex/ on $serial. Devices:" >&2
  adb -s "$serial" shell 'getevent -i 2>/dev/null' | grep -E '^add device|name:' >&2
  exit 1
fi

echo "Recording $dur s from $node (/$regex/) on $serial. Press buttons now; note the order you press them in."
# -tt forces a pty so getevent's output is line-buffered and survives the timeout.
timeout "$dur" adb -s "$serial" shell -tt getevent -lt "$node" > "$out/getevent.txt" 2>/dev/null || true

echo "Saved $out/getevent.txt"
echo
echo "Scancodes seen (raw IR/HID codes; any here means the receiver decoded the signal):"
tr -d '\r' < "$out/getevent.txt" | awk '/EV_MSC +MSC_SCAN/ {print $NF}' | sort | uniq -c | sort -rn | head -40
echo
echo "Keys delivered (DOWN events; these reach Android):"
tr -d '\r' < "$out/getevent.txt" | awk '/EV_KEY/ && / DOWN/ {print $(NF-1)}' | sort | uniq -c | sort -rn | head -60
echo
echo "In order (first 80 key downs, with timestamps):"
tr -d '\r[]' < "$out/getevent.txt" | awk '/EV_KEY/ && / DOWN/ {print $1, $(NF-1)}' | head -80
