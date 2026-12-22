#!/usr/bin/env bash
# tcl_tv v0.1.0 - https://github.com/andyb2000/tcl_tv
# Author: Andy Brown (https://github.com/andyb2000) and contributors
# SPDX-License-Identifier: GPL-3.0-or-later
# Collect a privacy-safe hardware/software summary of a Fire OS TV (read-only) and print it as Markdown,
# ready to paste into a GitHub issue or a devices/<model>.md page.
#
# It reads system properties, /proc/cpuinfo, /proc/meminfo, storage, input device names and the
# memory-killer settings. It does NOT collect serial numbers, MAC addresses, IP addresses, account or
# device names, or logs. Read the output before you post it anyway.
#
# Usage: ADB_SERIAL=<tv-ip>:5555 scripts/collect-specs.sh > my-tv.md
#        (or leave ADB_SERIAL unset if `adb devices` shows only one device)
set -euo pipefail

if [ -n "${ADB_SERIAL:-}" ]; then
  adb_() { adb -s "$ADB_SERIAL" "$@"; }
else
  adb_() { adb "$@"; }
fi
sh_() { adb_ shell "$@" 2>/dev/null | tr -d '\r'; }
prop() { sh_ getprop "$1"; }

row() { printf '| %s | %s |\n' "$1" "${2:-?}"; }

cores=$(sh_ 'grep -c ^processor /proc/cpuinfo')
parts=$(sh_ 'grep "CPU part" /proc/cpuinfo' | awk '{print $NF}' | sort | uniq -c | awk '{printf "%s×%s ", $1, $2}')
hw=$(sh_ 'grep -m1 -i ^Hardware /proc/cpuinfo' | cut -d: -f2- | sed 's/^ *//')
memtotal=$(sh_ 'grep ^MemTotal /proc/meminfo' | awk '{printf "%.2f GB (%s kB)", $2/1048576, $2}')
swaptotal=$(sh_ 'grep ^SwapTotal /proc/meminfo' | awk '{printf "%d MB", $2/1024}')
memavail=$(sh_ 'grep ^MemAvailable /proc/meminfo' | awk '{printf "%d MB", $2/1024}')
data=$(sh_ 'df -h /data' | awk 'NR==2 {print $2 " total, " $5 " used"}')
uptime_s=$(sh_ 'cut -d. -f1 /proc/uptime')
kernel=$(sh_ 'cat /proc/version' | awk '{print $3}')

cat <<EOF
## $(prop ro.product.manufacturer) $(prop ro.product.model) ($(prop ro.product.oemmodel))

| Property | Value |
|---|---|
EOF
row "TV model (\`ro.product.oemmodel\`)" "\`$(prop ro.product.oemmodel)\`"
row "Brand / manufacturer" "$(prop ro.product.brand) / $(prop ro.product.manufacturer)"
row "Fire TV model (\`ro.product.model\`)" "\`$(prop ro.product.model)\`"
row "Device codename (\`ro.product.device\`)" "\`$(prop ro.product.device)\`"
row "Fire OS version" "$(prop ro.build.mktg.fireos) (\`ro.build.version.fireos\` = $(prop ro.build.version.fireos))"
row "Android version / SDK" "$(prop ro.build.version.release) / $(prop ro.build.version.sdk)"
row "Build" "\`$(prop ro.build.display.id)\`"
row "Security patch" "$(prop ro.build.version.security_patch)"
row "SoC (\`ro.hardware\` / \`ro.board.platform\`)" "\`$(prop ro.hardware)\` / \`$(prop ro.board.platform)\`"
row "CPU" "$cores cores; CPU part ${parts:-?}; ${hw:-Hardware line not shown}"
row "ABIs" "\`$(prop ro.product.cpu.abilist)\`"
row "Kernel" "$kernel"
row "RAM" "$memtotal"
row "zram swap" "$swaptotal"
row "MemAvailable at capture" "$memavail (uptime $(( ${uptime_s:-0} / 3600 )) h)"
row "/data storage" "$data"
row "Low-RAM / low-perf flags" "\`ro.config.low_ram=$(prop ro.config.low_ram)\`, \`ro.lmk.low_perf_device=$(prop ro.lmk.low_perf_device)\`"
row "LMK file-cache thresholds" "\`filecache_low_kb=$(prop ro.lmk.filecache_low_kb)\`, \`filecache_min_kb=$(prop ro.lmk.filecache_min_kb)\`"
row "IR protocol (\`ro.odm.ir.protocol\`)" "$(prop ro.odm.ir.protocol)"

echo
echo "### Input devices"
echo
echo '```'
sh_ 'getevent -i' | grep -E '^add device|^ *name:' | sed -n 's/^ *name: *//p'
echo '```'
echo
echo "### Broadcast / HbbTV packages present"
echo
echo '```'
sh_ 'pm list packages' | sed 's/^package://' | grep -i -E 'vewd|livetv|mheg|hbbtv|freely|freeview|channelscan|mediatek\.tv|dtv' | sort || true
echo '```'
cat <<'EOF'

### How it feels (fill in)

- Panel size / region:
- How sluggish is it (home screen, Freely/live TV, apps)?
- Remote: Bluetooth or IR? Missed presses?
- Anything you changed (and whether it helped):
EOF
echo
echo "<sub>Collected with scripts/collect-specs.sh, tcl_tv v0.1.0 (https://github.com/andyb2000/tcl_tv), on $(date +%F).</sub>"
