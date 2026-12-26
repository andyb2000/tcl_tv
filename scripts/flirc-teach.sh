#!/usr/bin/env bash
# tcl_tv v0.1.0 - https://github.com/andyb2000/tcl_tv
# Author: Andy Brown (https://github.com/andyb2000) and contributors
# SPDX-License-Identifier: GPL-3.0-or-later
# Teach a FLIRC (plugged into this computer) a universal remote's buttons for a Fire TV, one key at a time.
# It saves the FLIRC's current config first, then (if you agree) erases it, then asks for each button in turn.
#
# Usage: scripts/flirc-teach.sh               teach every key (run it in a terminal; press buttons when asked)
#        scripts/flirc-teach.sh Home Menu     teach only these keys (labels below), keeping the rest
# Each key waits up to 15 s for a press, then lets you retry or skip.
# Restore an old config: flirc_util loadconfig <file.fcfg>
#
# Keys sent by the FLIRC, and what Fire OS does with them:
#   up/down/left/right, enter = OK, browser_back = Back, browser_home = Home, menu (HID 0x76) = Menu,
#   play/pause, rewind, fast_forward, stop = media stop, 0-9.
set -uo pipefail

repo_root=$(cd "$(dirname "$0")/.." && pwd)
backup_dir="$repo_root/local/private"
mkdir -p "$backup_dir"

# "label|flirc key" (a flirc key of "api:<mod> <hid>" is recorded with record_api)
keys=(
  "Up|up" "Down|down" "Left|left" "Right|right" "OK|enter"
  "Back|browser_back" "Home|browser_home" "Menu|api:0 118"
  "Play/Pause|play/pause" "Pause (if the remote has a separate Pause key)|play/pause"
  "Stop|stop" "Rewind|rewind" "Fast-forward|fast_forward"
  "1|1" "2|2" "3|3" "4|4" "5|5" "6|6" "7|7" "8|8" "9|9" "0|0"
)

# Only the keys named on the command line, if any (matched on the label's first word, case ignored).
if [ $# -gt 0 ]; then
  want=" $(printf '%s ' "$@" | tr '[:upper:]' '[:lower:]')"
  sel=()
  for entry in "${keys[@]}"; do
    first=${entry%%[| ]*}
    case "$want" in *" ${first,,} "*) sel+=("$entry") ;; esac
  done
  [ ${#sel[@]} -gt 0 ] || { echo "No key labels matched: $*" >&2; exit 1; }
  keys=("${sel[@]}")
fi

flirc_util version >/dev/null 2>&1 || { echo "No FLIRC found. Plug it in and try again." >&2; exit 1; }

stamp=$(date +%F-%H%M%S)
echo "Saving the FLIRC's current config to $backup_dir/flirc-backup-$stamp.fcfg"
flirc_util saveconfig "$backup_dir/flirc-backup-$stamp" || { echo "Backup failed; stopping." >&2; exit 1; }

if [ $# -eq 0 ]; then
  read -r -p "Erase the FLIRC's saved buttons before teaching? (recommended) [y/N] " ans
  if [ "${ans,,}" = "y" ]; then
    flirc_util format && echo "Erased."
  fi
fi

echo
echo "Point the remote at the FLIRC from about 30 cm, with the remote on the Cube device."
echo "Press each button once when asked. Type s then Enter at a prompt to skip a key."
echo

for entry in "${keys[@]}"; do
  label=${entry%%|*}; key=${entry#*|}
  while :; do
    read -r -p "Next: $label. Enter to start (s = skip): " ans
    [ "$ans" = "s" ] && { echo "  skipped"; break; }
    echo "  Press $label on the remote now..."
    if [ "${key#api:}" != "$key" ]; then
      timeout 15 flirc_util record_api ${key#api:}  # two args: modifier, HID key
    else
      timeout 15 flirc_util record "$key"
    fi
    rc=$?
    if [ $rc -eq 0 ]; then echo "  ok"; break; fi
    if [ $rc -eq 124 ]; then flirc_util normal >/dev/null 2>&1; echo "  Nothing seen in 15 s."; else echo "  Didn't record (exit $rc)."; fi
    echo "  Enter to try again, or s to skip."
  done
done

echo
echo "Done. Saved buttons:"
flirc_util settings | sed -n '/Recorded Keys/,$p'
flirc_util saveconfig "$backup_dir/flirc-urc-$stamp" && echo "New config saved to $backup_dir/flirc-urc-$stamp.fcfg"
echo "Now plug the FLIRC back into the Cube."
