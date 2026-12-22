#!/usr/bin/env bash
# tcl_tv v0.1.0 - https://github.com/andyb2000/tcl_tv
# Author: Andy Brown (https://github.com/andyb2000) and contributors
# SPDX-License-Identifier: GPL-3.0-or-later
# Lightweight memory/process snapshot of the TV (read-only).
# Usage: scripts/snapshot.sh <label> [outdir]
# Writes <outdir>/<label>/ and prints a short summary. Default outdir: local/captures/<today>/snapshots
set -euo pipefail

label="${1:?label required}"
serial="${ADB_SERIAL:-192.168.55.241:5555}"
repo_root=$(cd "$(dirname "$0")/.." && pwd)
out="${2:-$repo_root/local/captures/$(date +%F)/snapshots}/$label"
mkdir -p "$out"
adb_() { timeout 90 adb -s "$serial" "$@"; }

adb_ shell 'date; uptime; cat /proc/meminfo' > "$out/proc-meminfo.txt"
adb_ shell 'dumpsys -t 60 meminfo' > "$out/dumpsys-meminfo.txt"
adb_ shell 'dumpsys activity activities | grep -E "mResumedActivity|topResumedActivity" | head -2' > "$out/foreground.txt"
adb_ shell 'ps -A -o PID,USER,RSS,NAME' > "$out/ps.txt"
adb_ shell 'logcat -b events -d -t 400' > "$out/events-tail.txt"

kb() { awk -v k="$1" '$1==k":"{print int($2/1024)}' "$out/proc-meminfo.txt"; }
echo "== $label  ($(sed -n 1p "$out/proc-meminfo.txt"))"
echo "foreground: $(sed -E 's/.*ActivityRecord\{[^ ]+ [^ ]+ ([^ ]+).*/\1/' "$out/foreground.txt" | head -1)"
echo "MemAvailable $(kb MemAvailable) MB | MemFree $(kb MemFree) MB | Cached $(kb Cached) MB | Swap used $(( $(kb SwapTotal) - $(kb SwapFree) )) MB"
echo "-- top 12 by PSS"
sed -n '/Total PSS by process/,/^$/p' "$out/dumpsys-meminfo.txt" | sed -n '2,13p'
echo "-- broadcast/HbbTV/Freely-related processes (RSS MB)"
awk 'NR>1 && $4 ~ /vewd|livetv|tis|freely|mheg|dtv|mediatek\.tv|channelscan|opapp|fvp/ {printf "  %5d  %s\n", $3/1024, $4}' "$out/ps.txt"
echo "-- memory-killer kills in recent event log: $(grep -c -E 'am_kill|lmk' "$out/events-tail.txt" || true)"
