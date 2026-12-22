#!/usr/bin/env bash
# tcl_tv v0.1.0 - https://github.com/andyb2000/tcl_tv
# Author: Andy Brown (https://github.com/andyb2000) and contributors
# SPDX-License-Identifier: GPL-3.0-or-later
# IR key-table dump (read-only). Copies the TV's IR receiver nodes out of the live device tree, so the RC5 table the
# kernel actually uses can be decoded on a PC with scripts/ir_dt_decode.py.
#
# Why: the pulled firmware (firmware/live-*/) only has the standby controller's tables (US/reference NEC sets). The
# UK RC5 table lives in the kernel's boot device tree, which isn't in the pulled partitions, and the Android key map
# for the receiver (/vendor/usr/keylayout/Vendor_3697_Product_0001.kl) is unreadable as shell.
# See docs/ir-codes-2026-12-21.md.
#
# Usage: scripts/ir-dt-dump.sh            (TV at the default address; ADB_SERIAL overrides)
# Output: local/captures/<date>/dt-ir-<time>/ (git-ignored), one directory per node, one file per property.
set -euo pipefail

serial="${ADB_SERIAL:-192.168.55.241:5555}"
repo_root=$(cd "$(dirname "$0")/.." && pwd)
out="$repo_root/local/captures/$(date +%F)/dt-ir-$(date +%H%M%S)"

# Every node that holds an IR key table; its parent is the receiver node (protocol list, wake keys, input name).
# find exits 1 on the many permission-denied nodes elsewhere in the tree: that's expected, not fatal.
tables=$(adb -s "$serial" shell 'find /proc/device-tree/ -name ir_key_table 2>/dev/null; true' | tr -d '\r')
if [ -z "$tables" ]; then
  echo "No ir_key_table found under /proc/device-tree on $serial." >&2
  echo "Check access: adb -s $serial shell ls /proc/device-tree/" >&2
  exit 1
fi

# On Fire OS 8.1.8.6 (2026-12-22) SELinux is Enforcing and the DT property files are labelled u:object_r:sysfs:s0,
# so the shell user can list the nodes but not read them. Check before copying, rather than saving empty files.
first=$(printf '%s\n' "$tables" | head -n1)
if ! adb -s "$serial" shell "cat '$first' >/dev/null 2>&1"; then
  echo "Found the IR key tables, but they can't be read as the adb shell user (SELinux: $(adb -s "$serial" shell getenforce | tr -d '\r'))." >&2
  echo "Nodes present:" >&2
  printf '  %s\n' $tables >&2
  echo >&2
  echo "Map the table from live presses instead (read-only): scripts/input-probe.sh 'MTK Smart TV IR Receiver' 120 ir-map" >&2
  echo "See docs/ir-codes-2026-12-21.md, section 4." >&2
  exit 2
fi
mkdir -p "$out"

nodes=$(printf '%s\n' "$tables" | xargs -n1 dirname | xargs -n1 dirname | sort -u)
for n in $nodes; do
  name=$(printf '%s' "${n#/proc/device-tree/}" | tr '/' '_')
  echo "Copying $n → $name/"
  mkdir -p "$out/$name"
  # toybox tar reads the sysfs files with their real sizes; property files are raw big-endian bytes.
  adb -s "$serial" exec-out "tar -cf - -C '$n' ." | tar -xf - -C "$out/$name"
done

adb -s "$serial" shell 'getprop ro.odm.ir.protocol' | tr -d '\r' > "$out/ro.odm.ir.protocol.txt"
adb -s "$serial" shell 'getevent -i 2>/dev/null' | tr -d '\r' > "$out/getevent-i.txt"

echo
echo "Saved $out"
echo "Decode with: python3 -I scripts/ir_dt_decode.py '$out'"
