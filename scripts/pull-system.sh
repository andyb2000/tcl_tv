#!/usr/bin/env bash
# tcl_tv v0.1.0 - https://github.com/andyb2000/tcl_tv
# Author: Andy Brown (https://github.com/andyb2000) and contributors
# SPDX-License-Identifier: GPL-3.0-or-later
# Pull the readable system partitions from the running TV over adb (no root needed).
# Output: firmware/live-<build>/ (git-ignored). Read-only on the TV apart from a temporary
# file list in /data/local/tmp, which is removed afterwards.
#
# `adb pull` aborts on the first root-only file (e.g. /system/build.prop), so instead we list
# the files the shell user can read and stream them with tar.
#
# Usage: scripts/pull-system.sh [adb-serial]
set -euo pipefail

serial="${1:-192.168.55.241:5555}"
adb_() { adb -s "$serial" "$@"; }

build=$(adb_ shell getprop ro.build.display.id | tr -d '\r')
repo_root=$(cd "$(dirname "$0")/.." && pwd)
out="$repo_root/firmware/live-$build"
mkdir -p "$out/rootfs"

echo "Pulling build $build from $serial into $out"
adb_ shell getprop > "$out/getprop.txt"
adb_ shell pm list packages -f -U > "$out/packages.txt"
adb_ shell cat /proc/version > "$out/kernel-version.txt" || true
adb_ shell zcat /proc/config.gz > "$out/kernel-config.txt" 2>/dev/null || rm -f "$out/kernel-config.txt"

list=/data/local/tmp/pull-system.lst
adb_ shell "find /system/ /system_ext/ /vendor/ /product/ /odm/ -type f 2>/dev/null \
  | while read -r f; do [ -r \"\$f\" ] && echo \"\$f\" || echo \"\$f\" >&2; done > $list" \
  2> "$out/unreadable.txt"
echo "$(adb_ shell wc -l < /dev/null "$list" | awk '{print $1}') readable files," \
     "$(wc -l < "$out/unreadable.txt") root-only (listed in unreadable.txt)"

adb_ exec-out "tar -cf - -T $list 2>/dev/null" | tar -xf - -C "$out/rootfs"
adb_ shell rm -f "$list"

# Inventory of what came back, for diffing between builds.
(cd "$out/rootfs" && find . -type f -print0 | sort -z | xargs -0 sha256sum > ../manifest.sha256)
echo "Done: $(wc -l < "$out/manifest.sha256") files, $(du -sh "$out/rootfs" | cut -f1)"
