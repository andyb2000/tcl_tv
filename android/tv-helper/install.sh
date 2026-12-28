#!/usr/bin/env bash
# tcl_tv v0.1.0 - https://github.com/andyb2000/tcl_tv
# Author: Andy Brown (https://github.com/andyb2000) and contributors
# SPDX-License-Identifier: GPL-3.0-or-later
# Installs and controls TV Helper on a Fire TV over adb (stage 1: the helper is started from this computer and runs
# until the TV reboots). Read docs/adr/0001-tv-helper-app.md section 6 (security) first.
#
# Usage: install.sh install            install/upgrade the APK and the helper files (keeps an existing rules.conf)
#        install.sh rules <file>       copy a rules file to the TV and restart the helper
#        install.sh start|stop|restart|status
#        install.sh log [lines]        show the end of the helper log
#        install.sh action <words>     run one helper action now, e.g. "action freely guide"
#        install.sh cctv-login         save the NVR address and a view-only login on the TV (asks for them)
#        install.sh cctv [cam] [corner] [opacity]   show CCTV pictures now, e.g. "cctv 101 br 80" (corner: br bl tr tl)
#        install.sh uninstall          stop the helper, remove its files and the app
# Set ADB_SERIAL (e.g. 192.168.1.50:5555) when more than one device is connected.
set -euo pipefail

here=$(cd "$(dirname "$0")" && pwd)
dir=/data/local/tmp/tvhelper
pkg=io.github.andyb2000.tvhelper
adb_() { adb ${ADB_SERIAL:+-s "$ADB_SERIAL"} "$@"; }
helper() { adb_ shell sh "$dir/tvhelper.sh" "$@"; }

cmd="${1:-}"; shift || true
case "$cmd" in
  install)
    apk="$here/build/tv-helper.apk"
    [ -f "$apk" ] || { echo "No $apk: run ./build.sh first" >&2; exit 1; }
    adb_ install -r "$apk"
    adb_ shell appops set "$pkg" SYSTEM_ALERT_WINDOW allow   # lets the CCTV pictures appear over other apps
    adb_ shell mkdir -p "$dir"
    adb_ push "$here/helper/tvhelper.sh" "$here/helper/keys.awk" "$dir/" >/dev/null
    if [ "$(adb_ shell "[ -f $dir/rules.conf ] && echo yes" | tr -d '\r')" != yes ]; then
      adb_ push "$here/helper/rules.conf.example" "$dir/rules.conf" >/dev/null
      echo "Installed the example rules as $dir/rules.conf"
    fi
    echo "Installed. Start the helper with: $0 start"
    ;;
  rules)
    [ -f "${1:-}" ] || { echo "usage: $0 rules <file>" >&2; exit 2; }
    adb_ push "$1" "$dir/rules.conf" >/dev/null
    helper restart
    ;;
  start|stop|restart|status) helper "$cmd" ;;
  log) adb_ shell tail -n "${1:-40}" "$dir/tvhelper.log" ;;
  action) helper action "$@" ;;
  cctv-login)
    read -rp "NVR address, e.g. http://192.168.1.20: " nvr
    read -rp "View-only NVR user: " user
    read -rsp "Password (not shown): " pass; echo
    conf=$(printf 'nvr=%s\nuser=%s\npass=%s\n' "${nvr%/}" "$user" "$pass" | base64 | tr -d '\n')
    adb_ shell am start-foreground-service -n "$pkg/.CctvService" --es conf "$conf" >/dev/null
    echo "Sent. Test it with: $0 cctv"
    ;;
  cctv)
    cam=${1:-101}; pos=${2:-br}; op=${3:-80}
    [[ $cam =~ ^[0-9]{1,5}$ && $pos =~ ^[tb][lr]$ && $op =~ ^[0-9]{2,3}$ ]] || { echo "usage: $0 cctv [camera number] [br|bl|tr|tl] [opacity 20-100]" >&2; exit 2; }
    adb_ shell am start-foreground-service -n "$pkg/.CctvService" --es cam "$cam" --ei count 6 --ei every 1000 --es pos "$pos" --ei opacity "$op" >/dev/null
    sleep 4
    adb_ shell logcat -d -v time -s TVHelperCctv | tail -1
    ;;
  uninstall)
    helper stop || true
    adb_ shell rm -rf "$dir"
    adb_ uninstall "$pkg" || true
    ;;
  *) sed -n '5,16p' "$0" | sed 's/^# \{0,1\}//'; exit 2 ;;
esac
